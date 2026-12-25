import AppKit

/// Recognises a modifier key that is tapped on its own. Pure: fed with polled state, no clock, no events.
///
/// Watching keys globally would need the user's permission. The state of the modifiers and the number of
/// keystrokes do not, and together they tell a lone Shift tap from the Shift of a capital letter.
struct ModifierTap {
    enum Key: Equatable { case shift, option }

    struct Sample {
        var flags: NSEvent.ModifierFlags
        /// Key presses and clicks so far, in any app.
        var activity: UInt32
        var time: TimeInterval
    }

    static let longestTap: TimeInterval = 0.45
    static let relevant: NSEvent.ModifierFlags = [.shift, .option, .control, .command, .function]

    private struct Candidate { var key: Key; var activity: UInt32; var since: TimeInterval }
    private var candidate: Candidate?
    /// Whatever is down at the start, such as the shortcut itself, must be let go first.
    private var isArmed = false

    mutating func feed(_ s: Sample) -> Key? {
        let flags = s.flags.intersection(Self.relevant)
        if flags.isEmpty {
            defer { candidate = nil; isArmed = true }
            guard let c = candidate, c.activity == s.activity, s.time - c.since <= Self.longestTap else { return nil }
            return c.key
        }
        let key: Key? = flags == .shift ? .shift : flags == .option ? .option : nil
        if isArmed, let key {
            candidate = Candidate(key: key, activity: s.activity, since: s.time)
        } else if let c = candidate, c.key != key || c.activity != s.activity {
            candidate = nil
        }
        isArmed = false
        return nil
    }
}

/// Polls the modifiers, only while the panel is open.
@MainActor
final class ModifierWatcher {
    enum Mode { case off, taps, held }

    var onTap: ((ModifierTap.Key) -> Void)?
    private var timer: Timer?
    private var tap = ModifierTap()
    private var shiftWasDown = false

    var mode: Mode = .off {
        didSet {
            guard mode != oldValue else { return }
            tap = ModifierTap()
            shiftWasDown = NSEvent.modifierFlags.contains(.shift)
            timer?.invalidate()
            timer = nil
            guard mode != .off else { return }
            let new = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            new.tolerance = 0.01
            // Common modes: also while the panel is being dragged.
            RunLoop.main.add(new, forMode: .common)
            timer = new
        }
    }

    private func poll() {
        let flags = NSEvent.modifierFlags
        if mode == .held {
            // The shortcut's own modifiers are down, so there is no lone tap. Pressing Shift is enough.
            let down = flags.contains(.shift)
            defer { shiftWasDown = down }
            if down, !shiftWasDown { onTap?(.shift) }
            return
        }
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown]
        let activity = types.reduce(UInt32(0)) {
            $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1)
        }
        if let key = tap.feed(.init(flags: flags, activity: activity, time: ProcessInfo.processInfo.systemUptime)) { onTap?(key) }
    }
}
