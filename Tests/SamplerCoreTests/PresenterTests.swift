import StormglassModel
import Testing
@testable import SamplerCore

@Suite struct PresenterTests {
    private let curl = Group(id: "tool:curl", kind: .tool(name: "curl"), host: nil)
    private let vpn = Group(id: "tool:openvpn", kind: .tool(name: "openvpn"), host: nil)

    private func load(_ shares: [Group: Double], total: Double, tunnelled: Double = 0) -> Load {
        Load(total: (total, 0), shares: shares.mapValues { .init(value: $0, count: 1) }, tunnelled: tunnelled, tunnels: [vpn])
    }

    @Test func finishedProcessLeavesTheTotalAtOnce() {
        let p = Presenter()
        p.update(.network, with: load([curl: 30e6, vpn: 1e6], total: 31e6, tunnelled: 1), confidence: .settled, average: false, alive: [curl, vpn])
        #expect(p.snapshot[.network].top.first?.name == "curl" && p.snapshot[.network].viaVPN && p.snapshot[.network].flow == .down)
        p.update(.network, with: load([vpn: 1e6], total: 1e6), confidence: .settled, average: true, alive: [vpn])
        #expect(abs(p.snapshot[.network].total! - 1e6) < 1)
        #expect(p.snapshot[.network].top.map(\.name) == ["openvpn"])
        #expect(!p.snapshot[.network].viaVPN)
    }

    @Test func loadWithoutANameStaysWhenTheOnlyNamedProcessQuits() {
        let p = Presenter()
        p.update(.network, with: load([curl: 65e6], total: 100e6), confidence: .settled, average: false, alive: [curl])
        p.update(.network, with: load([:], total: 35e6), confidence: .settled, average: true, alive: [])
        #expect(abs(p.snapshot[.network].total! - 35e6) < 1)
    }

    @Test func directionIsShownOnlyIfNearlyAllGoesThatWay() {
        let p = Presenter()
        func flow(_ read: Double, _ written: Double) -> Flow? {
            p.update(.disk, with: Load(total: (read, written)), confidence: .settled, average: false, alive: [])
            return p.snapshot[.disk].flow
        }
        #expect(flow(95e6, 105e6) == nil && flow(0, 0) == nil)
        #expect(flow(15e6, 85e6) == nil)
        #expect(flow(5e6, 95e6) == .write)
        #expect(flow(15e6, 85e6) == .write)
        #expect(flow(30e6, 70e6) == nil)
        #expect(flow(100e6, 0) == .read)
    }

    @Test func missingSourceStaysUnmeasured() {
        let p = Presenter()
        p.update(.disk, with: Load(), confidence: .settled, average: false, alive: [])
        #expect(p.snapshot[.disk].total == nil && p.snapshot[.disk].confidence == .none)
        #expect(p.snapshot.readings.map(\.metric) == Metric.allCases)
    }

    @Test func cpuTotalIsNeverBelowItsBusiestProcess() {
        let p = Presenter()
        p.update(.cpu, with: Load(total: (0.05, 0), shares: [curl: .init(value: 1, count: 1)]), confidence: .provisional, average: false, alive: [curl], cores: 10)
        #expect(p.snapshot[.cpu].total == 0.1 && p.snapshot[.cpu].level == Scale.share(0.1))
    }

    @Test func powerBelongsMostlyToNobody() {
        let p = Presenter()
        p.update(.power, with: load([curl: 10], total: 28), confidence: .settled, average: false, alive: [curl])
        // The process quits: its watts go, the rest of the Mac keeps running.
        p.update(.power, with: load([:], total: 18), confidence: .settled, average: true, alive: [])
        #expect(p.snapshot[.power].total == 18 && p.snapshot[.power].top.isEmpty)
        // The slower meter must not show less than one app alone draws.
        p.update(.power, with: load([curl: 60], total: 18), confidence: .settled, average: false, alive: [curl])
        #expect(p.snapshot[.power].total == 60)
    }

    @Test func tinyLoadsAreNotNamed() {
        let p = Presenter()
        p.update(.cpu, with: Load(total: (0.01, 0), shares: [curl: .init(value: 0.001, count: 1)]), confidence: .settled, average: false, alive: [curl], cores: 10)
        #expect(p.snapshot[.cpu].top.isEmpty)
    }
}
