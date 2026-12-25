import AppKit
import Carbon.HIToolbox
import StormglassModel
import SamplerCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private let hotKeys = HotKeys()
    private var machine = TriggerMachine()
    private lazy var panel = PanelController(sampler: Sampler(), preferences: preferences)
    private let modifiers = ModifierWatcher()
    private var autoClose: Timer?
    private lazy var settings = SettingsWindow(preferences: preferences, updater: updater, app: self)
    private lazy var welcome = WelcomeWindow(preferences: preferences, updater: updater, app: self)
    private lazy var updater = Updater(preferences: preferences)
    private lazy var updateWindow = UpdateWindow(updater: updater)
    private var openedByURL = false

    /// If a release never arrives, a held panel must not sample for ever.
    private static let longestHold: TimeInterval = 60

    /// Shown in Settings when the shortcut could not be registered.
    private(set) var shortcutWorks = true
    private(set) var shortcutIsFree = true
    private(set) var shiftVariantIsFree = true

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Read now: after an update in place the disk would tell the version of the new copy.
        _ = Version.running
        guard !handOverToRunningCopy() else { return }
        NSApp.mainMenu = MainMenu.make()
        hotKeys.onPress = { [weak self] key, time in self?.pressed(key, at: time) }
        hotKeys.onRelease = { [weak self] key, time in
            if key != .escape { self?.send(.release(at: time)) }
        }
        enableShortcut()
        // A URL may have opened the settings already, before the shortcut was tried.
        if openedByURL { settings.refreshNote() }
        observeInterruptions()
        connectPanel()
        updater.onAvailable = { [weak self] byHand in self?.updateWindow.show(activate: byHand) }
        updater.relaunch = { [weak self] in self?.openCopyOnDisk() }
        updater.schedule()

        // A script that opens the panel should not get a window in the way. The next start is early enough.
        if !preferences.welcomed, !openedByURL { showWelcome() }
    }

    /// Two copies would both answer the shortcut. The first one stays and shows its settings,
    /// unless this one is another version: then the user is updating. At the same place the disk tells only the
    /// version of this one, so there it takes over in any case, as it does when the other's files are gone.
    private func handOverToRunningCopy() -> Bool {
        guard let id = Bundle.main.bundleIdentifier,
              let other = NSRunningApplication.runningApplications(withBundleIdentifier: id)
                  .first(where: { $0.processIdentifier != getpid() && Self.isAlive($0.processIdentifier) }),
              let url = other.bundleURL else { return false }
        let isSamePlace = url.resolvingSymlinksInPath().path == Bundle.main.bundleURL.resolvingSymlinksInPath().path
        if isSamePlace || Version(bundle: url) != .running, other.terminate() {
            let deadline = Date(timeIntervalSinceNow: 3)
            while Self.isAlive(other.processIdentifier), Date() < deadline { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
            if !Self.isAlive(other.processIdentifier) { return false }
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
            let failed = error != nil
            DispatchQueue.main.async {
                if failed { Self.explainOtherCopy() }
                NSApp.terminate(nil)
            }
        }
        return true
    }

    /// Not `isTerminated`: macOS keeps an app on its list while something it started still runs. After an update
    /// that is this very copy, which would wait for itself.
    static func isAlive(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

    private static func explainOtherCopy() {
        let alert = NSAlert()
        alert.messageText = "Another copy of Stormglass is running"
        alert.informativeText = "It does not react. Quit it in Activity Monitor, then open Stormglass again."
        NSApp.activate()
        alert.runModal()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // The app was replaced while it ran. The new copy takes over from this one as soon as it starts.
        if let version = Version(bundle: Bundle.main.bundleURL), version != .running {
            openCopyOnDisk()
        } else {
            openSettings()
        }
        return false
    }

    private func openCopyOnDisk() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { [weak self] _, error in
            let failed = error != nil
            DispatchQueue.main.async { if failed { self?.openSettings() } }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        openedByURL = true
        for command in urls.compactMap(Command.init(url:)) {
            if command == .settings {
                openSettings()
            } else if case .pin = command {
                if !panel.isPinned { send(command.event) }
                togglePin()
            } else {
                send(command.event)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        send(.dismiss)
    }

    // MARK: Shortcut

    /// Registers the shortcut from the preferences, plus its Shift variant.
    func enableShortcut() {
        suspendShortcut()
        shortcutIsFree = HotKeys.seemsFree(preferences.shortcut)
        shortcutWorks = hotKeys.register(.main, preferences.shortcut)
        shiftVariantIsFree = true
        if let expanded = preferences.shortcut.withShift {
            shiftVariantIsFree = HotKeys.seemsFree(expanded)
            hotKeys.register(.expanded, expanded)
        }
    }

    /// While a new shortcut is recorded, the old one must not open the panel.
    func suspendShortcut() {
        hotKeys.unregister(.main)
        hotKeys.unregister(.expanded)
    }

    private func pressed(_ key: HotKeys.Key, at time: TimeInterval) {
        switch key {
        case .main: send(.press(expanded: false, at: time))
        case .expanded: send(.press(expanded: true, at: time))
        case .escape: send(.dismiss)
        }
    }

    // MARK: Panel

    private func connectPanel() {
        panel.onHover = { [weak self] in self?.adapt() }
        panel.onExpandClick = { [weak self] in self?.send(.switchView) }
        panel.onPinClick = { [weak self] in self?.togglePin() }
        panel.onCloseClick = { [weak self] in self?.send(.dismiss) }
        panel.onSettingsClick = { [weak self] in self?.openSettings() }
        modifiers.onTap = { [weak self] key in
            switch key {
            case .shift: self?.send(.switchView)
            case .option: self?.togglePin()
            }
        }
    }

    func showWelcome() {
        preferences.welcomed = true
        if !panel.isPinned { send(.dismiss) }
        welcome.show()
    }

    /// Why the shortcut may not work, for the first start.
    var shortcutProblem: String? {
        if !shortcutWorks { return "\(preferences.shortcut.label) could not be registered. Choose other keys in the settings." }
        return shortcutIsFree ? nil : "Another app uses \(preferences.shortcut.label) too. If nothing happens, choose other keys in the settings."
    }

    /// The panel floats above the settings window, so it makes way unless it was told to stay.
    func openSettings() {
        if !panel.isPinned { send(.dismiss) }
        settings.show()
    }

    private func togglePin() {
        guard case .latched = machine.state else { return }
        panel.setPinned(!panel.isPinned)
        adapt()
    }

    func send(_ event: TriggerMachine.Event) {
        let old = machine.state
        let effect = machine.handle(event)
        if preferences.welcomed { welcome.observe(event, from: old, to: machine.state) }
        switch effect {
        case let .show(expanded):
            panel.show(expanded: expanded)
        case .hide:
            panel.hide()
        case nil:
            break
        }
        adapt()
    }

    /// Brings keys and timers in line with what the panel is doing now.
    private func adapt() {
        // Taken from the app in front, so only while the panel is up for a glance.
        if preferences.escCloses, panel.isVisible, !panel.isPinned {
            hotKeys.register(.escape, Shortcut(keyCode: UInt32(kVK_Escape), modifiers: 0))
        } else {
            hotKeys.unregister(.escape)
        }
        switch machine.state {
        case .hidden: modifiers.mode = .off
        case .held: modifiers.mode = .held
        // Next to a pinned panel the user works on, so there the keys count only with the pointer on it.
        case .latched: modifiers.mode = panel.isPinned && !panel.isHovered ? .off : .taps
        }
        scheduleAutoClose()
    }

    private func scheduleAutoClose() {
        autoClose?.invalidate()
        autoClose = nil
        // Neither a pinned panel nor one under the pointer goes away by itself.
        if panel.isPinned { return }
        if panel.isHovered, case .latched = machine.state { return }
        // Listening takes longer than looking, and VoiceOver's cursor does not count as the pointer.
        if NSWorkspace.shared.isVoiceOverEnabled, case .latched = machine.state { return }
        let delay: TimeInterval
        switch machine.state {
        case .hidden: return
        case .held: delay = Self.longestHold
        case .latched: delay = TimeInterval(preferences.autoCloseSeconds)
        }
        autoClose = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.send(.dismiss) }
        }
        autoClose?.tolerance = 0.5
    }

    private func observeInterruptions() {
        let names = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification]
        for name in names {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.panel.isPinned { self.panel.isAsleep = true } else { self.send(.dismiss) }
                }
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.panel.isAsleep = false
                    // Timers stand still while the Mac sleeps.
                    self?.updater.schedule()
                }
            }
        }
    }
}
