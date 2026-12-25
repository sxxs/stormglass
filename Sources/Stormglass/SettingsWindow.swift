import AppKit
import SwiftUI

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let preferences: Preferences
    private let recorder: ShortcutRecorder
    private let loginItem = LoginItem()
    private let updater: Updater
    private weak var app: AppDelegate?
    private var window: NSWindow?

    init(preferences: Preferences, updater: Updater, app: AppDelegate) {
        self.preferences = preferences
        self.updater = updater
        self.app = app
        recorder = ShortcutRecorder(preferences: preferences, app: app)
    }

    /// The recorder outlives the window, and its note may be from before the shortcut was registered.
    func refreshNote() { recorder.refreshNote() }

    func show() {
        loginItem.refresh()
        refreshNote()
        let window = window ?? make()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func make() -> NSWindow {
        let view = SettingsView(preferences: preferences, recorder: recorder, loginItem: loginItem, updater: updater,
                                showPanel: { [weak self] in self?.app?.send(.show(expanded: false)) },
                                practise: { [weak self] in self?.app?.showWelcome() })
        let host = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.title = "Stormglass"
        // SwiftUI sizes the window only after it is on screen, too late for centring.
        window.setContentSize(host.sizeThatFits(in: CGSize(width: 440, height: 2000)))
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        window.center()
        return window
    }

    func windowDidBecomeKey(_ notification: Notification) { loginItem.refresh() }
    func windowDidResignKey(_ notification: Notification) { recorder.stop() }

    func windowWillClose(_ notification: Notification) {
        recorder.stop()
        // The hidden app keeps no settings views in memory.
        window = nil
    }
}

struct SettingsView: View {
    @Bindable var preferences: Preferences
    let recorder: ShortcutRecorder
    let loginItem: LoginItem
    let updater: Updater
    let showPanel: () -> Void
    let practise: () -> Void

    var body: some View {
        Form {
            Section {
                LabeledContent("Shortcut") { recorderControl }
                if let note = recorder.note { NoteText(note: note) }
            } footer: {
                Text(help).foregroundStyle(.secondary)
            }

            Section {
                Picker("Close automatically after", selection: $preferences.autoCloseSeconds) {
                    ForEach(Preferences.autoCloseChoices, id: \.self) { Text("\($0) seconds").tag($0) }
                }
                Toggle(isOn: $preferences.escCloses) {
                    Text("Close with Esc")
                    Text("While the panel is open, Esc does not reach the app you are working in.")
                }
            }

            Section {
                UpdateToggle(preferences: preferences, updater: updater)
                LabeledContent {
                    Button("Check for Updates") { Task { await updater.check(byHand: true) } }
                        .disabled(updater.state == .checking)
                } label: {
                    Text(updateStatus).foregroundStyle(.secondary)
                }
            }

            Section {
                Toggle("Open at login", isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }))
                    .disabled(!loginItem.isInstalled && !loginItem.isOn)
                if !loginItem.isInstalled, !loginItem.isOn {
                    Text("Move Stormglass to the Applications folder first.").foregroundStyle(.secondary)
                }
                if loginItem.needsApproval {
                    LabeledContent("macOS wants you to allow this first.") {
                        Button("Open System Settings") { loginItem.openSystemSettings() }
                    }
                }
                if let error = loginItem.error { NoteText(note: .problem(error)) }
            } footer: {
                VStack(alignment: .leading, spacing: 12) {
                Text("Stormglass has no icon in the Dock or the menu bar. Open it again to get back here.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Quit Stormglass") { NSApp.terminate(nil) }
                    Spacer()
                    Button("Practice…", action: practise)
                    Button("Show Panel", action: showPanel).keyboardShortcut(.defaultAction)
                }
                }
                .padding(.top, 12)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var updateStatus: String {
        switch updater.state {
        case .idle: "Version \(Version.running.label)"
        case .checking: "Checking…"
        case .upToDate: "\(Version.running.marketing) is the newest version."
        case let .available(release), let .installing(release): "Version \(release.version) is available."
        case let .failed(message): message
        }
    }

    private var help: String {
        let key = preferences.shortcut.label
        let base = "Hold \(key) to look, or tap it to keep the panel open and tap again to close it. If nothing happens or another app reacts too, record a different one."
        guard let expanded = preferences.shortcut.withShift?.label else {
            return base + openHelp
        }
        return base + " \(expanded) opens it with the top 3." + openHelp
    }

    private var openHelp: String {
        "\n\nWhile it is open, tap ⇧ for the top 3 and ⌥ to keep it open until you close it. Drag it anywhere; double-click puts it back."
    }

    private var recorderControl: some View {
        HStack(spacing: 8) {
            if preferences.shortcut != .standard, !recorder.isRecording {
                Button("Reset", systemImage: "arrow.counterclockwise") { recorder.reset() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Use the default shortcut")
            }
            Button { recorder.start() } label: {
                Text(recorder.isRecording ? (recorder.held.isEmpty ? "Type shortcut" : recorder.held)
                                          : preferences.shortcut.label)
                    .frame(minWidth: 96)
            }
            .tint(recorder.isRecording ? .accentColor : nil)
            .help("Click, then press the new shortcut")
            .accessibilityLabel(recorder.isRecording ? "Recording shortcut" : "Shortcut \(preferences.shortcut.label)")
        }
    }
}

/// The only thing that ever connects to the internet, so it is explained where it can be turned off.
struct UpdateToggle: View {
    @Bindable var preferences: Preferences
    let updater: Updater

    var body: some View {
        Toggle(isOn: $preferences.checksForUpdates) {
            Text("Check for updates every 7 days")
            Text("Asks getstormglass.com for the newest version, sends nothing about you or your Mac, and asks you before it installs anything.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .onChange(of: preferences.checksForUpdates) { updater.schedule() }
    }
}

private struct NoteText: View {
    let note: ShortcutRecorder.Note

    var body: some View {
        switch note {
        case let .info(text): Text(text).foregroundStyle(.secondary)
        case let .warning(text): Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        case let .problem(text): Label(text, systemImage: "exclamationmark.octagon").foregroundStyle(.red)
        }
    }
}
