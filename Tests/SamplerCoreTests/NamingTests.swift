import CSampler
import Foundation
import Testing
@testable import SamplerCore

@Suite struct NamingTests {
    private let terminal = "/System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal"

    @Test func helperAppsBelongToTheOutermostApp() {
        let helper = "/Applications/Chrome.app/Contents/Frameworks/F.framework/Helpers/Chrome Helper.app/Contents/MacOS/Chrome Helper"
        let main = "/Applications/Chrome.app/Contents/MacOS/Chrome"
        #expect(Naming.identify(path: helper, command: "", leader: main).id == Naming.identify(path: main, command: "", leader: main).id)
        #expect(Naming.identify(path: helper, command: "", leader: main).host == nil)
    }

    @Test func systemXPCServiceBelongsToTheResponsibleApp() {
        let web = "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent"
        #expect(Naming.identify(path: web, command: "", leader: "/Applications/Safari.app/Contents/MacOS/Safari").kind == .app(bundle: "/Applications/Safari.app"))
        #expect(Naming.identify(path: web, command: "", leader: web).kind == .tool(name: "WebContent"))
    }

    @Test func toolKeepsItsNameAndHost() {
        let i = Naming.identify(path: "/opt/homebrew/bin/ffmpeg", command: "", leader: terminal)
        #expect(i.kind == .tool(name: "ffmpeg"))
        #expect(i.host == "/System/Applications/Utilities/Terminal.app")
    }

    @Test func compilerInsideXcodeIsATool() {
        let path = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-frontend"
        #expect(Naming.identify(path: path, command: "", leader: terminal).kind == .tool(name: "swift-frontend"))
        let xcode = Naming.identify(path: path, command: "", leader: "/Applications/Xcode.app/Contents/MacOS/Xcode")
        #expect(xcode.kind == .tool(name: "swift-frontend") && xcode.host == "/Applications/Xcode.app")
    }

    @Test func appStartedFromAnotherAppHasAHost() {
        let i = Naming.identify(path: "/Applications/Foo.app/Contents/MacOS/Foo", command: "", leader: terminal)
        #expect(i.kind == .app(bundle: "/Applications/Foo.app") && i.host != nil)
    }

    @Test func theMajorityNamesACoalition() {
        let chrome = "/Applications/Chrome.app/Contents/MacOS/Chrome", helper = "/S/WebKit.framework/XPCServices/W.xpc/Contents/MacOS/W"
        #expect(Naming.leader([chrome, terminal, "/bin/zsh", terminal]) == terminal)
        #expect(Naming.leader([terminal, chrome]) == terminal)
        #expect(Naming.leader(["", helper, "/bin/zsh"]) == "/bin/zsh")
        #expect(Naming.leader(["", helper]) == nil)
    }

    @Test func unknownCoalitionsAreNotOneCoalition() {
        let catalog = Catalog()
        let me = ls_proc(pid: getpid(), readable: true, coalition: 0, start: 1, image: 1, cpu: 0, footprint: 0, diskRead: 0, diskWritten: 0, energy: 0)
        catalog.beginRound([me])
        _ = catalog.group(of: me)
        #expect(catalog.appGroup(ofCoalition: 0) == nil)
    }

    @Test func daemonsAreGroupedByPath() {
        let a = Naming.identify(path: "/usr/libexec/mdworker_shared", command: "", leader: "/usr/libexec/mdworker_shared")
        #expect(a == Naming.identify(path: "/usr/libexec/mdworker_shared", command: "", leader: nil))
        #expect(a.host == nil)
    }

    @Test(arguments: [
        ("/Users/x/.local/share/claude/versions/2.1.3", "claude", "claude"),
        ("/Users/x/.local/share/claude/versions/2.1.3", "2.1.3", "claude"),
        ("/opt/node/v22.1.0/bin/node", "", "node"),
        ("/usr/bin/python3.12", "", "python3.12"),
        ("/S/com.apple.Virtualization.VirtualMachine", "", "Virtual Machine"),
        ("/S/com.apple.dock.extra", "", "extra"),
        ("", "kernel_task", "kernel_task"),
        ("", "", "Unknown"),
    ]) func toolNames(path: String, command: String, expected: String) {
        #expect(Naming.toolName(path: path, command: command) == expected)
    }

    @Test func hostileNamesAndFilesAreHarmless() throws {
        #expect(DisplayName.clean("a\u{1B}]0;x\u{07}b\n\u{202E}c") == "a\u{FFFD}]0;x\u{FFFD}b\u{FFFD}\u{FFFD}c")
        #expect(DisplayName.clean("Müller 👩‍💻") == "Müller 👩‍💻")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let pipe = dir.appendingPathComponent("pipe").path, good = dir.appendingPathComponent("good")
        #expect(mkfifo(pipe, 0o600) == 0)
        #expect(TunnelRule.readPlist(pipe) == nil)
        try PropertyListSerialization.data(fromPropertyList: ["a": 1], format: .xml, options: 0).write(to: good)
        #expect(TunnelRule.readPlist(good.path)?["a"] as? Int == 1)
    }

    @Test func packetTunnelIsRecognisedByItsPlist() {
        let point = "com.apple.networkextension.packet-tunnel"
        #expect(TunnelRule.isTunnel(info: ["NSExtension": ["NSExtensionPointIdentifier": point]]))
        #expect(TunnelRule.isTunnel(info: ["NetworkExtension": ["NEProviderClasses": [point: "X"]]]))
        #expect(!TunnelRule.isTunnel(info: ["NSExtension": ["NSExtensionPointIdentifier": "com.apple.widgetkit-extension"]]))
        #expect(TunnelRule.isTunnel(path: "/usr/local/bin/openvpn"))
        #expect(!TunnelRule.isTunnel(path: "/usr/bin/curl"))
    }
}
