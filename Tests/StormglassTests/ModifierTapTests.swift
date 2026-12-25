import AppKit
import Testing
@testable import Stormglass

struct ModifierTapTests {
    private func run(_ steps: [(NSEvent.ModifierFlags, UInt32, TimeInterval)]) -> [ModifierTap.Key] {
        var tap = ModifierTap()
        return steps.compactMap { tap.feed(.init(flags: $0.0, activity: $0.1, time: $0.2)) }
    }

    @Test func loneTap() {
        #expect(run([([], 5, 0), (.shift, 5, 0.1), (.shift, 5, 0.2), ([], 5, 0.25)]) == [.shift])
        #expect(run([([], 5, 0), (.option, 5, 0.1), ([], 5, 0.2)]) == [.option])
    }

    @Test func capitalLetterIsNoTap() {
        #expect(run([([], 5, 0), (.shift, 5, 0.1), (.shift, 6, 0.2), ([], 6, 0.25)]).isEmpty)
        #expect(run([([], 5, 0), (.shift, 5, 0.1), ([], 6, 0.2)]).isEmpty)
    }

    @Test func longPressIsNoTap() {
        #expect(run([([], 5, 0), (.shift, 5, 0.1), ([], 5, 0.7)]).isEmpty)
    }

    @Test func combinationsAreNoTap() {
        #expect(run([([], 5, 0), (.shift, 5, 0.1), ([.shift, .command], 5, 0.15), (.shift, 5, 0.2), ([], 5, 0.25)]).isEmpty)
        #expect(run([([], 5, 0), (.option, 5, 0.1), (.shift, 5, 0.2), ([], 5, 0.25)]).isEmpty)
    }

    @Test func lettingGoOfTheShortcutIsNoTap() {
        #expect(run([([.control, .option, .command, .shift], 5, 0), (.shift, 5, 0.1), ([], 5, 0.2),
                     (.shift, 5, 0.4), ([], 5, 0.5)]) == [.shift])
    }

    @Test func shiftSwitchesTheViewInBothStates() {
        var m = TriggerMachine()
        #expect(m.handle(.switchView) == nil)
        _ = m.handle(.press(expanded: false, at: 0))
        #expect(m.handle(.switchView) == .show(expanded: true))
        // The system may report the Shift variant of the shortcut as well.
        #expect(m.handle(.press(expanded: true, at: 0.1)) == nil)
        #expect(m.handle(.release(at: 0.2)) == nil)
        #expect(m.state == .latched(expanded: true))
        #expect(m.handle(.switchView) == .show(expanded: false))
    }

    @Test func draggedPanelStaysOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), size = CGSize(width: 414, height: 310)
        let home = Placement.origin(for: size, frame: screen, visible: screen)
        let moved = Placement.origin(for: size, frame: screen, visible: screen, offset: CGVector(dx: 100, dy: -50))
        #expect(moved.x == home.x + 100 && moved.y == home.y - 50)
        let far = Placement.origin(for: size, frame: screen, visible: screen, offset: CGVector(dx: 9000, dy: 9000))
        #expect(screen.contains(CGRect(origin: far, size: size)))
    }
}
