import CSampler
import Foundation
import StormglassModel
import Testing
@testable import SamplerCore

@Suite struct ScaleTests {
    @Test func logScaleIsClampedAndMonotonic() {
        #expect(Scale.disk(0) == 0 && Scale.disk(1e12) == 1 && Scale.network(-1) == 0)
        let levels = [2e5, 1e6, 1e7, 1e8, 1e9].map(Scale.disk)
        #expect(levels == levels.sorted() && Set(levels).count == levels.count)
        #expect((0.4...0.6).contains(Scale.network(1e6)))
        // One busy core of twelve must stand out from an idle Mac on a meter of eight segments.
        #expect(Scale.share(0) == 0 && Scale.share(1) == 1 && Scale.share(2) == 1 && Scale.share(.nan) == 0)
        #expect((Scale.share(1.0 / 12) * 8).rounded() >= 2 && (Scale.share(0.03) * 8).rounded() == 1)
    }

    @Test func memoryFollowsPressureNotUse() {
        // Nearly full but relaxed stays below the warning zone.
        #expect(Scale.memory(freePercent: 5, pressure: 1, usedShare: 0.95) == 0.60)
        #expect(Scale.memory(freePercent: 60, pressure: 2, usedShare: 0.4) > 0.60)
        #expect(Scale.memory(freePercent: 60, pressure: 4, usedShare: 0.4) > Scale.memory(freePercent: 0, pressure: 2, usedShare: 1))
        #expect(Scale.memory(freePercent: -1, pressure: 0, usedShare: 0.4) == 0.75 * 0.4)
    }
}

@Suite struct SmoothingTests {
    @Test func averageApproachesAndFades() {
        var s = Smoother<String>()
        s.reset(to: ["a": 4])
        s.add(["a": 8, "b": 2], alive: { _ in true }, floor: 0.1)
        #expect(s.values == ["a": 6, "b": 1])
        s.add([:], alive: { $0 == "a" }, floor: 0.1)
        #expect(s.values == ["a": 3])
        for _ in 0..<10 { s.add([:], alive: { _ in true }, floor: 0.1) }
        #expect(s.values.isEmpty)
    }

    private func settle(_ l: inout Leader<String>, _ v: KeyValuePairs<String, Double>, dead: Set<String> = []) -> String? {
        l.settle(v.map { ($0.key, $0.value) }, alive: { !dead.contains($0) }).first?.key
    }

    @Test func leaderNeedsTwoClearDefeats() {
        var l = Leader<String>()
        #expect(settle(&l, ["a": 10, "b": 9]) == "a")
        #expect(settle(&l, ["b": 11, "a": 10]) == "a")
        #expect(settle(&l, ["b": 12, "a": 10]) == "a")
        #expect(settle(&l, ["b": 11, "a": 10]) == "a")
        #expect(settle(&l, ["b": 12, "a": 10]) == "a")
        #expect(settle(&l, ["b": 12, "a": 10]) == "b")
    }

    @Test func leaderFallsAtOnceWhenDeadGoneOrDwarfed() {
        var l = Leader<String>()
        _ = settle(&l, ["a": 10])
        #expect(settle(&l, ["b": 11, "a": 10], dead: ["a"]) == "b")
        #expect(settle(&l, ["c": 30, "b": 10]) == "c")
        #expect(settle(&l, ["d": 1]) == "d")
        #expect(settle(&l, [:]) == nil)
        #expect(l.current == nil)
    }

    @Test func leaderKeepsTheOthersInOrder() {
        var l = Leader<String>()
        _ = settle(&l, ["a": 10])
        let r = l.settle([("b", 11), ("c", 10.5), ("a", 10)], alive: { _ in true })
        #expect(r.map(\.key) == ["a", "b", "c"])
    }
}

@Suite struct DifferenceTests {
    private func process(_ pid: Int32, start: UInt64, cpu: UInt64, readable: Bool = true) -> ls_proc {
        ls_proc(pid: pid, readable: readable, coalition: 1, start: start, image: 0, cpu: cpu, footprint: 0, diskRead: 0, diskWritten: 0, energy: 0)
    }

