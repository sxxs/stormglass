import CSampler
import Foundation

/// What the user would call one thing: an app with its helpers, or a command line tool or daemon.
/// Interned by Catalog, so identity comparison is enough.
final class Group: Hashable {
    enum Kind: Equatable {
        case app(bundle: String)
        case tool(name: String)
        /// Load the kernel counted but nobody could be charged for.
        case system
        /// Traffic of the kernel itself while network volumes are mounted.
        case networkDrive
    }
    let id: String
    let kind: Kind
    /// Bundle of the app it was started from, if that is a different one.
    let host: String?
    /// Executable name, only if the file belongs to macOS. A stranger that calls itself "lsd" gets no explanation.
    let service: String?

    init(id: String, kind: Kind, host: String?, service: String? = nil) {
        self.id = id; self.kind = kind; self.host = host; self.service = service
    }
    var isKernel: Bool { service == "kernel_task" }
    static func == (a: Group, b: Group) -> Bool { a === b }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Pure rules that turn executable paths into groups.
enum Naming {
    struct Identity: Equatable {
        var id: String
        var kind: Group.Kind
        var host: String?
        var service: String?
    }

    /// The part of the system volume that only Apple can write to.
    static func isApple(_ path: String) -> Bool {
        // Writable volumes are mounted here too. Of these only the cryptexes, home of Safari, are sealed.
        if path.hasPrefix("/System/Volumes/"), !path.hasPrefix("/System/Volumes/Preboot/Cryptexes/") { return false }
        return ["/System/", "/usr/libexec/", "/usr/sbin/", "/usr/bin/", "/sbin/", "/bin/", "/Library/Apple/"].contains(where: path.hasPrefix)
    }

    static func service(path: String) -> String? {
        isApple(path) ? (path as NSString).lastPathComponent : nil
    }

    /// Background apps of macOS, but not those the user knows from the Applications folder.
    static func service(bundle: String) -> String? {
        guard bundle.hasPrefix("/System/Library/") else { return nil }
        return ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    /// The outermost .app a path lies in: Chrome's helper apps belong to Chrome.
    static func outerApp(_ path: String) -> String? {
        guard let r = path.range(of: ".app/") else { return nil }
        return String(path[..<path.index(before: r.upperBound)])
    }

    /// XPC services and extensions work for the app that is responsible for them.
    static func isHelper(_ path: String) -> Bool {
        path.contains(".xpc/Contents/") || path.contains(".appex/Contents/")
    }

    /// Known by its pid. Any other process may call itself kernel_task, and has no path once its file is deleted.
    static let kernel = Identity(id: "kernel", kind: .tool(name: "kernel_task"), service: "kernel_task")

    /// path and command describe the process, leader the executable that macOS holds responsible.
    static func identify(path: String, command: String, leader: String?) -> Identity {
        let leaderApp = leader.flatMap(outerApp)
        if let leaderApp, isHelper(path), outerApp(path) == nil {
            return Identity(id: "app:" + leaderApp, kind: .app(bundle: leaderApp), service: service(bundle: leaderApp))
        }
        // Compilers inside Xcode.app are tools in their own right, wherever they were started.
        if let app = outerApp(path), !path.hasPrefix(app + "/Contents/Developer/") {
            if leaderApp == nil || leaderApp == app {
                return Identity(id: "app:" + app, kind: .app(bundle: app), service: service(bundle: app))
            }
            return Identity(id: "app:\(app)@\(leaderApp!)", kind: .app(bundle: app), host: leaderApp, service: service(bundle: app))
        }
        let name = toolName(path: path, command: command)
        let service = service(path: path)
        if let leaderApp {
            // Apple's tool and a namesake from elsewhere stay apart, as only one of them may be explained.
            let id = "tool:\(name)@\(leaderApp)" + (service == nil ? "" : "#macOS")
            return Identity(id: id, kind: .tool(name: name), host: leaderApp, service: service)
        }
        // Same path, not same launchd job: every mdworker_shared is a job of its own.
        return Identity(id: "tool:" + (path.isEmpty ? name : path), kind: .tool(name: name), service: service)
    }

    /// The executable that stands for a coalition. paths: who is responsible for each member, in the order of the pids.
    /// The majority decides, as Terminal's coalition may also hold a helper of Chrome.
    static func leader(_ paths: [String]) -> String? {
        var votes: [String: Int] = [:]
        for app in paths.compactMap(outerApp) { votes[app, default: 0] += 1 }
        let most = votes.values.max()
        return paths.first { path in outerApp(path).map { votes[$0] == most } ?? false }
            // A helper that outlived or preceded its app must not name the coalition.
            ?? paths.first { !$0.isEmpty && !isHelper($0) }
    }

    static func toolName(path: String, command: String) -> String {
        var parts = path.split(separator: "/").map(String.init)
        guard var name = parts.popLast() else { return command.isEmpty ? "Unknown" : command }
        // Some tools install their binary as ".../name/versions/1.2.3" behind a symlink.
        if isVersion(name) {
            if !command.isEmpty, !isVersion(command) { return command }
            let generic: Set = ["versions", "Versions", "bin", "current", "Current"]
            name = parts.last { !isVersion($0) && !generic.contains($0) } ?? name
        }
        if name == "com.apple.Virtualization.VirtualMachine" { return "Virtual Machine" }
        let domains = ["com.", "org.", "net.", "io.", "de."]
        if domains.contains(where: name.hasPrefix), let last = name.split(separator: ".").last,
           name.split(separator: ".").count > 2 { return String(last) }
        return name
    }

    static func isVersion(_ s: String) -> Bool {
        guard let first = s.drop(while: { $0 == "v" }).first, first.isNumber else { return false }
        return s.contains(".") && s.allSatisfy { $0.isNumber || $0 == "." || $0 == "v" || $0 == "-" || $0 == "_" }
    }

    /// Shells and privilege wrappers owned by root that merely wait for their child.
    static func isWrapper(_ group: Group) -> Bool {
        if case .tool(let name) = group.kind { return ["login", "sudo", "su", "doas"].contains(name) }
        return false
    }
}

/// Remembers who a pid is, so that names cost something only once per process.
final class Catalog {
    private struct Key: Hashable {
        var pid: Int32, start: UInt64, image: UInt64, coalition: UInt64
        init(_ p: ls_proc) { pid = p.pid; start = p.start; image = p.image; coalition = p.coalition }
    }
    private struct Entry { var group: Group; var path: String; var seen: Int }

