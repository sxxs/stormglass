import CSampler
import Foundation

/// What one metric did between two sweeps, before smoothing.
struct Load {
    /// Per direction for disk and network; everything else uses the first number only.
    var total: (Double, Double)?
    var shares: [Group: Attribution.Share] = [:]
    /// Share of the traffic that went through a VPN, and who carried it.
    var tunnelled = 0.0
    var tunnels: Set<Group> = []
}

struct Rates {
    var cpu = Load(), gpu = Load(), disk = Load(), network = Load(), power = Load()
}

enum Difference {
    static func seconds(_ a: UInt64, _ b: UInt64) -> Double { b > a ? Double(b - a) / 1e9 : 0 }

    /// nil for a counter that ran backwards.
    static func rate(_ a: UInt64, _ b: UInt64, _ seconds: Double) -> Double? {
        seconds > 0 && b >= a ? Double(b - a) / seconds : nil
    }

    /// Interface counters may be cut to 32 bits for unprivileged readers.
    static func wrapped(_ a: UInt64, _ b: UInt64) -> UInt64 {
        if b >= a { return b - a }
        let limit: UInt64 = 1 << 32
        return a < limit && a > limit / 2 && b < limit / 2 ? limit - a + b : 0
    }

    /// The earlier counters to subtract for a process, or nil if there is no basis for a comparison.
    static func baseline(for p: ls_proc, in earlier: Raw) -> ls_proc? {
        if let old = earlier.processes.value[p.pid], old.start == p.start, old.coalition == p.coalition {
            return old.readable && p.readable ? old : nil
        }
        // Launched since then, possibly under a reused pid: all of its counters are new.
        return p.readable && p.start > earlier.ticks ? ls_proc() : nil
    }

    static func rates(from a: Raw, to b: Raw, catalog: Catalog, cores: Double) -> Rates {
        var r = Rates()
        let window = seconds(a.processes.time, b.processes.time)
        guard window > 0 else { return r }

        var cpu: [UInt64: Attribution.Coalition] = [:], disk = cpu
        var readableCPU = 0.0, readableDisk = 0.0
        for p in b.processes.value.values {
            let group = catalog.group(of: p)
            var cpuValue: Double?, diskValue: Double?
            if let old = baseline(for: p, in: a) {
                cpuValue = (rate(old.cpu, p.cpu, window) ?? 0) / 1e9
                diskValue = (rate(old.diskRead, p.diskRead, window) ?? 0) + (rate(old.diskWritten, p.diskWritten, window) ?? 0)
                readableCPU += cpuValue!
                readableDisk += diskValue!
            }
            cpu[p.coalition, default: .init(members: [])].members.append(.init(group: group, value: cpuValue, start: p.start))
            disk[p.coalition, default: .init(members: [])].members.append(.init(group: group, value: diskValue, start: p.start))
        }
        if let old = a.coalitions, let new = b.coalitions {
            let window = seconds(old.time, new.time)
            let newest = old.value.keys.max() ?? .max
            var cpuValues: [UInt64: Double] = [:], diskValues = cpuValues
            for (id, u) in new.value {
                // Ids only grow, so an unknown larger one was created since.
                guard let before = old.value[id] ?? (id > newest ? ls_coalition() : nil) else { continue }
                cpuValues[id] = (rate(before.cpu, u.cpu, window) ?? 0) / 1e9
                diskValues[id] = (rate(before.diskRead, u.diskRead, window) ?? 0) + (rate(before.diskWritten, u.diskWritten, window) ?? 0)
                cpu[id]?.hadExits = u.exited != before.exited
                cpu[id]?.app = catalog.appGroup(ofCoalition: id)
                disk[id]?.hadExits = u.exited != before.exited
                disk[id]?.app = cpu[id]?.app
            }
            if Attribution.plausible(coalitionSum: cpuValues.values.reduce(0, +), readableSum: readableCPU, ceiling: 1.5 * cores) {
                for (id, v) in cpuValues { cpu[id]?.value = v }
            }
            if Attribution.plausible(coalitionSum: diskValues.values.reduce(0, +), readableSum: readableDisk, ceiling: 100e9) {
                for (id, v) in diskValues { disk[id]?.value = v }
            }
        }

        r.cpu.shares = Attribution.shares(Array(cpu.values))
        if let old = a.cpu, let new = b.cpu, new.busy >= old.busy, new.idle >= old.idle {
            let busy = Double(new.busy - old.busy), all = busy + Double(new.idle - old.idle)
            if all > 0 { r.cpu.total = (busy / all, 0) }
        }
        charge(&r.cpu, total: r.cpu.total.map { $0.0 * cores }, floor: 0.25, share: 0.15, catalog)

        r.disk.shares = Attribution.shares(Array(disk.values))
        if let old = a.disk, let new = b.disk {
            let window = seconds(old.time, new.time)
            r.disk.total = new.value.reduce((0, 0)) { sum, drive in
                guard let before = old.value[drive.key] else { return sum }
                return (sum.0 + (rate(before.read, drive.value.read, window) ?? 0), sum.1 + (rate(before.written, drive.value.written, window) ?? 0))
            }
        }
        charge(&r.disk, total: r.disk.total.map { $0.0 + $0.1 }, floor: 1e6, share: 0.3, catalog)

        gpu(&r.gpu, from: a, to: b, catalog)
        power(&r.power, from: a, to: b, catalog)
        network(&r.network, from: a, to: b, catalog)
        return r
    }

