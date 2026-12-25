import AppKit
import StormglassModel
import StormglassUI
import SamplerCore
import SwiftUI

/// Never key or main, so typing stays in the user's app.
private final class GlancePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor @Observable
private final class PanelModel {
    var snapshot = Snapshot.resting
    var expanded = false
    var stuck: [StuckApp] = []
}

private struct PanelRoot: View {
    let model: PanelModel
    var body: some View { PanelView(snapshot: model.snapshot, expanded: model.expanded, stuck: model.stuck) }
}

/// Owns the window and ties sampling to its visibility: `show` starts it, `hide` stops it.
@MainActor
final class PanelController {
    private let sampler: any Sampling
    private let model = PanelModel()
    private let host: NSHostingController<PanelRoot>
    private let panel: NSPanel
    /// Exactly as large as the glass. It takes the clicks there, while the panel itself, whose shadow
    /// reaches further, lets all of them through.
    private let shield: NSPanel
    private let handle = HandleView()
    private let controls: NSPanel
    private let controlsModel = ControlsModel()
    private let preferences: Preferences
    private var isDragging = false
    private var pointerIsOnPanel = false, pointerIsOnControls = false
    private var hideControls: Timer?
    private var screen: NSScreen?
    /// Counts shows and hides, so late snapshots and finished fades of an earlier one are ignored.
    private var generation = 0
    private(set) var isVisible = false
    private(set) var isHovered = false
    /// Stays open until closed by hand. Measures less often then, and not at all while nobody can see it.
    private(set) var isPinned = false
    /// Two reasons to pause, kept apart: waking up must not start a panel that is still covered.
    private var isCovered = false { didSet { pauseChanged(from: oldValue || isAsleep) } }
    var isAsleep = false { didSet { pauseChanged(from: isCovered || oldValue) } }
    private var isPaused: Bool { isCovered || isAsleep }
    private var isAnnounced = false

    var onHover: (() -> Void)?
    var onExpandClick: (() -> Void)?
    var onPinClick: (() -> Void)?
    var onCloseClick: (() -> Void)?
    var onSettingsClick: (() -> Void)?
    let timing = Timing()

