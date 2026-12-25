import AppKit
import SwiftUI

/// Tells about a new version and asks whether to install it.
@MainActor
final class UpdateWindow: NSObject, NSWindowDelegate {
    private let updater: Updater
    private var window: NSWindow?

    init(updater: Updater) { self.updater = updater }

    /// Found in the background, it appears without taking the keyboard from the app in front.
    func show(activate: Bool) {
        let window = window ?? make()
        self.window = window
        if activate {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFrontRegardless()
        }
    }

    private func make() -> NSWindow {
        let host = NSHostingController(rootView: UpdateView(updater: updater, close: { [weak self] in self?.window?.close() }))
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.title = "Update"
        window.setContentSize(host.sizeThatFits(in: CGSize(width: UpdateView.width, height: 2000)))
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) { window = nil }
}

struct UpdateView: View {
    static let width: CGFloat = 440
    let updater: Updater
    let close: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                switch updater.state {
                case let .available(release): offer(release)
                case let .installing(release):
                    Text("Installing Stormglass \(release.version)").font(.headline)
                    ProgressView().progressViewStyle(.linear)
                    Text("Stormglass opens again by itself.").foregroundStyle(.secondary)
                case let .failed(message):
                    Text("The update did not work").font(.headline)
                    Text(message)
                    buttons {
                        Button("Close", action: close).keyboardShortcut(.cancelAction)
                        Button("Open Website") { NSWorkspace.shared.open(Updater.page); close() }.keyboardShortcut(.defaultAction)
                    }
                case .idle, .checking, .upToDate:
                    Text("Stormglass is up to date.").font(.headline)
                    buttons { Button("Close", action: close).keyboardShortcut(.defaultAction) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: Self.width)
    }

    @ViewBuilder private func offer(_ release: Release) -> some View {
        Text("Stormglass \(release.version) is available").font(.headline)
        Text("You have \(Version.running.marketing). Do you want to install the new version now?")
        if !release.notes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(release.notes.prefix(6).enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•").accessibilityHidden(true)
                        Text(verbatim: String(note.prefix(300)))
                    }
                }
            }
            .foregroundStyle(.secondary)
        }
        buttons {
            Button("Later", action: close).keyboardShortcut(.cancelAction)
            Button("Install and Reopen") { Task { await updater.install() } }.keyboardShortcut(.defaultAction)
        }
    }

    private func buttons(@ViewBuilder _ content: () -> some View) -> some View {
        HStack { Spacer(); content() }.padding(.top, 4)
    }
}
