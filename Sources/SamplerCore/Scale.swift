import Foundation

/// Maps raw readings to the perceptual 0...1 load of the level meter.
enum Scale {
    /// Position of a rate between a quiet and a flat-out value, in decades.
    static func log(_ rate: Double, quiet: Double, full: Double) -> Double {
        guard rate > quiet else { return 0 }
        return min(1, log10(rate / quiet) / log10(full / quiet))
    }

    /// CPU and GPU as a share 0...1 of the machine. Linear, one busy core of twelve would light the same
    /// single segment as an idle Mac, so the low end is stretched: 8% is a quarter, 30% half, 70% five sixths.
    static func share(_ fraction: Double) -> Double {
        fraction.isFinite ? pow(min(max(fraction, 0), 1), 0.6) : 0
    }

    /// 1 MB/s is a fifth, 100 MB/s two thirds, a fast internal SSD at full speed the whole meter.
    static func disk(_ rate: Double) -> Double { log(rate, quiet: 100e3, full: 3e9) }

    /// 1 MB/s is about half, gigabit speed the whole meter.
    static func network(_ rate: Double) -> Double { log(rate, quiet: 10e3, full: 125e6) }

    /// 16 W, a laptop in light use, is three segments of eight; 80 W, one working flat out, seven.
    static func power(_ watts: Double) -> Double { log(watts, quiet: 4, full: 150) }

    /// Used memory says little on macOS, because it fills RAM on purpose. The kernel's own
    /// pressure state picks the zone, the share it can still free up the position inside it.
    static func memory(freePercent: Int, pressure: Int, usedShare: Double) -> Double {
        let taken = freePercent >= 0 ? 1 - Double(min(freePercent, 100)) / 100 : min(max(usedShare, 0), 1)
        switch pressure {
        case 4...: return min(1, 0.92 + 0.08 * taken)
        case 2...: return 0.70 + 0.18 * taken
        default: return min(0.60, 0.75 * taken)
        }
    }
}
