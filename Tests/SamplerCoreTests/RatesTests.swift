import CSampler
import Foundation
import Testing
@testable import SamplerCore

/// Two sweeps written by hand, one second apart, and the figures that have to come out.
@Suite struct RatesTests {
    /// Two processes that exist, so that the catalog gives them different names.
    private let me = getpid(), launchd: Int32 = 1
    private let catalog = Catalog()
    private let second: UInt64 = 1_000_000_000

    private func process(_ pid: Int32, coalition: UInt64 = 5, cpu: UInt64 = 0, read: UInt64 = 0, written: UInt64 = 0, energy: UInt64 = 0) -> ls_proc {
        ls_proc(pid: pid, readable: true, coalition: coalition, start: 1, image: 1, cpu: cpu, footprint: 0,
                diskRead: read, diskWritten: written, energy: energy)
    }

    private func raw(at time: UInt64, _ processes: [ls_proc]) -> Raw {
        var r = Raw()
        r.ticks = time
        r.processes = .init(value: Dictionary(uniqueKeysWithValues: processes.map { ($0.pid, $0) }), time: time)
        r.interfaces.time = time
        r.gpu.time = time
        r.kernelNetworkTime = time
        return r
    }

    private func isClose(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) <= 1e-6 * max(1, abs(b)) } ?? false }

    @Test func processCountersBecomeCoresBytesAndWatts() {
        let p = process(me, cpu: 1_000, read: 10, written: 20, energy: 30)
        let q = process(me, cpu: 1_000 + 1_500_000_000, read: 10 + 3_000_000, written: 20 + 5_000_000, energy: 30 + 4_000_000_000)
        let r = Difference.rates(from: raw(at: second, [p]), to: raw(at: 2 * second, [q]), catalog: catalog, cores: 8)
        let group = catalog.group(of: q)
        #expect(isClose(r.cpu.shares[group]?.value, 1.5))
        #expect(isClose(r.disk.shares[group]?.value, 8e6))
        #expect(isClose(r.power.shares[group]?.value, 4))
    }

    @Test func coalitionCountersBecomeCoresBytesAndWatts() {
        var a = raw(at: second, [process(me)]), b = raw(at: 2 * second, [process(me, cpu: 1_000_000_000, read: 2_000_000, energy: 2_000_000_000)])
        a.coalitions = .init(value: [5: ls_coalition()], time: second)
        b.coalitions = .init(value: [5: ls_coalition(exited: 0, cpu: 2_000_000_000, diskRead: 3_000_000, diskWritten: 1_000_000, footprint: 0,
                                                     cpuEnergy: 3_000_000_000, gpuEnergy: 6_000_000_000, neuralEnergy: 1_000_000_000)], time: 2 * second)
        let r = Difference.rates(from: a, to: b, catalog: catalog, cores: 8)
        let group = catalog.group(of: process(me))
        #expect(isClose(r.cpu.shares[group]?.value, 2))
        #expect(isClose(r.disk.shares[group]?.value, 4e6))
        // Processor, graphics and Neural Engine.
        #expect(isClose(r.power.shares[group]?.value, 10))
    }

    @Test func networkAddsBothDirectionsAndIgnoresAKernelCounterWithoutAStart() {
        var a = raw(at: second, [process(0), process(me)]), b = raw(at: 2 * second, [process(0), process(me)])
        a.network = .init(value: [me: NetCount(received: 100, sent: 100, tunnelled: 0)], time: second)
        b.network = .init(value: [me: NetCount(received: 100 + 2_000_000, sent: 100 + 500_000, tunnelled: 0),
                                  0: NetCount(received: 900_000_000, sent: 0)], time: 2 * second)
        a.interfaces.value = ["en0": (0, 0)]
        b.interfaces.value = ["en0": (2_100_000, 600_000)]
        let r = Difference.rates(from: a, to: b, catalog: catalog, cores: 8).network
        #expect(isClose(r.total?.0, 2.1e6) && isClose(r.total?.1, 0.6e6))
        #expect(isClose(r.shares[catalog.group(of: process(me))]?.value, 2.5e6))
        #expect(r.shares.count == 1)
    }

    @Test func kernelTrafficHasItsOwnWindow() {
        var a = raw(at: second, [process(0)]), b = raw(at: 2 * second, [process(0)])
        a.network = .init(value: [0: NetCount(received: 0, sent: 0)], time: second)
        b.network = .init(value: [0: NetCount(received: 4_000_000, sent: 0)], time: 2 * second)
        b.kernelNetworkTime = 3 * second
        b.drives = ["Archive"]
        #expect(isClose(Difference.rates(from: a, to: b, catalog: catalog, cores: 8).network.shares[catalog.networkDrive]?.value, 2e6))
    }

    @Test func gpuTotalIsWhatTheClientsUsedAndNotTheMomentaryPercentage() {
        var a = raw(at: second, [process(me), process(launchd)]), b = raw(at: 2 * second, [process(me), process(launchd)])
        a.gpu.value = [10: ls_gpu_client(entry: 10, pid: me, gpu: 7), 11: ls_gpu_client(entry: 11, pid: launchd, gpu: 0)]
        b.gpu.value = [10: ls_gpu_client(entry: 10, pid: me, gpu: 7 + 150_000_000), 11: ls_gpu_client(entry: 11, pid: launchd, gpu: 50_000_000)]
        for percent in [0, 90] {
            b.gpuPercent = percent
            let r = Difference.rates(from: a, to: b, catalog: catalog, cores: 8).gpu
            #expect(isClose(r.total?.0, 0.2))
            #expect(isClose(r.shares[catalog.group(of: process(me))]?.value, 0.15))
            #expect(r.shares[catalog.system] == nil)
        }
        // Without counters the percentage is all there is, and nobody is accused.
        b.gpu.value = [:]
        let r = Difference.rates(from: a, to: b, catalog: catalog, cores: 8).gpu
        #expect(isClose(r.total?.0, 0.9) && r.shares.isEmpty)
    }

    @Test func onlyDrivesPresentInBothSweepsCount() {
        var a = raw(at: second, []), b = raw(at: 2 * second, [])
        a.disk = .init(value: [1: ls_drive(entry: 1, read: 700, written: 0), 2: ls_drive(entry: 2, read: 200_000_000_000, written: 0)], time: second)
        b.disk = .init(value: [1: ls_drive(entry: 1, read: 700 + 3_000_000, written: 1_000_000), 3: ls_drive(entry: 3, read: 5_000_000_000, written: 0)], time: 2 * second)
        let total = Difference.rates(from: a, to: b, catalog: catalog, cores: 8).disk.total
        #expect(isClose(total?.0, 3e6) && isClose(total?.1, 1e6))
    }
}
