import Foundation

/// Decides what a key press, a release or a URL does to the panel. Pure: no clock, no AppKit.
///
/// Holding the shortcut peeks, tapping it latches the panel, tapping again closes it.
struct TriggerMachine {
    enum State: Equatable {
        case hidden
        /// The shortcut is still down.
        case held(since: TimeInterval, expanded: Bool)
        case latched(expanded: Bool)
    }

    enum Event: Equatable {
        case press(expanded: Bool, at: TimeInterval)
        case release(at: TimeInterval)
        /// From a URL or the settings window, where nothing is held.
        case show(expanded: Bool)
        case toggle(expanded: Bool)
        /// Shift tapped while the panel is up.
        case switchView
        /// Auto-close, Esc, sleep, session switch.
        case dismiss
    }

    enum Effect: Equatable {
        case show(expanded: Bool)
        case hide
    }

    /// A press at least this long is a peek and ends with the release.
    static let holdThreshold: TimeInterval = 0.3

    private(set) var state: State = .hidden
    /// Shift changed the view during this hold, so a press of the variant now shown is an echo of that.
    private var switchedWhileHeld = false

    mutating func handle(_ event: Event) -> Effect? {
        switch (event, state) {
        case let (.press(expanded, at), .hidden):
            state = .held(since: at, expanded: expanded)
            switchedWhileHeld = false
            return .show(expanded: expanded)

        case let (.press(expanded, _), .latched(current)), let (.toggle(expanded), .latched(current)):
            // The plain shortcut closes whatever is shown. Only its Shift variant can ask for the other view.
            return expanded && !current ? latch(true) : close()

        case let (.press(expanded, _), .held(since, current)):
            // Shift added or let go while the key stays down: the other view, still a peek.
            if expanded != current {
                state = .held(since: since, expanded: expanded)
                return .show(expanded: expanded)
            }
            if switchedWhileHeld { return nil }
            // The same press again without a release means the release got lost. The panel is up, so this one closes it.
            return close()

        case let (.release(at), .held(since, expanded)):
            // The variant is not compared: Shift may be let go before the main key.
            if at - since >= Self.holdThreshold { return close() }
            state = .latched(expanded: expanded)
            return nil

        case (.release, _):
            return nil

        case let (.show(expanded), _):
            return latch(expanded)

        case let (.toggle(expanded), .hidden):
            return latch(expanded)

        case (.toggle, .held):
            return close()

        case let (.switchView, .latched(current)):
            return latch(!current)

        case let (.switchView, .held(since, current)):
            switchedWhileHeld = true
            state = .held(since: since, expanded: !current)
            return .show(expanded: !current)

        case (.switchView, .hidden), (.dismiss, .hidden):
            return nil

        case (.dismiss, _):
            return close()
        }
    }

    private mutating func close() -> Effect {
        state = .hidden
        return .hide
    }

    private mutating func latch(_ expanded: Bool) -> Effect {
        state = .latched(expanded: expanded)
        return .show(expanded: expanded)
    }
}
