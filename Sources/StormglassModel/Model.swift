import Foundation

/// The six things a glance answers. The order is the display order and never changes.
public enum Metric: String, CaseIterable, Codable, Sendable, Identifiable {
    case cpu, gpu, memory, disk, network, power
    public var id: String { rawValue }
}

/// The direction of a throughput metric.
public enum Flow: String, Codable, Sendable {
    case read, write, down, up
}

/// How much a value can be trusted yet.
public enum Confidence: Int, Codable, Sendable, Comparable {
    /// Not measured yet, or the source is unavailable.
    case none
    /// First short window (about 130 ms). Shown as provisional.
    case provisional
    case settled
    public static func < (a: Confidence, b: Confidence) -> Bool { a.rawValue < b.rawValue }
}

/// One app or process group and its share of a metric.
public struct ProcessUse: Codable, Sendable, Equatable, Identifiable {
    /// Stable across samples while the same group stays alive. May contain file paths; never shown.
    public var id: String
    /// Friendly name, e.g. "Safari" or "ffmpeg".
    public var name: String
    /// The app it runs in, if that differs, e.g. "Terminal".
    public var host: String?
    /// Number of same-named processes that were summed.
    public var count: Int
    /// CPU: cores (1.0 = one core). GPU: fraction 0...1. Memory: bytes. Disk and network: bytes per second.
    /// Power: watts, estimated by macOS for processor, graphics and Neural Engine only.
    public var value: Double
    /// The real process name where `name` is a translation, e.g. "mds_stores" for "Spotlight index".
    public var process: String?
    /// One plain phrase on what a system service does or what usually keeps it busy.
    public var purpose: String?
    /// The app that most likely causes this load. An inference, so it must be worded as one.
    public var suspect: String?

    public init(id: String, name: String, host: String? = nil, count: Int = 1, value: Double,
                process: String? = nil, purpose: String? = nil, suspect: String? = nil) {
        self.id = id; self.name = name; self.host = host; self.count = count; self.value = value
        self.process = process; self.purpose = purpose; self.suspect = suspect
    }
}

public struct Reading: Codable, Sendable, Equatable, Identifiable {
    public var metric: Metric
    /// CPU and GPU: fraction 0...1 of the machine. Memory: bytes used. Disk and network: bytes per second,
    /// both directions added up. Power: watts of the whole Mac, display included, so far more than its apps add up to.
    public var total: Double?
    /// Perceptual load 0...1 for the level meter, not a share of anything: the low end of CPU and GPU is
    /// stretched, disk and network are on a log scale, memory follows the system's memory pressure.
    public var level: Double
    /// The direction of nearly all of `total`, nil when both matter.
    public var flow: Flow?
    /// Busiest first, at most three. Already steadied against flicker, so the order is kept as it is.
    public var top: [ProcessUse]
    public var confidence: Confidence
    /// Traffic was attributed past a VPN tunnel extension.
    public var viaVPN: Bool
    public var id: Metric { metric }

    public init(metric: Metric, total: Double? = nil, level: Double = 0, flow: Flow? = nil,
                top: [ProcessUse] = [], confidence: Confidence = .none, viaVPN: Bool = false) {
        self.metric = metric; self.total = total; self.level = level; self.flow = flow
        self.top = top; self.confidence = confidence; self.viaVPN = viaVPN
    }
}

public struct Snapshot: Codable, Sendable, Equatable {
    /// Always all metrics, in `Metric.allCases` order.
    public var readings: [Reading]
    /// How far the measurement has got from a first guess (0) to its usual precision (1).
    public var refinement: Double
    public init(readings: [Reading], refinement: Double = 1) { self.readings = readings; self.refinement = refinement }
    /// Nothing measured and nothing under way, for a panel that is not on screen: no part of it may animate.
    public static let resting = Snapshot(readings: Metric.allCases.map { Reading(metric: $0) }, refinement: 1)
    public static let empty = Snapshot(readings: Metric.allCases.map { Reading(metric: $0) }, refinement: 0)
    public subscript(_ metric: Metric) -> Reading {
        readings.first { $0.metric == metric } ?? Reading(metric: metric)
    }
}

/// Samples only between `start` and `stop`. After `stop` no timer, thread or child process remains.
public protocol Sampling: AnyObject, Sendable {
    /// Delivers on the main actor: at once what needs no delta, then at about 130 ms, 500 ms, 1 s and every second.
    func start(_ onSnapshot: @escaping @MainActor @Sendable (Snapshot) -> Void)
    func stop()
    /// Every two seconds instead of every second, for a panel that stays open.
    var isRelaxed: Bool { get set }
}
