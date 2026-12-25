import CoreFoundation
import Darwin
import Foundation

struct NetCount: Equatable {
    var received: UInt64 = 0
    var sent: UInt64 = 0
    /// Bytes of the two above that went through a utun interface. nil when the source cannot tell.
    var tunnelled: UInt64? = nil
}

/// Per-process traffic from the private NetworkStatistics framework, the one behind nettop.
/// The kernel tells us about sockets only while the manager exists; destroy() closes that channel.
/// Sockets of the kernel itself (SMB and NFS mounts) are withheld from callers without Apple's entitlement.
final class NetSource: @unchecked Sendable {
    private typealias Manager = UnsafeMutableRawPointer
    private typealias Source = UnsafeMutableRawPointer
    private typealias DictionaryBlock = @convention(block) (CFDictionary?) -> Void
    private typealias VoidBlock = @convention(block) () -> Void
    private typealias SourceBlock = @convention(block) (Source?, UnsafeMutableRawPointer?) -> Void

    private struct API: @unchecked Sendable {
        var create: @convention(c) (CFAllocator?, DispatchQueue, @escaping SourceBlock) -> Manager?
        var destroy: @convention(c) (Manager) -> Void
        var addTCP: @convention(c) (Manager) -> Void
        var addUDP: @convention(c) (Manager) -> Void
        var query: @convention(c) (Manager, @escaping VoidBlock) -> Void
        var describe: @convention(c) (Manager, @escaping VoidBlock) -> Void
        var onCounts: @convention(c) (Source, @escaping DictionaryBlock) -> Void
        var onDescription: @convention(c) (Source, @escaping DictionaryBlock) -> Void
        var pid, received, sent, remote: CFString
        // Optional refinements; attribution works without them.
        var effectivePid, interface, started: CFString?

        static let shared: API? = load()