    init(sampler: any Sampling, preferences: Preferences) {
        self.sampler = sampler
        self.preferences = preferences
        host = NSHostingController(rootView: PanelRoot(model: model))
        host.sizingOptions = []
        panel = Self.makeWindow()
        panel.ignoresMouseEvents = true
        panel.title = "Stormglass"
        panel.contentView = host.view
        // Not in Settings: `defaults write de.dominikherrmann.stormglass appearance dark` (or light) pins the look.
        switch UserDefaults.standard.string(forKey: "appearance") {
        case "dark": panel.appearance = NSAppearance(named: .darkAqua)
        case "light": panel.appearance = NSAppearance(named: .aqua)
        default: break
        }
        shield = Self.makeWindow()
        // Setting this explicitly makes even a fully clear window take clicks.
        shield.ignoresMouseEvents = false
        shield.setAccessibilityElement(false)
        shield.contentView = handle
        controls = Self.makeWindow()
        controls.ignoresMouseEvents = false
        controls.contentView = ClickThroughHost(rootView: ControlsView(model: controlsModel))
        // The app is hardly ever the active one.
        controls.allowsToolTipsWhenApplicationIsInactive = true
        controls.appearance = panel.appearance
        panel.setContentSize(fittingSize)
        // Builds the layer tree now rather than on the first key press.
        panel.displayIfNeeded()

        connectMouse()
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                               object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isPinned else { return }
                self.isCovered = !self.panel.occlusionState.contains(.visible)
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isVisible else { return }
                // Stay where the user put it, unless that screen is gone.
                if !self.isPinned || !NSScreen.screens.contains(where: { $0 == self.screen }) { self.screen = NSScreen.main }
                self.layout()
            }
        }
    }

    private static func makeWindow() -> NSPanel {
        let window = GlancePanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 260),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        // PanelView draws its own.
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        return window
    }

    private var fittingSize: CGSize {
        host.sizeThatFits(in: CGSize(width: 2000, height: 2000))
    }

    func show(expanded: Bool) {
        timing.begin()
        model.expanded = expanded
        controlsModel.isExpanded = expanded
        guard !isVisible else { return layout() }
        isCovered = false
        isAsleep = false
        isVisible = true
        generation += 1

        isAnnounced = false
        model.snapshot = .empty
        model.stuck = []
        // The screen with keyboard focus; the pointer may rest elsewhere.
        screen = NSScreen.main ?? NSScreen.screens.first
        layout()
        panel.alphaValue = reduceMotion ? 1 : 0
        panel.orderFrontRegardless()
        shield.order(.below, relativeTo: panel.windowNumber)
        fade(to: 1, duration: 0.09)
        timing.trackFirstFrame(of: panel)

        startSampling()
    }

    private func startSampling() {
        let current = generation
        sampler.start { [weak self] snapshot in
            guard let self, self.isVisible, !self.isPaused, self.generation == current else { return }
            self.model.snapshot = snapshot
            self.announce(snapshot)
            self.layout()
            self.findStuckApps()
        }
    }

    /// The panel never takes the focus, so VoiceOver would not notice it. Says once what it shows.
    private func announce(_ snapshot: Snapshot) {
        guard !isAnnounced, snapshot.refinement >= 1, NSWorkspace.shared.isVoiceOverEnabled else { return }
        isAnnounced = true
        say(snapshot.spoken(expanded: model.expanded, stuck: model.stuck))
    }

    private func say(_ text: String) {
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    private func findStuckApps() {
        let current = generation
        StuckApps.find { [weak self] stuck in
            guard let self, self.isVisible, self.generation == current, self.model.stuck != stuck else { return }
            // After the announcement of the whole panel, only news: not every second that passes.
            if self.isAnnounced, self.model.stuck.isEmpty { self.say(stuck.spoken) }
            self.model.stuck = stuck
            self.layout()
        }
    }

    func setPinned(_ pinned: Bool) {
        guard isVisible || !pinned else { return }
        isPinned = pinned
        controlsModel.isPinned = pinned
        sampler.isRelaxed = pinned
        // Below menus and system dialogs, as it may stay for hours.
        for window in [shield, panel, controls] { window.level = pinned ? .floating : .statusBar }
        if !pinned { isCovered = false }
    }

    /// Only for a pinned panel; any other one is closed instead.
    private func pauseChanged(from wasPaused: Bool) {
        guard isVisible, wasPaused != isPaused else { return }
        if isPaused {
            sampler.stop()
            model.snapshot.refinement = 1
        } else {
            startSampling()
        }
    }

    private func connectMouse() {
        handle.onHover = { [weak self] in self?.pointerIsOnPanel = $0; self?.hoverChanged() }
        controlsModel.onHover = { [weak self] in self?.pointerIsOnControls = $0; self?.hoverChanged() }
        controlsModel.onExpand = { [weak self] in self?.onExpandClick?() }
        controlsModel.onPin = { [weak self] in self?.onPinClick?() }
        controlsModel.onSettings = { [weak self] in self?.onSettingsClick?() }
        handle.onSettings = { [weak self] in self?.onSettingsClick?() }
        controlsModel.onClose = { [weak self] in self?.onCloseClick?() }
        handle.onDrag = { [weak self] by in
            guard let self else { return }
            self.isDragging = true
            for window in [self.shield, self.panel, self.controls] {
                window.setFrameOrigin(NSPoint(x: window.frame.minX + by.dx, y: window.frame.minY + by.dy))
            }
        }
        handle.onDrop = { [weak self] in
            guard let self, self.isDragging else { return }
            self.isDragging = false
            let glass = self.shield.frame
            let centre = NSPoint(x: glass.midX, y: glass.midY)
            self.screen = NSScreen.screens.first { $0.frame.contains(centre) } ?? self.screen
            guard let screen = self.screen else { return }
            let home = Placement.home(for: glass.size, frame: screen.frame)
            self.preferences.panelOffset = CGVector(dx: glass.minX - home.x, dy: glass.minY - home.y)
            self.layout()
        }
        handle.onDoubleClick = { [weak self] in
            self?.preferences.panelOffset = .zero
            self?.layout()
        }
    }

    private func hoverChanged() {
        hideControls?.invalidate()
        if isVisible, pointerIsOnPanel || pointerIsOnControls {
            guard !isHovered else { return }
            isHovered = true
            placeControls()
            controls.order(.above, relativeTo: panel.windowNumber)
            onHover?()
        } else {
            // A moment of grace for the way from the panel to the buttons.
            hideControls = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.endHover() }
            }
        }
    }

    private func endHover() {
        hideControls?.invalidate()
        controls.orderOut(nil)
        guard isHovered else { return }
        isHovered = false
        onHover?()
    }

    /// Across the upper edge near the right corner, where they cover neither a name nor a figure.
    private func placeControls() {
        let glass = shield.frame, size = ControlsView.size
        controls.setFrame(NSRect(x: glass.maxX - size.width - 18, y: glass.maxY - size.height * 0.4,
                                 width: size.width, height: size.height), display: true)
    }

    func hide() {
        guard isVisible else { return }
        setPinned(false)
        isVisible = false
        isDragging = false
        pointerIsOnPanel = false
        pointerIsOnControls = false
        endHover()
        sampler.stop()
        shield.orderOut(nil)
        // At once, not after the fade: nothing may keep animating in a panel that is going away.
        model.snapshot.refinement = 1
        generation += 1
        let current = generation
        fade(to: 0, duration: 0.12) { [weak self] in
            guard let self, self.generation == current else { return }
            self.panel.orderOut(nil)
            // Without this the scan animation would run on in the hidden window.
            self.model.snapshot = .resting
        }
    }

    /// Keeps the window as large as its content and on the screen.
    private func layout() {
        host.view.layoutSubtreeIfNeeded()
        let size = fittingSize
        // The hand decides where the panel is until it lets go.
        guard !isDragging, let screen, size.width > 0, size.height > 0 else { return }
        // The clear margin around the glass may reach beyond the screen edge.
        let glass = CGRect(origin: .zero, size: size).insetBy(dx: PanelView.margin, dy: PanelView.margin).size
        let visible = NSRect(origin: Placement.origin(for: glass, frame: screen.frame, visible: screen.visibleFrame,
                                                             offset: preferences.panelOffset), size: glass)
        let frame = visible.insetBy(dx: -PanelView.margin, dy: -PanelView.margin)
        guard frame != panel.frame else { return }
        panel.setFrame(frame, display: true)
        shield.setFrame(visible, display: false)
        if isHovered { placeControls() }
        // The panel may have shrunk or jumped away from a resting pointer. Never the other way round: a panel that
        // opens under the pointer has to close by itself.
        if pointerIsOnPanel, !visible.contains(NSEvent.mouseLocation) {
            pointerIsOnPanel = false
            hoverChanged()
        }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func fade(to alpha: CGFloat, duration: TimeInterval, then done: (@MainActor @Sendable () -> Void)? = nil) {
        guard !reduceMotion else {
            panel.alphaValue = alpha
            done?()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = alpha
        }
        // Not the completion handler: on a sleeping display animations never end, and the panel would stay.
        let done = done ?? {}
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.02) { MainActor.assumeIsolated { done() } }
    }
}
