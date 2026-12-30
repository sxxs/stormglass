import AppKit
import Testing
@testable import Stormglass

@MainActor
struct MenuBarItemTests {
    /// A click in Settings once left the panel below the icon open: the monitor for other apps does not see it.
    @Test func clicksInOwnWindowsCloseThePanelButNotThoseOnIt() throws {
        _ = NSApplication.shared
        let item = MenuBarItem()
        defer { item.remove() }
        var closed = 0
        item.onClickOutside = { closed += 1 }
        let settings = window([.titled, .closable]), panel = window([.borderless, .nonactivatingPanel])
        defer { settings.orderOut(nil); panel.orderOut(nil) }

        try click(settings)
        #expect(closed == 0)
        item.watchesOutsideClicks = true
        try click(panel)
        #expect(closed == 0)
        try click(settings)
        #expect(closed == 1)
        try click(settings, .rightMouseDown)
        #expect(closed == 2)
        // As in the app: closing the panel ends the watch while the click is still being handled.
        item.onClickOutside = { closed += 1; item.watchesOutsideClicks = false }
        try click(settings)
        try click(settings)
        #expect(closed == 3)
    }

    private func window(_ style: NSWindow.StyleMask) -> NSPanel {
        let window = NSPanel(contentRect: NSRect(x: -4000, y: -4000, width: 200, height: 100), styleMask: style,
                             backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        return window
    }

    private func click(_ window: NSWindow, _ type: NSEvent.EventType = .leftMouseDown) throws {
        let event = try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: 50, y: 50), modifierFlags: [], timestamp: 0,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                                    clickCount: 1, pressure: 1))
        NSApp.sendEvent(event)
    }
}