    private static func charge(_ load: inout Load, total: Double?, floor: Double, share: Double, _ catalog: Catalog) {
        guard let total else { return }
        let charged = load.shares.values.reduce(0) { $0 + $1.value }
        if let rest = Attribution.residual(total: total, charged: charged, floor: floor, share: share) {
            load.shares[catalog.system] = .init(value: rest, count: 1)
        }
    }

    private static func gpuPerProcess(from a: Raw, to b: Raw) -> [Int32: Double] {
        let window = seconds(a.gpu.time, b.gpu.time)
        let newest = a.gpu.value.keys.max() ?? .max
        var perProcess: [Int32: Double] = [:]
        for (id, c) in b.gpu.value {
            guard let before = a.gpu.value[id]?.gpu ?? (id > newest ? 0 : nil) else { continue }
            if let v = rate(before, c.gpu, window), v > 0 { perProcess[c.pid, default: 0] += v / 1e9 }
        }
        return perProcess
    }

    /// The kernel estimates the energy of processor and graphics. Display, memory and the rest belong to nobody,
    /// so there is no residual entry here: it would nearly always lead.
    private static func power(_ load: inout Load, from a: Raw, to b: Raw, _ catalog: Catalog) {
        load.total = b.watts.map { ($0, 0) }
        let window = seconds(a.processes.time, b.processes.time)
        guard window > 0 else { return }
        var coalitions: [UInt64: Attribution.Coalition] = [:], pids: [UInt64: [Int32]] = [:]
        var readable = 0.0
        for p in b.processes.value.values {
            let watts = baseline(for: p, in: a).map { (rate($0.energy, p.energy, window) ?? 0) / 1e9 }
            readable += watts ?? 0
            coalitions[p.coalition, default: .init(members: [])].members.append(.init(group: catalog.group(of: p), value: watts, start: p.start))
            pids[p.coalition, default: []].append(p.pid)
        }
        if let old = a.coalitions, let new = b.coalitions {
            let window = seconds(old.time, new.time)
            let newest = old.value.keys.max() ?? .max
            var cpu: [UInt64: Double] = [:], other = cpu
            for (id, u) in new.value {
                guard let before = old.value[id] ?? (id > newest ? ls_coalition() : nil) else { continue }
                cpu[id] = (rate(before.cpuEnergy, u.cpuEnergy, window) ?? 0) / 1e9
                // Booked in steps of 500 ms: a shorter window sees nothing or several times too much.
                guard window > 0.3 else { continue }
                other[id] = ((rate(before.gpuEnergy, u.gpuEnergy, window) ?? 0) + (rate(before.neuralEnergy, u.neuralEnergy, window) ?? 0)) / 1e9
            }
            if Attribution.plausible(coalitionSum: cpu.values.reduce(0, +), readableSum: readable, ceiling: 500),
               other.values.reduce(0, +) < 1000 {
                let gpu = gpuPerProcess(from: a, to: b)
                for (id, watts) in cpu {
                    guard var c = coalitions[id], let members = pids[id] else { continue }
                    let graphics = other[id] ?? 0, busy = members.reduce(0) { $0 + (gpu[$1] ?? 0) }
                    // Known only for the coalition as a whole, so its members share it by their GPU time.
                    if graphics > 0, busy > 0 {
                        for (i, pid) in members.enumerated() where c.members[i].value != nil {
                            c.members[i].value! += graphics * (gpu[pid] ?? 0) / busy
                        }
                    }
                    c.value = watts + graphics
                    c.hadExits = new.value[id]?.exited != old.value[id]?.exited
                    c.app = catalog.appGroup(ofCoalition: id)
                    coalitions[id] = c
                }
            }
        }
        load.shares = Attribution.shares(Array(coalitions.values))
    }

