import CoreFoundation
import Testing
@testable import SamplerCore

private func tool(_ name: String, host: String? = nil) -> Group { Group(id: "tool:" + name, kind: .tool(name: name), host: host) }
private func app(_ name: String) -> Group { Group(id: "app:" + name, kind: .app(bundle: "/Applications/\(name).app"), host: nil) }

@Suite struct AttributionTests {
    @Test func sameNamedProcessesAreSummedAndCounted() {
        let swift = tool("swift-frontend"), idle = tool("zsh")
        let shares = Attribution.shares([.init(value: 4.1, members: [
            .init(group: swift, value: 1), .init(group: swift, value: 3), .init(group: swift, value: 0), .init(group: idle, value: 0),
        ])])
        #expect(shares == [swift: .init(value: 4, count: 2)])
    }

    @Test func groupsAreSummedAcrossCoalitions() {
        let worker = tool("mdworker_shared")
        let shares = Attribution.shares([.init(value: 1, members: [.init(group: worker, value: nil)]),
                                         .init(value: 0.5, members: [.init(group: worker, value: nil)])])
        #expect(shares == [worker: .init(value: 1.5, count: 2)])
    }

    @Test func rootDaemonIsChargedThroughItsCoalition() {
        let server = tool("WindowServer")
        #expect(Attribution.shares([.init(value: 0.4, members: [.init(group: server, value: nil)])]) == [server: .init(value: 0.4, count: 1)])
    }

    @Test func rootChildInTerminalIsFoundBehindLoginAndSudo() {
        let terminal = app("Terminal"), dd = tool("dd"), login = tool("login"), sudo = tool("sudo")
        let members: [Attribution.Member] = [.init(group: terminal, value: 0.1), .init(group: login, value: nil),
                                             .init(group: sudo, value: nil), .init(group: dd, value: nil)]
        let shares = Attribution.shares([.init(value: 1, members: members, app: terminal)])
        #expect(abs(shares[dd]!.value - 0.9) < 1e-9)
        #expect(shares[login] == nil && shares[sudo] == nil)
    }

    @Test func exitedChildrenAreChargedToTheApp() {
        let terminal = app("Terminal"), top = tool("top")
        let shares = Attribution.shares([.init(value: 2, members: [.init(group: terminal, value: 0.5), .init(group: top, value: nil)],
                                               app: terminal, hadExits: true)])
        #expect(shares == [terminal: .init(value: 2, count: 1)])
    }

    @Test func withoutAnAppTheFirstProcessIsChargedInAnyOrder() {
        let bash = tool("bash"), make = tool("make"), sleep = tool("sleep")
        let members: [Attribution.Member] = [.init(group: sleep, value: 0, start: 30), .init(group: make, value: 0, start: 20),
                                             .init(group: bash, value: 0, start: 10)]
        for order in [members, members.reversed(), [members[1], members[2], members[0]]] {
            #expect(Attribution.shares([.init(value: 4, members: order, hadExits: true)]) == [bash: .init(value: 4, count: 0)])
        }
    }

    @Test func networkDriveIsTunnelledOnlyAsFarAsTheInterfacesSaySo() {
        // The VPN carries 1, the drive reads 100.
        let flows: [Attribution.Flow] = [.init(rate: 1, tunnelled: 0, isTunnel: true), .init(rate: 100, tunnelled: 0, isTunnel: false)]
        #expect(Attribution.tunnelledPart(of: 1, in: flows, total: 101) == 0)
        // Behind the VPN the drive adds nothing to what the VPN carries.
        let behind: [Attribution.Flow] = [.init(rate: 105, tunnelled: 0, isTunnel: true), .init(rate: 100, tunnelled: 0, isTunnel: false),
                                          .init(rate: 7, tunnelled: 0, isTunnel: false)]
        #expect(Attribution.tunnelledPart(of: 1, in: behind, total: 112) == 100)
    }

    @Test func smallCoalitionRestIsNoise() {
        let a = app("A")
        #expect(Attribution.shares([.init(value: 1.05, members: [.init(group: a, value: 1)], app: a)])[a]!.value == 1)
    }

    @Test func coalitionBelowItsMembersIsIgnored() {
        let a = app("A")
        #expect(Attribution.shares([.init(value: 0.2, members: [.init(group: a, value: 1)], app: a)])[a]!.value == 1)
    }

    @Test func systemRowNeedsASubstantialRest() {
        #expect(Attribution.residual(total: 10, charged: 2, floor: 1, share: 0.3) == 8)
        #expect(Attribution.residual(total: 10, charged: 8, floor: 1, share: 0.3) == nil)
        #expect(Attribution.residual(total: 0.5, charged: 0, floor: 1, share: 0.3) == nil)
        #expect(Attribution.residual(total: 1, charged: 5, floor: 0, share: 0) == nil)
    }

    @Test func tunnelIsLookedPast() {
        let r = Attribution.lookPastTunnels([.init(rate: 10.8, tunnelled: 0, isTunnel: true), .init(rate: 10, tunnelled: 10, isTunnel: false)])
        #expect(r.rates == [0, 10])
        #expect(r.tunnelled == 1)
    }

    @Test func tunnelKeepsUnexplainedTraffic() {
        let r = Attribution.lookPastTunnels([.init(rate: 100, tunnelled: 0, isTunnel: true), .init(rate: 10, tunnelled: 10, isTunnel: false),
                                             .init(rate: 90, tunnelled: 0, isTunnel: false)])
        #expect(abs(r.rates[0] - 88.5) < 1e-9)
        #expect(r.tunnelled == 0.1)
    }

    @Test func tunnelAloneAndDirectTrafficStayAsTheyAre() {
        #expect(Attribution.lookPastTunnels([.init(rate: 5, tunnelled: 0, isTunnel: true)]).rates == [5])
        let direct = Attribution.lookPastTunnels([.init(rate: 5, tunnelled: 0, isTunnel: false)])
        #expect(direct.rates == [5] && direct.tunnelled == 0)
        #expect(Attribution.lookPastTunnels([]).rates.isEmpty)
    }

    @Test func implausibleCoalitionCountersAreRejected() {
        #expect(Attribution.plausible(coalitionSum: 5, readableSum: 3, ceiling: 18))
        #expect(!Attribution.plausible(coalitionSum: 1, readableSum: 3, ceiling: 18))
        #expect(!Attribution.plausible(coalitionSum: 1e12, readableSum: 3, ceiling: 18))
        #expect(!Attribution.plausible(coalitionSum: .nan, readableSum: 3, ceiling: 18))
    }
}
