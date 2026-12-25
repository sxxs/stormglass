import CSampler
import Foundation

struct Options: Sendable {
    /// Both exist to test the fallbacks on a Mac where the private interfaces still work.
    var useNetworkStatistics = true
    var useCoalitions = true
}

/// All cumulative counters at one moment. Every source has its own time stamp, because a sweep takes
/// several milliseconds and the first window is only 130 ms long.
struct Raw {
    struct Timed<Value> { var value: Value; var time: UInt64 }

    var ticks: UInt64 = 0
    /// Time spent asleep since boot, in nanoseconds.
    var slept: UInt64 = 0
    var processes = Timed<[Int32: ls_proc]>(value: [:], time: 0)
    var coalitions: Timed<[UInt64: ls_coalition]>?
    var cpu: (busy: UInt64, idle: UInt64)?
    var gpuPercent: Int?
    var gpu = Timed<[UInt64: ls_gpu_client]>(value: [:], time: 0)
    /// Per drive, as the counters of an ejected one disappear.
    var disk: Timed<[UInt64: ls_drive]>?
    var interfaces = Timed<[String: (received: UInt64, sent: UInt64)]>(value: [:], time: 0)
    var network: Timed<[Int32: NetCount]>?
    /// When the kernel's own counter, pid 0, was read. It comes later than the others.
    var kernelNetworkTime: UInt64 = 0
    /// Counters of different network sources must not be subtracted from each other.
    var networkSource = 0
    /// Names of the mounted network volumes.
    var drives: [String] = []
    var memory: ls_memory?
    /// What the whole Mac draws right now.
    var watts: Double?
}

/// Takes counter sweeps. Owned by one session and used on its queue only.
final class Sweeper {
    private let options: Options
    private let children: ChildRunner
    private var net: NetSource?
    private var usesNettop = false
    private let power = ls_power_open()

    init(options: Options, children: ChildRunner) {
        self.options = options
        self.children = children
    }

    deinit { ls_power_close(power) }

    /// The manager is handed out so that stop() can close it without waiting for the queue.
    func open() -> NetSource? {
        net = options.useNetworkStatistics ? NetSource() : nil
        usesNettop = net == nil
        return net
    }

    /// Called once the framework had ample time to answer.
    func checkNetwork() {
        guard let net, !net.isHeard else { return }
        net.destroy()
        self.net = nil
        usesNettop = true
    }

