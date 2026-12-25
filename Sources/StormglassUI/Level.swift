import StormglassModel

/// Turns a continuous level into a number of lit segments.
struct SegmentCounter: Equatable {
    static let segments = 8
    /// From here on the row takes the accent colour.
    static let hotFrom = 7
    /// How far, in segments, a level must move past the rounding edge before the meter follows.
    static let slack = 0.2

    private(set) var lit = 0
    private var confidence = Confidence.none

    init() {}

    mutating func update(level: Double, confidence new: Confidence) {
        let exact = (level.isFinite ? min(max(level, 0), 1) : 0) * Double(Self.segments)
        if new == .none {
            lit = 0
        } else if new != confidence || abs(exact - Double(lit)) > 0.5 + Self.slack {
            // A better measurement replaces the old one outright; slack only calms repeated ones.
            lit = Self.plain(exact)
        } else if lit == 0, exact >= 0.3 {
            lit = 1
        } else if exact < 0.1 {
            lit = 0
        }
        confidence = new
    }

    /// Any noticeable activity lights at least one segment.
    private static func plain(_ exact: Double) -> Int {
        exact < 0.2 ? 0 : max(1, Int(exact.rounded()))
    }

    var isHot: Bool { lit >= Self.hotFrom }
}
