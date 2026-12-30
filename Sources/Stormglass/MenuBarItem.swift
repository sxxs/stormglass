import AppKit

/// The optional icon in the menu bar. It exists only while the setting is on: without it there is no status item,
/// no observer and no monitor.
@MainActor
final class MenuBarItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var visibility: NSKeyValueObservation?
    private var outsideClicks: [Any] = []

    /// Where the icon is on the screen it was clicked on.
    var onClick: ((CGRect) -> Void)?
    var onClickOutside: (() -> Void)?
    var onSettings: (() -> Void)?
    /// The user took the icon away, by the menu or by dragging it out of the menu bar with ⌘.
    var onRemove: (() -> Void)?

    override init() {
        super.init()
        item.behavior = .removalAllowed
        // macOS remembers an icon that was dragged out, and would keep the next one hidden.
        item.isVisible = true
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "barometer", accessibilityDescription: "Stormglass")
            button.toolTip = "Stormglass"
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        visibility = item.observe(\.isVisible, options: [.new]) { [weak self] _, change in
            guard change.newValue == false else { return }
            DispatchQueue.main.async { self?.onRemove?() }
        }
    }

    func remove() {
        visibility?.invalidate()
        visibility = nil
        watchesOutsideClicks = false
        NSStatusBar.system.removeStatusItem(item)
    }

    /// A panel opened from the menu bar closes like a menu. Clicks in other apps can be seen without a permission.
    var watchesOutsideClicks = false {
        didSet {
            guard watchesOutsideClicks != oldValue else { return }
            outsideClicks.forEach(NSEvent.removeMonitor)
            outsideClicks = []
            guard watchesOutsideClicks else { return }
            let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
            let otherApps = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
                MainActor.assumeIsolated {
                    // The icon itself toggles the panel. Closing it here would make that click open it again.
                    guard let self, !NSMouseInRect(NSEvent.mouseLocation, self.frame(at: NSEvent.mouseLocation), false) else { return }
                    self.onClickOutside?()
                }
            }
            // That one does not see clicks in this app's own windows, such as Settings. Only those have a title bar:
            // the panel, its buttons and the icon do not.
            let ownWindows = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
                MainActor.assumeIsolated {
                    if event.window?.styleMask.contains(.titled) == true { self?.onClickOutside?() }
                }
                return event
            }
            outsideClicks = [otherApps, ownWindows].compactMap { $0 }
        }
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true) {
            showMenu()
        } else {
            // VoiceOver presses the icon while the pointer is somewhere else.
            onClick?(frame(at: event?.type == .leftMouseUp ? NSEvent.mouseLocation : nil))
        }
    }

    private func frame(at pointer: NSPoint?) -> CGRect {
        guard let button = item.button, let window = button.window else { return .zero }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard let pointer, let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) else { return frame }
        return Placement.icon(frame, clickedAt: pointer, on: screen.frame)
    }

    /// Only for this one click: an item that keeps its menu would open it on every click.
    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Remove from Menu Bar", action: #selector(removeByMenu), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Stormglass", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func openSettings() { onSettings?() }
    /// Later, as the menu is still at work with the item.
    @objc private func removeByMenu() { DispatchQueue.main.async { self.onRemove?() } }
}
