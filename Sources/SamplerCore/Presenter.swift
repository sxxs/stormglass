import StormglassModel

/// Turns loads into readings and carries smoothing and leader state from sample to sample.
final class Presenter {
    private struct Track {
        var items = Smoother<Group>()
        var directions = Smoother<Int>()
        var leader = Leader<Group>()
        var counts: [Group: Int] = [:]
        var tunnelled = 0.0
        var viaVPN = false
        var isOneWay = false
    }

    private var tracks: [Metric: Track] = [:]
    private(set) var snapshot = Snapshot.empty
    private var drawing: Group?

    /// WindowServer draws on behalf of others. Whoever keeps the GPU busiest next to it is the likely reason,
    /// provided one app clearly stands out.
    static func suspect(_ gpu: [Group: Double], current: Group?) -> Group? {
        let others = gpu.filter { $0.key.service != "WindowServer" && $0.key.kind != .system && $0.value >= 0.02 }
            .sorted { ($0.value, $1.key.id) > ($1.value, $0.key.id) }
        guard let first = others.first else { return nil }
        if let current, let value = gpu[current], value >= 0.02, value >= 0.8 * first.value { return current }
        return others.count == 1 || first.value >= 1.5 * others[1].value ? first.key : nil
    }

    private static func title(_ group: Group) -> String { Explanation.of(group).title ?? DisplayName.of(group).name }

    static func floor(_ metric: Metric) -> Double {
        switch metric {
        case .cpu: 0.02
        case .gpu: 0.005
        case .memory: 1e6
        case .disk: 20e3
        case .network: 1e3
        case .power: 0.05
        }
    }

    /// average: false for the first two windows, which both start at the baseline and replace each other.
    func update(_ metric: Metric, with load: Load, confidence: Confidence, average: Bool,
                alive: Set<Group>, memory: (Double, Int, Int)? = nil, cores: Double = 1, drives: [String] = []) {
        var t = tracks[metric] ?? Track()
        let isAlive: (Group) -> Bool = { alive.contains($0) || $0.kind == .system || $0.kind == .networkDrive }
        let values = load.shares.mapValues(\.value)
        for (g, s) in load.shares where s.count > 0 { t.counts[g] = s.count }
        let sums = load.total.map { [0: $0.0, 1: $0.1] }
        if average {
            // The share of a process that quit leaves the total together with it. Otherwise the meter
            // would stay high for seconds with nobody to blame.
            let before = t.items.values.values.reduce(0, +)
            let gone = t.items.values.reduce(0) { $0 + (isAlive($1.key) || values[$1.key] != nil ? 0 : $1.value) }
            // Most of the power belongs to no process, so there one that quits says little about the total.
            // Load that nobody was named for stays, so the share refers to the whole, for CPU in cores.
            let whole = max(before, t.directions.values.values.reduce(0, +) * (metric == .cpu ? cores : 1))
            if gone > 0, metric != .power { t.directions.scale(by: 1 - gone / whole) }
            t.items.add(values, alive: isAlive, floor: Self.floor(metric) / 4)
            if let sums {
                // The power figure is an average over a second already.
                if metric == .power { t.directions.reset(to: sums) } else { t.directions.add(sums, alive: { _ in true }, floor: 0) }
            }
        } else {
            t.items.reset(to: values)
            t.directions.reset(to: sums ?? [:])
        }
        t.counts = t.counts.filter { t.items.values[$0.key] != nil }

        let ranked = t.items.values.filter { $0.value >= Self.floor(metric) }
            .sorted { ($0.value, $1.key.id) > ($1.value, $0.key.id) }.map { (key: $0.key, value: $0.value) }
        // A name from the first short window has no right to stay against a longer one.
        let settled = t.leader.settle(ranked, patience: average ? 2 : 1, alive: isAlive)

        t.tunnelled = average ? (t.tunnelled + load.tunnelled) / 2 : load.tunnelled
        // Two thresholds, so that a mix of direct and tunnelled traffic does not make the label flicker.
        t.viaVPN = t.tunnelled > (t.viaVPN ? 0.35 : 0.6)
        let leadsTunnel = settled.first.map { load.tunnels.contains($0.key) } ?? true

        if metric == .gpu { drawing = Self.suspect(t.items.values, current: drawing) }

        var r = Reading(metric: metric, viaVPN: t.viaVPN && !leadsTunnel)
        r.top = settled.prefix(3).map { entry in
            let name = DisplayName.of(entry.key)
            var count = 1
            if case .tool = entry.key.kind { count = max(1, t.counts[entry.key] ?? 1) }
            let about = Explanation.of(entry.key)
            var use = ProcessUse(id: entry.key.id, name: about.title ?? name.name, host: name.host, count: count, value: entry.value,
                                 process: about.title == nil ? nil : entry.key.service, purpose: about.purpose)
            if entry.key.kind == .networkDrive { use.host = drives.count == 1 ? DisplayName.clean(drives[0]) : "\(drives.count) drives" }
            if metric == .cpu || metric == .gpu || metric == .power, entry.key.service == "WindowServer" { use.suspect = drawing.map(Self.title) }
            return use
        }
        if load.total != nil {
            let a = t.directions.values[0] ?? 0, b = t.directions.values[1] ?? 0
            r.total = a + b
            // The label stands beside the sum, so it is there only if nearly all goes one way. Two thresholds against flicker.
            t.isOneWay = max(a, b) > (t.isOneWay ? 0.8 : 0.9) * (a + b)
            r.confidence = confidence
            switch metric {
            case .cpu:
                // Counted in different places a few milliseconds apart; the part must not exceed the whole.
                r.total = min(1, max(a, (r.top.map(\.value).max() ?? 0) / cores))
                r.level = Scale.share(r.total!)
            case .gpu:
                r.total = min(1, a)
                r.level = Scale.share(r.total!)
            case .memory:
                if let memory { r.level = Scale.memory(freePercent: memory.1, pressure: memory.2, usedShare: memory.0) }
            case .disk:
                r.level = Scale.disk(a + b)
                if t.isOneWay { r.flow = a >= b ? .read : .write }
            case .network:
                r.level = Scale.network(a + b)
                if t.isOneWay { r.flow = a >= b ? .down : .up }
            case .power:
                // The meter of the whole Mac lags a second or two behind the apps.
                r.total = max(a, t.items.values.values.reduce(0, +))
                r.level = Scale.power(r.total!)
            }
        }
        tracks[metric] = t
        snapshot.readings[Metric.allCases.firstIndex(of: metric)!] = r
    }

    /// After sleep the averages describe a time long gone.
    func forget() { tracks = [:]; drawing = nil }
}
