import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor @Observable
final class WelcomeModel {
    var practice = Practice()
    var isPanelOpen = false
    /// What is down right now, to light up the keys on screen.
    var modifiers: UInt32 = 0
    var isKeyDown = false
}

/// Shown at the first start: how to open the panel, with the real shortcut to try it.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private let preferences: Preferences
    private let updater: Updater
    private weak var app: AppDelegate?
    private var model = WelcomeModel()
    private var window: NSWindow?
    private var monitor: Any?

    init(preferences: Preferences, updater: Updater, app: AppDelegate) {
        self.preferences = preferences
        self.updater = updater
        self.app = app
    }

    func show() {
        let window = window ?? make()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func observe(_ event: TriggerMachine.Event, from old: TriggerMachine.State, to new: TriggerMachine.State) {
        guard window != nil else { return }
        model.practice.observe(event, from: old, to: new)
        model.isPanelOpen = new != .hidden
        if case .held = new { model.isKeyDown = true } else { model.isKeyDown = false }
    }

    private func make() -> NSWindow {
        model = WelcomeModel()
        let view = WelcomeView(model: model, preferences: preferences, updater: updater,
                               problem: { [weak self] in self?.app?.shortcutProblem },
                               openSettings: { [weak self] in self?.app?.openSettings() },
                               close: { [weak self] in self?.window?.close() })
        let host = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = "Welcome to Stormglass"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.setContentSize(host.sizeThatFits(in: CGSize(width: WelcomeView.width, height: 2000)))
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        if let screen = NSScreen.main {
            window.setFrameOrigin(Placement.beside(PanelSize.typical, size: window.frame.size,
                                                   frame: screen.frame, visible: screen.visibleFrame))
        }
        // Sees only events of this app, hence no permission is needed.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            MainActor.assumeIsolated { self?.model.modifiers = Shortcut(keyCode: 0, flags: flags).modifiers }
            return event
        }
        return window
    }

    func windowDidResignKey(_ notification: Notification) { model.modifiers = 0 }

    func windowWillClose(_ notification: Notification) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        window = nil
    }
}

/// About as large as the glass with six rows, before it has been measured.
enum PanelSize { static let typical = CGSize(width: 440, height: 370) }

struct WelcomeView: View {
    static let width: CGFloat = 420
    let model: WelcomeModel
    let preferences: Preferences
    let updater: Updater
    let problem: () -> String?
    let openSettings: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72).accessibilityHidden(true)
            Text("Welcome to Stormglass").font(.title.bold()).padding(.top, 8)
            Text("It has no icon in the Dock or the menu bar. These keys open it, whatever app you are in:")
                .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 6)
            keys.padding(.top, 20)
            if let problem = problem() {
                Label(problem, systemImage: "exclamationmark.triangle").font(.callout).padding(.top, 14)
            }
            VStack(alignment: .leading, spacing: 14) {
                step(.hold, "Hold the keys", "The panel shows until you let go.")
                step(.tap, "Tap them", "Press and let go quickly: the panel stays open for a while.")
                step(.topThree, "Tap ⇧ while the panel is open", "It switches to the top three programs per row.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 24)
            Text(hint).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 50).padding(.top, 14)
            Divider()
            UpdateToggle(preferences: preferences, updater: updater).toggleStyle(WideSwitch()).padding(.vertical, 14)
            Divider()
            HStack {
                Button("Settings…", action: openSettings)
                Spacer()
                Button(model.practice.next == nil ? "Done" : "Skip", action: close).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(EdgeInsets(top: 4, leading: 28, bottom: 22, trailing: 28))
        .frame(width: Self.width)    }

    private var hint: String {
        if model.practice.next == nil {
            return model.isPanelOpen ? "That is all. Tap the keys again to close the panel."
                : "That is all. To get to the settings later, open Stormglass again."
        }
        return model.isPanelOpen && !model.isKeyDown ? "Tap the keys again to close the panel." : "Try it now, with the keys on your keyboard."
    }

    private func step(_ step: Practice.Step, _ title: String, _ text: String) -> some View {
        let isDone = model.practice.done.contains(step), isNext = model.practice.next == step
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .font(.title3).foregroundStyle(isDone ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(isNext ? .bold : .medium)
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? "Done" : "Not tried yet")
    }

    private var keys: some View {
        let shortcut = preferences.shortcut
        return HStack(spacing: 8) {
            ForEach(Self.modifiers.filter { shortcut.has($0.flag) }, id: \.flag) { key in
                KeyCap(symbol: key.symbol, name: key.name, isDown: model.isKeyDown || model.modifiers & UInt32(key.flag) != 0)
            }
            KeyCap(symbol: shortcut.keyName, name: nil, isDown: model.isKeyDown)
        }
        .accessibilityElement()
        .accessibilityLabel("Shortcut \(shortcut.label)")
    }

    private static let modifiers: [(flag: Int, symbol: String, name: String)] = [
        (controlKey, "⌃", "control"), (optionKey, "⌥", "option"), (shiftKey, "⇧", "shift"), (cmdKey, "⌘", "command"),
    ]
}

/// Text on the left, switch on the right, as in the settings.
private struct WideSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) { configuration.label }
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: configuration.$isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

/// A key with its symbol and, as on Apple's keyboards, its name.
private struct KeyCap: View {
    let symbol: String
    let name: String?
    let isDown: Bool

    var body: some View {
        VStack(spacing: 3) {
            Text(symbol).font(.system(size: 22, weight: .medium))
            if let name { Text(name).font(.system(size: 11)) }
        }
        .foregroundStyle(isDown ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 8)
        .frame(minWidth: 66, minHeight: 58)
        .background(isDown ? AnyShapeStyle(Color(red: 0.76, green: 0.27, blue: 0)) : AnyShapeStyle(.background.secondary),
                    in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }
        .animation(.easeOut(duration: 0.1), value: isDown)
    }
}