    private static func gpu(_ load: inout Load, from a: Raw, to b: Raw, _ catalog: Catalog) {
        guard seconds(a.gpu.time, b.gpu.time) > 0 else { return }
        let perProcess = gpuPerProcess(from: a, to: b)
        for (pid, v) in perProcess {
            guard let p = b.processes.value[pid] else { continue }
            let group = catalog.group(of: p)
            load.shares[group, default: .init()].value = min(1, load.shares[group, default: .init()].value + v)
            load.shares[group]!.count += 1
        }
        // The driver's percentage is the state at one moment and jumps between 0 and 100 under a steady load. So it
        // counts only where nothing else is known, and never as proof that somebody is missing from the list.
        if !b.gpu.value.isEmpty {
            load.total = (min(1, perProcess.values.reduce(0, +)), 0)
        } else if let percent = b.gpuPercent {
            load.total = (Double(percent) / 100, 0)
        }
    }

    private static func network(_ load: inout Load, from a: Raw, to b: Raw, _ catalog: Catalog) {
        let window = seconds(a.interfaces.time, b.interfaces.time)
        if window > 0, !b.interfaces.value.isEmpty {
            var received: UInt64 = 0, sent: UInt64 = 0
            for (name, new) in b.interfaces.value {
                guard let old = a.interfaces.value[name] else { continue }
                received += wrapped(old.received, new.received)
                sent += wrapped(old.sent, new.sent)
            }
            load.total = (Double(received) / window, Double(sent) / window)
        }
        guard let old = a.network, let new = b.network, a.networkSource == b.networkSource else { return }
        let netWindow = seconds(old.time, new.time), kernelWindow = seconds(a.kernelNetworkTime, b.kernelNetworkTime)
        guard netWindow > 0 else { return }
        var groups: [Group] = [], flows: [Attribution.Flow] = [], kernel: Int?
        for (pid, count) in new.value {
            // A process that just exited is still in the earlier sweep; its last bytes belong to it.
            let p = b.processes.value[pid] ?? a.processes.value[pid]
            // The kernel's counter covers the time since boot; without an earlier value it says nothing.
            if pid == 0, old.value[0] == nil { continue }
            // A pid that changed hands keeps no old counters of its own; the sum still counts each byte once.
            let before = old.value[pid] ?? NetCount(tunnelled: count.tunnelled.map { _ in 0 })
            let window = pid == 0 ? kernelWindow : netWindow
            let rate = (rate(before.received, count.received, window) ?? 0) + (rate(before.sent, count.sent, window) ?? 0)
            guard rate > 0 else { continue }
            var tunnelled = count.tunnelled.map { self.rate(before.tunnelled ?? 0, $0, window) ?? 0 } ?? rate
            // Here everyone but the kernel tells the tunnelled part; the kernel's is worked out below.
            if pid == 0, b.networkSource == 0 { tunnelled = 0; kernel = flows.count }
            // Nobody left to name, but these bytes must still not be blamed on the VPN extension.
            groups.append(pid == 0 && !b.drives.isEmpty ? catalog.networkDrive : p.map(catalog.group(of:)) ?? catalog.system)
            flows.append(.init(rate: rate, tunnelled: tunnelled, isTunnel: p.map(catalog.isTunnel) ?? false))
        }
        if let kernel, let total = load.total {
            flows[kernel].tunnelled = Attribution.tunnelledPart(of: kernel, in: flows, total: total.0 + total.1)
        }
        let (rates, tunnelled) = Attribution.lookPastTunnels(flows)
        load.tunnelled = tunnelled
        load.tunnels = Set(zip(groups, flows).filter { $1.isTunnel }.map(\.0))
        for (group, rate) in zip(groups, rates) where rate > 0 && group != catalog.system {
            load.shares[group, default: .init()].value += rate
            load.shares[group]!.count += 1
        }
        charge(&load, total: load.total.map { $0.0 + $0.1 }, floor: 100e3, share: 0.4, catalog)
    }

    /// Memory needs no difference, only the current footprints.
    static func memory(_ raw: Raw, catalog: Catalog) -> Load {
        var load = Load()
        guard let host = raw.memory else { return load }
        load.total = (Double(host.used), 0)
        var coalitions: [UInt64: Attribution.Coalition] = [:]
        var readable = 0.0
        for p in raw.processes.value.values {
            let value = p.readable ? Double(p.footprint) : nil
            readable += value ?? 0
            coalitions[p.coalition, default: .init(members: [])].members.append(.init(group: catalog.group(of: p), value: value))
        }
        if let usage = raw.coalitions?.value {
            let sum = usage.values.reduce(0) { $0 + Double($1.footprint) }
            if Attribution.plausible(coalitionSum: sum, readableSum: readable, ceiling: 4 * Double(host.physical)) {
                for (id, u) in usage {
                    // Only hidden members can explain a gap here; exited processes hold no memory.
                    guard coalitions[id]?.members.contains(where: { $0.value == nil }) == true else { continue }
                    coalitions[id]!.value = Double(u.footprint)
                    coalitions[id]!.app = catalog.appGroup(ofCoalition: id)
                }
            }
        }
        load.shares = Attribution.shares(Array(coalitions.values))
        return load
    }
}