    let system = Group(id: "system", kind: .system, host: nil)
    let networkDrive = Group(id: "networkDrive", kind: .networkDrive, host: nil)
    private var groups: [String: Group] = [:]
    private var entries: [Key: Entry] = [:]
    private var leaders: [UInt64: String] = [:]
    private var tunnels: [String: Bool] = [:]
    private var round = 0
    private let buffer = UnsafeMutablePointer<CChar>.allocate(capacity: 4096)
    deinit { buffer.deallocate() }

    /// Decides who stands for each new coalition before any of its members is named.
    func beginRound(_ processes: some Sequence<ls_proc>) {
        round += 1
        var members: [UInt64: [Int32]] = [:]
        // 0 means unknown, not a coalition that all of them share.
        for p in processes where p.coalition != 0 && leaders[p.coalition] == nil { members[p.coalition, default: []].append(p.pid) }
        for (id, pids) in members { leaders[id] = Naming.leader(pids.sorted().map(responsiblePath)) }
    }

    /// Forgets exited processes.
    func endRound() { entries = entries.filter { $0.value.seen == round } }

    func path(_ pid: Int32) -> String { ls_path(pid, buffer, 4096) ? String(cString: buffer) : "" }
    private func command(_ pid: Int32) -> String { ls_command(pid, buffer, 4096) ? String(cString: buffer) : "" }

    /// The executable that macOS holds responsible for a process, possibly its own.
    private func responsiblePath(_ pid: Int32) -> String {
        let responsible = ls_responsible_pid(pid)
        return path(responsible > 0 ? responsible : pid)
    }

    func group(of p: ls_proc) -> Group {
        if p.pid == 0 { return intern(Naming.kernel) }
        let key = Key(p)
        if let known = entries[key], known.seen == round || !hasNewProgram(p, known) {
            entries[key]!.seen = round
            return known.group
        }
        let path = path(p.pid)
        let leader = leaders[p.coalition] ?? responsiblePath(p.pid)
        // The command is needed only where the path does not give a usable name.
        let needsCommand = path.isEmpty || Naming.isVersion((path as NSString).lastPathComponent)
        let identity = Naming.identify(path: path, command: needsCommand ? command(p.pid) : "", leader: leader)
        let group = intern(identity)
        entries[key] = Entry(group: group, path: path, seen: round)
        return group
    }

