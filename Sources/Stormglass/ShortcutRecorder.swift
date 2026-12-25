import AppKit
import Carbon.HIToolbox
import Observation

/// Listens for the next key combination while the settings window is key.
@MainActor @Observable
final class ShortcutRecorder {
    enum Note: Equatable {
        case info(String), warning(String), problem(String)
    }

    private(set) var isRecording = false
    /// Modifiers held down so far, as feedback while recording.
    private(set) var held = ""
    private(set) var note: Note?

    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private weak var app: AppDelegate?

    init(preferences: Preferences, app: AppDelegate) {
        self.preferences = preferences
        self.app = app
        refreshNote()
    }

    func start() {
        guard !isRecording else { return stop() }
        isRecording = true
        held = ""
        note = .info("Press the new shortcut. Esc cancels.")
        app?.send(.dismiss)
        app?.suspendShortcut()
        // Sees only events of this app, hence no permission is needed.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let isKey = event.type == .keyDown, code = event.keyCode, flags = event.modifierFlags
            MainActor.assumeIsolated { self?.received(isKey: isKey, code: code, flags: flags) }
            return nil
        }
    }

    func stop() {
        guard isRecording else { return }
        endRecording()
        app?.enableShortcut()
        refreshNote()
    }

    func reset() {
        endRecording()
        preferences.shortcut = .standard
        app?.enableShortcut()
        refreshNote()
    }

    private func endRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        held = ""
    }

    private func received(isKey: Bool, code: UInt16, flags: NSEvent.ModifierFlags) {
        let shortcut = Shortcut(keyCode: code, flags: flags)
        guard isKey else {
            held = shortcut.symbols
            return
        }
        if Int(code) == kVK_Escape, shortcut.modifiers == 0 { return stop() }

        if case let .rejected(reason) = shortcut.check {
            note = .problem(reason)
            return
        }
        if shortcut.isUsedBySystem {
            note = .problem("macOS uses \(shortcut.label). Try another one.")
            return
        }
        guard HotKeys.seemsFree(shortcut) else {
            note = .problem("Another app uses \(shortcut.label). Try another one.")
            return
        }
        endRecording()
        preferences.shortcut = shortcut
        app?.enableShortcut()
        refreshNote()
    }

    func refreshNote() {
        guard !isRecording else { return }
        if app?.shortcutWorks == false {
            note = .problem("\(preferences.shortcut.label) could not be registered. Record another one.")
        } else if app?.shortcutIsFree == false {
            note = .warning("Another app uses \(preferences.shortcut.label) too. If nothing happens, record another one.")
        } else if case let .warning(text) = preferences.shortcut.check {
            note = .warning(text)
        } else if let expanded = preferences.shortcut.withShift, app?.shiftVariantIsFree == false {
            note = .warning("\(expanded.label) is taken, so the top 3 view may not open.")
        } else {
            note = nil
        }
    }
}
