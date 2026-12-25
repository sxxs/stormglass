import AppKit
import Testing
@testable import Stormglass

@MainActor
struct PanelControlsTests {
    /// The buttons once kept the empty actions they were first drawn with, until something redrew them.
    @Test func buttonsUseActionsSetAfterTheyWereDrawn() {
        _ = NSApplication.shared
        let model = ControlsModel()
        let window = NSPanel(contentRect: NSRect(x: -4000, y: -4000, width: ControlsView.size.width, height: ControlsView.size.height),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = ClickThroughHost(rootView: ControlsView(model: model))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        window.displayIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))

        var clicked: [String] = []
        model.onExpand = { clicked.append("expand") }
        model.onPin = { clicked.append("pin") }
        model.onSettings = { clicked.append("settings") }
        model.onClose = { clicked.append("close") }
        for x in [18.0, 48, 78, 108] {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                // Handed to this window only, not to the system.
                guard let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 15), modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                     context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
                window.sendEvent(event)
            }
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        #expect(clicked == ["expand", "pin", "settings", "close"])
    }
}