    func sweep(isCancelled: () -> Bool) -> Raw? {
        var raw = Raw()
        raw.ticks = mach_absolute_time()
        let awake = ls_now()
        raw.slept = ls_now_with_sleep() &- awake
        sweepProcesses(&raw)
        if isCancelled() { return nil }
        var busy: UInt64 = 0, idle: UInt64 = 0
        if ls_cpu_ticks(&busy, &idle) { raw.cpu = (busy, idle) }
        sweepGPU(&raw)
        if isCancelled() { return nil }
        withUnsafeTemporaryAllocation(of: ls_drive.self, capacity: 64) { buffer in
            let drives = buffer[..<Int(ls_disk(buffer.baseAddress, 64))]
            if !drives.isEmpty { raw.disk = .init(value: Dictionary(uniqueKeysWithValues: drives.map { ($0.entry, $0) }), time: ls_now()) }
        }
        withUnsafeTemporaryAllocation(of: ls_interface.self, capacity: 64) { buffer in
            let n = Int(ls_interfaces(buffer.baseAddress, 64))
            raw.interfaces.time = ls_now()
            for var i in buffer[..<n] {
                let name = withUnsafeBytes(of: &i.name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
                raw.interfaces.value[name] = (i.received, i.sent)
            }
        }
        raw.drives = Self.networkDrives()
        let watts = ls_system_watts(power)
        if watts >= 0 { raw.watts = watts }
        var memory = ls_memory()
        if ls_memory_usage(&memory) { raw.memory = memory }
        if isCancelled() { return nil }
        if let net {
            raw.network = .init(value: net.counts(timeout: 0.1), time: ls_now())
            // The framework withholds the kernel's own sockets, and network drives run over those.
            let kernel = ["/usr/bin/nettop", "-P", "-n", "-x", "-L", "1", "-t", "external", "-J", "bytes_in,bytes_out", "-p", "0"]
            raw.network!.value[0] = children.run(kernel, timeout: 0.2).flatMap { Parse.nettop($0)[0] }
            raw.kernelNetworkTime = ls_now()
        } else if usesNettop {
            raw.networkSource = 1
            let arguments = ["/usr/bin/nettop", "-P", "-n", "-x", "-L", "1", "-t", "external", "-J", "bytes_in,bytes_out"]
            if let text = children.run(arguments) { raw.network = .init(value: Parse.nettop(text), time: ls_now()) }
            raw.kernelNetworkTime = raw.network?.time ?? 0
        }
        return isCancelled() ? nil : raw
    }

    private static func networkDrives() -> [String] {
        // MNT_NOWAIT: a server that went away must not block us.
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        let capacity = Int(count) + 4
        let list = UnsafeMutablePointer<statfs>.allocate(capacity: capacity)
        defer { list.deallocate() }
        let n = getfsstat(list, Int32(capacity * MemoryLayout<statfs>.stride), MNT_NOWAIT)
        func text<T>(_ field: T) -> String {
            withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        let types: Set = ["smbfs", "nfs", "afpfs", "webdav"]
        var names: [String] = []
        for i in 0..<max(0, Int(n)) {
            // Hidden mounts are folders inside a volume that is listed anyway.
            guard list[i].f_flags & UInt32(MNT_DONTBROWSE) == 0, types.contains(text(list[i].f_fstypename)) else { continue }
            names.append((text(list[i].f_mntonname) as NSString).lastPathComponent)
        }
        return names.sorted()
    }

    private func sweepProcesses(_ raw: inout Raw) {
        let capacity = ls_process_capacity()
        var list = [ls_proc](unsafeUninitializedCapacity: Int(capacity)) { buffer, count in
            count = Int(ls_processes(buffer.baseAddress, capacity))
        }
        // The fallback must work without the ids, too.
        if !options.useCoalitions { for i in list.indices { list[i].coalition = 0 } }
        raw.processes = .init(value: Dictionary(list.map { ($0.pid, $0) }, uniquingKeysWith: { $1 }), time: ls_now())
        guard options.useCoalitions, ls_coalition_available() else { return addHiddenProcesses(&raw) }
        var usage: [UInt64: ls_coalition] = [:]
        for p in list where p.coalition != 0 && usage[p.coalition] == nil {
            var u = ls_coalition()
            if ls_coalition_usage(p.coalition, &u) { usage[p.coalition] = u }
        }
        if usage.isEmpty { return addHiddenProcesses(&raw) }
        raw.coalitions = .init(value: usage, time: ls_now())
    }

    /// Without coalitions only the setuid ps sees CPU time and memory of other users' processes.
    private func addHiddenProcesses(_ raw: inout Raw) {
        guard let text = children.run(["/bin/ps", "-Axo", "pid=,time=,rss="]) else { return }
        for (pid, usage) in Parse.ps(text) {
            guard var p = raw.processes.value[pid], !p.readable else { continue }
            p.readable = true
            p.cpu = usage.cpu
            p.footprint = usage.memory
            raw.processes.value[pid] = p
        }
    }

    private func sweepGPU(_ raw: inout Raw) {
        var percent: Int32 = -1
        withUnsafeTemporaryAllocation(of: ls_gpu_client.self, capacity: 4096) { buffer in
            let n = Int(ls_gpu(&percent, buffer.baseAddress, 4096))
            raw.gpu.time = ls_now()
            for c in buffer[..<n] { raw.gpu.value[c.entry] = c }
        }
        if percent >= 0 { raw.gpuPercent = Int(min(percent, 100)) }
    }
}