    /// The key of another user's process holds no image, so there an exec shows only in the path. Gone means exited.
    private func hasNewProgram(_ p: ls_proc, _ known: Entry) -> Bool {
        guard p.start == 0 else { return false }
        let now = path(p.pid)
        return !now.isEmpty && now != known.path
    }

    private func intern(_ i: Naming.Identity) -> Group {
        if let g = groups[i.id] { return g }
        let g = Group(id: i.id, kind: i.kind, host: i.host, service: i.service)
        groups[i.id] = g
        return g
    }

    /// The app that owns a coalition, if it is an app.
    func appGroup(ofCoalition id: UInt64) -> Group? {
        guard let app = leaders[id].flatMap(Naming.outerApp) else { return nil }
        return intern(Naming.Identity(id: "app:" + app, kind: .app(bundle: app), service: Naming.service(bundle: app)))
    }

    /// True for the process that carries other processes' traffic through a VPN.
    func isTunnel(_ p: ls_proc) -> Bool {
        let path = entries[Key(p)]?.path ?? path(p.pid)
        if let known = tunnels[path] { return known }
        let result = TunnelRule.isTunnel(path: path)
        tunnels[path] = result
        return result
    }
}

enum TunnelRule {
    private static let daemons: Set = ["wireguard-go", "openvpn", "openvpn3", "tailscaled", "openconnect", "vpnagentd",
                                       "nebula", "zerotier-one", "racoon"]

    static func isTunnel(path: String) -> Bool {
        if daemons.contains((path as NSString).lastPathComponent) { return true }
        for suffix in [".appex/", ".systemextension/"] {
            guard let r = path.range(of: suffix, options: .backwards) else { continue }
            let plist = path[..<r.upperBound] + "Contents/Info.plist"
            guard let info = readPlist(String(plist)) else { continue }
            return isTunnel(info: info)
        }
        return false
    }

    /// The bundle may be anybody's, so its plist could be a pipe that blocks us or a file of any size.
    static func readPlist(_ path: String) -> NSDictionary? {
        let fd = open(path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size < 1 << 20,
              let data = try? file.read(upToCount: 1 << 20) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? NSDictionary
    }

    static func isTunnel(info: NSDictionary) -> Bool {
        let point = "com.apple.networkextension.packet-tunnel"
        if let e = info["NSExtension"] as? NSDictionary, e["NSExtensionPointIdentifier"] as? String == point { return true }
        let providers = (info["NetworkExtension"] as? NSDictionary)?["NEProviderClasses"] as? NSDictionary
        return providers?[point] != nil
    }
}

/// Localised app names as Finder shows them. Shared by all sessions; an installed app keeps its name.
enum DisplayName {
    private static let cache = Locked<[String: String]>([:])

    static func app(_ bundle: String) -> String {
        if let known = cache.withLock({ $0[bundle] }) { return known }
        var name = FileManager.default.displayName(atPath: bundle)
        if name.hasSuffix(".app") { name.removeLast(4) }
        cache.withLock { $0[bundle] = name }
        return name
    }

    /// File names may hold line breaks, terminal commands or marks that reverse the text after them.
    static func clean(_ s: String) -> String {
        func isUnsafe(_ u: Unicode.Scalar) -> Bool {
            switch u.value {
            case 0x202A...0x202E, 0x2066...0x2069, 0x200E, 0x200F, 0x061C, 0x2028, 0x2029: true
            default: u.properties.generalCategory == .control
            }
        }
        guard s.unicodeScalars.contains(where: isUnsafe) else { return s }
        return String(String.UnicodeScalarView(s.unicodeScalars.map { isUnsafe($0) ? "\u{FFFD}" : $0 }))
    }

    static func of(_ group: Group) -> (name: String, host: String?) {
        let host = group.host.map { clean(app($0)) }
        switch group.kind {
        case .app(let bundle): return (clean(app(bundle)), host)
        case .tool(let name): return (clean(name), host)
        case .system: return ("System", nil)
        case .networkDrive: return ("Network drive", nil)
        }
    }
}
