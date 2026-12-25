/// Decides who is charged for a load. Pure, so that every rule can be tested without a Mac under load.
enum Attribution {
    struct Member {
        var group: Group
        /// nil when the kernel refuses to tell, which is the case for other users' processes.
        var value: Double?
        /// Launch time, 0 when unknown.
        var start: UInt64 = 0
    }

    struct Coalition {
        /// Includes unreadable and exited members. nil when only per-process data exists.
        var value: Double?
        var members: [Member]
        /// The app that owns the coalition, if any.
        var app: Group?
        /// Whether members exited since the last sample.
        var hadExits = false
    }

    struct Share: Equatable {
        var value = 0.0
        var count = 0
    }

    static func shares(_ coalitions: [Coalition]) -> [Group: Share] {
        var result: [Group: Share] = [:]
        for c in coalitions {
            var known = 0.0
            for m in c.members {
                guard let v = m.value, v > 0 else { continue }
                known += v
                result[m.group, default: Share()].value += v
                result[m.group]!.count += 1
            }
            guard let total = c.value else { continue }
            let rest = total - known
            // The two counters are read a few milliseconds apart, so a small rest is only noise.
            guard rest > 0, rest > 0.1 * total, let heir = heir(of: c) else { continue }
            result[heir.group, default: Share()].value += rest
            result[heir.group]!.count += heir.count
        }
        return result
    }

    /// Who is charged for load inside a coalition that no readable member admits to.
    private static func heir(of c: Coalition) -> (group: Group, count: Int)? {
        var hidden: [Group: Int] = [:]
        for m in c.members where m.value == nil { hidden[m.group, default: 0] += 1 }
        // launchd shares the kernel's coalition but does next to nothing itself.
        if let kernel = hidden.first(where: { $0.key.isKernel }) { return (kernel.key, kernel.value) }
        if c.app != nil { hidden = hidden.filter { !Naming.isWrapper($0.key) } }
        // After an exit the rest may just as well come from the exited child, e.g. a compiler run.
        if hidden.count == 1, !(c.hadExits && c.app != nil) { return (hidden.first!.key, hidden.first!.value) }
        if let app = c.app { return (app, 0) }
        // No app: a daemon. The most frequent hidden name is as good as it gets, ties go by name.
        if let g = hidden.max(by: { ($0.value, $1.key.id) < ($1.value, $0.key.id) }) { return (g.key, g.value) }
        // All readable: the one that started first is normally the program launchd started, and the others its children.
        return c.members.min { ($0.start, $0.group.id) < ($1.start, $1.group.id) }.map { ($0.group, 0) }
    }

    /// Host total minus everything charged, if it is too large to be measurement noise.
    static func residual(total: Double, charged: Double, floor: Double, share: Double) -> Double? {
        let rest = total - charged
        return rest > floor && rest > share * total ? rest : nil
    }

    struct Flow {
        var rate: Double
        /// The part of it that went through a tunnel interface.
        var tunnelled: Double
        var isTunnel: Bool
    }

    /// The tunnelled part of a flow whose source cannot tell. total is what passed the physical interfaces: a flow
    /// inside a tunnel is in there only as the tunnel's own traffic, a direct one adds to it.
    static func tunnelledPart(of index: Int, in flows: [Flow], total: Double) -> Double {
        let carried = flows.reduce(0) { $0 + ($1.isTunnel ? $1.rate : 0) }
        let others = flows.indices.reduce(0) { $0 + ($1 == index || flows[$1].isTunnel ? 0 : flows[$1].rate - flows[$1].tunnelled) }
        return min(max(0, carried + others + flows[index].rate - total), flows[index].rate, carried)
    }

    /// A VPN extension carries the same bytes again. It keeps only what no other process explains.
    /// tunnelled: share of the other processes' traffic that went through a VPN.
    static func lookPastTunnels(_ flows: [Flow]) -> (rates: [Double], tunnelled: Double) {
        let carried = flows.reduce(0) { $0 + ($1.isTunnel ? $1.rate : 0) }
        let others = flows.filter { !$0.isTunnel }
        let explained = others.reduce(0) { $0 + $1.tunnelled }
        guard carried > 0, explained > 0 else { return (flows.map(\.rate), 0) }
        // Encapsulation adds headers, hence the 15 percent.
        let keep = max(0, 1 - 1.15 * explained / carried)
        return (flows.map { $0.isTunnel ? $0.rate * keep : $0.rate }, min(1, explained / others.reduce(0) { $0 + $1.rate }))
    }

    /// Coalition fields have no documented layout. Accept them only while they agree with public counters.
    static func plausible(coalitionSum: Double, readableSum: Double, ceiling: Double) -> Bool {
        coalitionSum.isFinite && coalitionSum >= 0.5 * readableSum && coalitionSum <= ceiling
    }
}