    @Test func reusedPidStartsFromZero() {
        var earlier = Raw()
        earlier.ticks = 100
        earlier.processes.value = [7: process(7, start: 10, cpu: 5_000)]
        #expect(Difference.baseline(for: process(7, start: 10, cpu: 6_000), in: earlier)?.cpu == 5_000)
        #expect(Difference.baseline(for: process(7, start: 150, cpu: 30), in: earlier)?.cpu == 0)
        #expect(Difference.baseline(for: process(8, start: 150, cpu: 30), in: earlier)?.cpu == 0)
        // Older than the baseline but not in it: its counters are history.
        #expect(Difference.baseline(for: process(9, start: 50, cpu: 30), in: earlier) == nil)
        #expect(Difference.baseline(for: process(7, start: 10, cpu: 0, readable: false), in: earlier) == nil)
    }

    @Test func interfaceCountersWrapAt32Bits() {
        #expect(Difference.wrapped(10, 30) == 20)
        #expect(Difference.wrapped(4_294_967_290, 4) == 10)
        #expect(Difference.wrapped(9_000_000_000, 4) == 0)
        #expect(Difference.wrapped(1000, 4) == 0)
    }

    @Test func backwardsCountersGiveNoRate() {
        #expect(Difference.rate(5, 4, 1) == nil)
        #expect(Difference.rate(4, 5, 0) == nil)
        #expect(Difference.rate(4, 8, 2) == 2)
    }
}

@Suite struct ParseTests {
    @Test func ps() {
        let r = Parse.ps("    1   3:23.50  12345\n  400 1-02:03:04.50 8\nbad line\n  9 x 7\n")
        #expect(r.count == 2)
        #expect(r[1]?.cpu == 203_500_000_000 && r[1]?.memory == 12345 * 1024)
        #expect(r[400]?.cpu == 93_784_500_000_000)
    }

    @Test func nettop() {
        let r = Parse.nettop(",bytes_in,bytes_out,\nkernel_task.0,109,51,\nGoogle Chrome H.42,5,6,\na,b.c.7,1,2,\nbroken\n")
        #expect(r == [0: NetCount(received: 109, sent: 51), 42: NetCount(received: 5, sent: 6), 7: NetCount(received: 1, sent: 2)])
    }

    @Test func virtualMachineNetworksStayInside() {
        for name in ["lo0", "vmnet8", "vmenet0", "bridge100", "bridge101"] { #expect(NetSource.isInternal(interface: name)) }
        for name in ["en0", "bridge0", "bridge", "utun3", "awdl0"] { #expect(!NetSource.isInternal(interface: name)) }
    }

    @Test func loopbackAddresses() {
        func v4(_ ip: [UInt8]) -> Data { Data([16, 2, 0, 80] + ip + [UInt8](repeating: 0, count: 8)) }
        func v6(_ ip: [UInt8]) -> Data { Data([28, 30, 0, 80, 0, 0, 0, 0] + ip + [0, 0, 0, 0]) }
        let zero = [UInt8](repeating: 0, count: 10)
        #expect(NetSource.isLoopback(v4([127, 0, 0, 1])))
        #expect(!NetSource.isLoopback(v4([10, 0, 0, 1])))
        #expect(NetSource.isLoopback(v6(zero + [0, 0, 0, 0, 0, 1])))
        #expect(NetSource.isLoopback(v6(zero + [0xff, 0xff, 127, 0, 0, 1])))
        #expect(!NetSource.isLoopback(v6(zero + [0xff, 0xff, 10, 0, 0, 1])))
        #expect(!NetSource.isLoopback(v6([UInt8](repeating: 0, count: 16))))
        #expect(!NetSource.isLoopback(Data()) && !NetSource.isLoopback(Data([28, 30, 0, 0])))
    }
}
