import Foundation
import StormglassModel

/// The interface is English throughout, so numbers do not follow the region setting either.
enum Format {
    private static let locale = Locale(identifier: "en_US_POSIX")

    static func percent(_ fraction: Double) -> String {
        let p = clean(fraction) * 100
        return p > 0 && p < 1 ? "<1%" : "\(Int(min(p, 100).rounded()))%"
    }

    static func cores(_ cores: Double) -> String {
        let c = clean(cores)
        if c < 0.05 { return "<0.1 cores" }
        let s = c < 9.95 ? decimal(c, 1) : decimal(c, 0)
        return s == "1.0" ? "1 core" : "\(s) cores"
    }

    /// 1024-based, like Activity Monitor.
    static func memory(_ bytes: Double) -> String {
        scaled(clean(bytes), base: 1024, units: ["B", "KB", "MB", "GB", "TB"], floor: 2, decimalBelow: 99.95)
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        scaled(clean(bytesPerSecond), base: 1000, units: ["B/s", "KB/s", "MB/s", "GB/s", "TB/s"], floor: 1, decimalBelow: 9.95)
    }

    static func watts(_ watts: Double) -> String {
        let w = clean(watts)
        return w > 0 && w < 0.05 ? "<0.1 W" : "\(decimal(w, w < 9.95 ? 1 : 0)) W"
    }

    static func total(_ reading: Reading) -> String? {
        guard let total = reading.total, reading.confidence != .none else { return nil }
        switch reading.metric {
        case .cpu, .gpu: return percent(total)
        case .memory: return memory(total)
        case .disk, .network: return rate(total)
        case .power: return watts(total)
        }
    }

    static func share(_ use: ProcessUse, of metric: Metric) -> String {
        switch metric {
        case .cpu: cores(use.value)
        case .gpu: percent(use.value)
        case .memory: memory(use.value)
        case .disk, .network: rate(use.value)
        case .power: "≈ " + watts(use.value)
        }
    }

    private static func clean(_ v: Double) -> Double { v.isFinite ? max(0, v) : 0 }

    private static func decimal(_ v: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", locale: locale, v)
    }

    /// At most three digits, and never a unit smaller than `units[floor]`.
    private static func scaled(_ value: Double, base: Double, units: [String], floor: Int, decimalBelow: Double) -> String {
        var v = value / pow(base, Double(floor)), i = floor
        while v >= 999.5, i < units.count - 1 { v /= base; i += 1 }
        if i == floor, v > 0, v < 1 { return "<1 \(units[i])" }
        return "\(decimal(v, i > floor && v < decimalBelow ? 1 : 0)) \(units[i])"
    }
}

extension Metric {
    var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memory"
        case .disk: "Disk"
        case .network: "Network"
        case .power: "Power"
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "cube"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "network"
        case .power: "bolt"
        }
    }
}

extension Snapshot {
    /// Whether a metric that needs two samples has settled. Memory is settled from the first frame and
    /// proves nothing: judged by it, every other row would read "Not available" until its first value.
    var hasSettledRate: Bool { readings.contains { $0.metric != .memory && $0.confidence == .settled } }

    /// The whole panel in words.
    public func spoken(expanded: Bool, stuck: [StuckApp] = []) -> String {
        let rows = Metric.allCases.map {
            let text = RowText(self[$0], othersMeasured: hasSettledRate)
            var counter = SegmentCounter()
            counter.update(level: self[$0].level, confidence: self[$0].confidence)
            let hot = counter.isHot && self[$0].confidence == .settled
            return "\(text.title): \(text.spoken(expanded: expanded, hot: hot))"
        }
        return (rows + (stuck.isEmpty ? [] : [stuck.spoken])).joined(separator: ". ")
    }
}

/// What a row says, worked out once for both the eye and VoiceOver.
struct RowText {
    enum State { case waiting, unavailable, idle, unattributed, busy }
    let state: State
    let title: String
    let flow: Flow?
    let value: String?
    let top: [ProcessUse]
    let metric: Metric
    let viaVPN: Bool

    init(_ r: Reading, othersMeasured: Bool) {
        metric = r.metric
        title = r.metric.title
        value = Format.total(r)
        viaVPN = r.viaVPN
        top = Array(r.top.prefix(3))
        flow = r.confidence != .none && (r.total ?? 0) > 0 ? r.flow : nil
        // The contract has no separate flag: a source that stays silent while others have settled is missing.
        if r.confidence == .none { state = othersMeasured ? .unavailable : .waiting }
        else if !top.isEmpty { state = .busy }
        else if r.level < 0.025 { state = .idle }
        else { state = r.confidence == .provisional ? .waiting : .unattributed }
    }

    /// What the expanded view says below the meter.
    var note: String? {
        // Otherwise the figures on the right look like parts of the total on the left.
        if metric == .power { return "Whole Mac with display. Apps: processor, graphics, Neural Engine" }
        if case .busy = state { return top[0].purpose }
        return nil
    }

    /// The second line below the leading process.
    func detail(_ use: ProcessUse) -> String {
        var parts = [Format.share(use, of: metric)]
        if viaVPN { parts.append("via VPN") }
        // One addition is enough for a glance: the likely cause, else where it runs, else the real name.
        if let suspect = use.suspect { parts.append("likely \(suspect)") }
        else if let more = use.host ?? use.process { parts.append(more) }
        return parts.joined(separator: " · ")
    }

    /// hot: the row wears the warning colour, which for memory cannot be told from the figure.
    func spoken(expanded: Bool, hot: Bool = false) -> String {
        let spokenTotal = spokenTotal.map { hot ? $0 + (metric == .memory ? ", high memory pressure" : ", high load") : $0 }
        switch state {
        case .waiting: return [spokenTotal, "measuring"].compactMap { $0 }.joined(separator: ", ")
        case .unattributed: return [spokenTotal, "process unknown"].compactMap { $0 }.joined(separator: ", ")
        case .unavailable: return "Not available"
        case .idle: return [spokenTotal, "idle"].compactMap { $0 }.joined(separator: ", ")
        case .busy:
            let names = top.prefix(expanded ? 3 : 1).map { use in
                [use.name, use.count > 1 ? "\(use.count) processes" : nil, Format.share(use, of: metric),
                 use.host.map { "in \($0)" }, use.suspect.map { "probably because of \($0)" },
                 expanded ? use.purpose : nil].compactMap { $0 }.joined(separator: ", ")
            }
            return ([spokenTotal] + names + [viaVPN ? "via VPN" : nil, expanded && metric == .power ? note : nil]).compactMap { $0 }.joined(separator: ". ")
        }
    }

    private var spokenTotal: String? {
        guard let value else { return nil }
        let direction: String? = switch flow {
        case .read: "reading"
        case .write: "writing"
        case .down: "receiving"
        case .up: "sending"
        case nil: nil
        }
        return [direction, value].compactMap { $0 }.joined(separator: " ")
    }
}
