import Testing
@testable import SamplerCore

struct ExplanationTests {
    private func tool(_ name: String, service: String? = nil) -> Group {
        Group(id: "tool:" + name, kind: .tool(name: name), host: nil, service: service)
    }

    @Test func kernelIsNotMistakenForLaunchd() {
        let launchd = tool("launchd", service: "launchd"), kernel = tool("kernel_task", service: "kernel_task")
        let shares = Attribution.shares([.init(value: 0.7, members: [.init(group: launchd), .init(group: kernel)])])
        #expect(shares[kernel]?.value == 0.7)
        #expect(shares[launchd] == nil)
    }

    @Test func onlyFilesOfMacOSAreExplained() {
        #expect(Naming.identify(path: "/usr/libexec/lsd", command: "", leader: nil).service == "lsd")
        #expect(Naming.identify(path: "/usr/local/bin/lsd", command: "", leader: nil).service == nil)
        #expect(Naming.identify(path: "/Users/x/WindowServer", command: "", leader: nil).service == nil)
        #expect(Naming.identify(path: "", command: "kernel_task", leader: nil).service == nil)
        #expect(Naming.kernel.service == "kernel_task")
        #expect(!Naming.isApple("/System/Volumes/Data/Users/x/lsd"))
        #expect(Naming.isApple("/System/Volumes/Preboot/Cryptexes/App/usr/libexec/x"))
        #expect(Naming.identify(path: "", command: "WindowServer", leader: nil).service == nil)
    }

    @Test func namesakesInOneAppStayApart() {
        let terminal = "/System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal"
        let apple = Naming.identify(path: "/usr/bin/curl", command: "", leader: terminal)
        let other = Naming.identify(path: "/opt/homebrew/bin/curl", command: "", leader: terminal)
        #expect(apple.id != other.id && other.service == nil)
    }

    @Test func manualPagesInBothDialects() {
        #expect(Explanation.summary(ofManPage: ".Sh NAME\n.Nm trustd\n.Nd Daemon that performs trust evaluations.\n", name: "trustd")
            == "Daemon that performs trust evaluations")
        #expect(Explanation.summary(ofManPage: ".SH NAME\ncurl \\- transfer a URL\n.SH SYNOPSIS\n", name: "curl") == "Transfer a URL")
        #expect(Explanation.summary(ofManPage: ".Nd lsd\n", name: "lsd") == nil)
        #expect(Explanation.summary(ofManPage: ".SH NAME\nx \\- \\fBbold\\fR\n", name: "x") == nil)
        #expect(Explanation.summary(ofManPage: "", name: "x") == nil)
    }

    @Test func windowServerSuspectMustStandOut() {
        let ws = tool("WindowServer", service: "WindowServer"), a = tool("a"), b = tool("b")
        #expect(Presenter.suspect([ws: 0.3, a: 0.1, b: 0.02], current: nil) == a)
        #expect(Presenter.suspect([ws: 0.3, a: 0.1, b: 0.09], current: nil) == nil)
        #expect(Presenter.suspect([ws: 0.3, a: 0.1, b: 0.09], current: b) == b)
        #expect(Presenter.suspect([ws: 0.3, a: 0.01], current: nil) == nil)
    }

    @Test func explanationsByNameAndFamily() {
        #expect(Explanation.of(tool("lsd", service: "lsd")).title == "App registry")
        #expect(Explanation.of(tool("lsd")) == Explanation())
        #expect(Explanation.of(tool("x", service: "XProtectRemediatorSomethingNew")).title == "Malware scan")
    }

    @Test func tableFitsThePanel() {
        for (key, entry) in SystemServices.table {
            #expect(!entry.title.isEmpty && entry.title.count <= 22, "\(key)")
            #expect(!entry.purpose.isEmpty && entry.purpose.count <= 60, "\(key)")
            #expect((entry.trigger ?? "").count <= 70, "\(key)")
        }
    }
}