        private static func load() -> API? {
            let path = "/System/Library/PrivateFrameworks/NetworkStatistics.framework/NetworkStatistics"
            guard let library = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return nil }
            func function<T>(_ name: String, as: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: T.self) } }
            func key(_ name: String) -> CFString? {
                guard let slot = dlsym(library, name),
                      let value = slot.load(as: UnsafeRawPointer?.self) else { return nil }
                let object = Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue()
                return CFGetTypeID(object) == CFStringGetTypeID() ? object : nil
            }
            guard let create = function("NStatManagerCreate", as: (@convention(c) (CFAllocator?, DispatchQueue, @escaping SourceBlock) -> Manager?).self),
                  let destroy = function("NStatManagerDestroy", as: (@convention(c) (Manager) -> Void).self),
                  let addTCP = function("NStatManagerAddAllTCP", as: (@convention(c) (Manager) -> Void).self),
                  let addUDP = function("NStatManagerAddAllUDP", as: (@convention(c) (Manager) -> Void).self),
                  let query = function("NStatManagerQueryAllSources", as: (@convention(c) (Manager, @escaping VoidBlock) -> Void).self),
                  let describe = function("NStatManagerQueryAllSourcesDescriptions", as: (@convention(c) (Manager, @escaping VoidBlock) -> Void).self),
                  let onCounts = function("NStatSourceSetCountsBlock", as: (@convention(c) (Source, @escaping DictionaryBlock) -> Void).self),
                  let onDescription = function("NStatSourceSetDescriptionBlock", as: (@convention(c) (Source, @escaping DictionaryBlock) -> Void).self),
                  let pid = key("kNStatSrcKeyPID"), let received = key("kNStatSrcKeyRxBytes"),
                  let sent = key("kNStatSrcKeyTxBytes"), let remote = key("kNStatSrcKeyRemote")
            else { return nil }
            return API(create: create, destroy: destroy, addTCP: addTCP, addUDP: addUDP, query: query, describe: describe,
                       onCounts: onCounts, onDescription: onDescription, pid: pid, received: received, sent: sent, remote: remote,
                       effectivePid: key("kNStatSrcKeyEPID"), interface: key("kNStatSrcKeyInterface"),
                       started: key("kNStatSrcKeyStartAbsoluteTime"))
        }
    }

    /// Sums per process. Closed sockets stay included, so short connections are not lost.
    private final class Ledger: @unchecked Sendable {
        struct State { var counts: [Int32: NetCount] = [:]; var heard = false; var undescribed = 0 }
        let state = Locked(State())
        let opened = mach_absolute_time()
    }

    /// One socket. Touched on the framework's queue only.
    private final class Socket {
        var pid: Int32 = -1
        var received: UInt64 = 0, sent: UInt64 = 0
        var waiting: CFDictionary?
        var hasBaseline = false, isInternal = false, isTunnel = false
        var interface: UInt64 = 0, started: UInt64 = 0
    }

    private let api: API
    private let queue = DispatchQueue(label: "stormglass.sampler.net", qos: .userInitiated)
    private let ledger = Ledger()
    private let manager: Locked<Manager?>

    init?() {
        guard let api = API.shared else { return nil }
        self.api = api
        let ledger = ledger
        let onSource: SourceBlock = { source, _ in
            guard let source else { return }
            let socket = Socket()
            ledger.state.withLock { $0.undescribed += 1 }
            api.onDescription(source) { info in if let info { Self.describe(socket, info, api: api, ledger: ledger) } }
            api.onCounts(source) { info in if let info { Self.count(socket, info, api: api, ledger: ledger) } }
        }
        guard let m = api.create(kCFAllocatorDefault, queue, onSource) else { return nil }
        manager = Locked(m)
        api.addTCP(m)
        api.addUDP(m)
        api.describe(m, { ledger.state.withLock { $0.heard = true } })
    }

    deinit { destroy() }

    /// Safe from any thread and more than once.
    func destroy() {
        // Under the lock, so that no query can reach a manager that is going away.
        manager.withLock { m in
            guard let live = m else { return }
            m = nil
            api.destroy(live)
            // Destroy only invalidates. Create returned an owned object, which would leak otherwise.
            Unmanaged<AnyObject>.fromOpaque(live).release()
        }
    }

    /// False until the first descriptions arrived; a future macOS may silently refuse them.
    var isHeard: Bool { ledger.state.withLock { $0.heard } }

    /// Asks for fresh counters and returns what is known after the answer or the timeout.
    func counts(timeout: TimeInterval) -> [Int32: NetCount] {
        let answered = DispatchSemaphore(value: 0)
        // The framework announces new sockets, but says whose they are only when asked.
        let hasStrangers = ledger.state.withLock { $0.undescribed > 0 }
        let asked = manager.withLock { m -> Bool in
            guard let m else { return false }
            if hasStrangers { api.describe(m, {}) }
            api.query(m, { answered.signal() })
            return true
        }
        if asked { _ = answered.wait(timeout: .now() + timeout) }
        return ledger.state.withLock { $0.counts }
    }

    private static func number(_ info: CFDictionary, _ key: CFString?) -> UInt64? {
        guard let key, let raw = CFDictionaryGetValue(info, Unmanaged.passUnretained(key).toOpaque()) else { return nil }
        let object = Unmanaged<CFTypeRef>.fromOpaque(raw).takeUnretainedValue()
        guard CFGetTypeID(object) == CFNumberGetTypeID() else { return nil }
        var v: Int64 = 0
        CFNumberGetValue((object as! CFNumber), .sInt64Type, &v)
        return v >= 0 ? UInt64(v) : nil
    }

    /// Who owns a socket and where it leads. Byte counts in here are often still zero, so they are ignored.
    private static func describe(_ s: Socket, _ info: CFDictionary, api: API, ledger: Ledger) {
        if let pid = number(info, api.pid) {
            // nsurlsessiond downloads on behalf of apps; the effective pid names the app.
            let effective = number(info, api.effectivePid) ?? 0
            if s.pid < 0 { ledger.state.withLock { $0.undescribed -= 1 } }
            s.pid = Int32(truncatingIfNeeded: effective > 0 ? effective : pid)
        }
        s.started = number(info, api.started) ?? s.started
        if let index = number(info, api.interface), index > 0, index != s.interface {
            s.interface = index
            var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            if if_indextoname(UInt32(truncatingIfNeeded: index), &name) != nil {
                let text = String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
                s.isTunnel = ["utun", "ipsec", "ppp"].contains(where: text.hasPrefix)
                if isInternal(interface: text) { s.isInternal = true }
            }
        }
        if !s.isInternal, let raw = CFDictionaryGetValue(info, Unmanaged.passUnretained(api.remote).toOpaque()) {
            let object = Unmanaged<CFTypeRef>.fromOpaque(raw).takeUnretainedValue()
            if CFGetTypeID(object) == CFDataGetTypeID() { s.isInternal = isLoopback(object as! CFData as Data) }
        }
        if s.pid >= 0, let waiting = s.waiting {
            s.waiting = nil
            count(s, waiting, api: api, ledger: ledger)
        }
    }

    private static func count(_ s: Socket, _ info: CFDictionary, api: API, ledger: Ledger) {
        guard let received = number(info, api.received), let sent = number(info, api.sent) else { return }
        // The owner is still unknown. A socket that closes early gets its counters first and its description last.
        guard s.pid >= 0 else { s.waiting = info; return }
        defer { s.received = received; s.sent = sent }
        if !s.hasBaseline {
            s.hasBaseline = true
            // Bytes a socket moved before we looked are history, not load.
            guard s.started >= ledger.opened else { return }
        }
        guard !s.isInternal, received >= s.received, sent >= s.sent else { return }
        let more = (received - s.received, sent - s.sent)
        guard more.0 + more.1 > 0 else { return }
        ledger.state.withLock {
            $0.counts[s.pid, default: NetCount(tunnelled: 0)].received += more.0
            $0.counts[s.pid]!.sent += more.1
            if s.isTunnel { $0.counts[s.pid]!.tunnelled! += more.0 + more.1 }
        }
    }

    /// Traffic that never leaves the Mac: loopback and the networks of virtual machines, whose bridges are numbered
    /// from 100. bridge0 is the Thunderbolt Bridge and leads outside.
    static func isInternal(interface name: String) -> Bool {
        if ["lo", "vmnet", "vmenet"].contains(where: name.hasPrefix) { return true }
        return name.hasPrefix("bridge") && Int(name.dropFirst(6)).map { $0 >= 100 } == true
    }

    /// address: a sockaddr. Loopback traffic never touches the network.
    static func isLoopback(_ address: Data) -> Bool {
        let b = [UInt8](address)
        guard b.count >= 8 else { return false }
        switch Int32(b[1]) {
        case AF_INET: return b[4] == 127
        case AF_INET6:
            guard b.count >= 24 else { return false }
            let ip = b[8..<24]
            if ip.dropLast().allSatisfy({ $0 == 0 }) { return ip.last == 1 }
            return Array(ip.prefix(13)) == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 127]
        default: return false
        }
    }
}
