import CSampler
import Darwin
import Foundation

/// Runs short-lived system tools for the fallbacks. cancel() kills a running one from any thread.
final class ChildRunner: @unchecked Sendable {
    private struct State { var pid: Int32 = 0; var cancelled = false }
    private let state = Locked(State())

    func cancel() {
        state.withLock {
            $0.cancelled = true
            if $0.pid > 0 { kill($0.pid, SIGKILL) }
        }
    }

    /// Standard output, or nil after an error, a cancel or the timeout.
    func run(_ arguments: [String], timeout: TimeInterval = 1) -> String? {
        var argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        var fd: Int32 = -1
        // Spawning inside the lock leaves cancel() no gap in which it would miss the child.
        let pid = state.withLock { s -> Int32 in
            guard !s.cancelled, ls_spawn(&argv, &s.pid, &fd) == 0 else { s.pid = 0; return 0 }
            return s.pid
        }
        guard pid > 0 else { return nil }
        var data = Data(), chunk = [UInt8](repeating: 0, count: 65536), complete = false
        let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(timeout * 1e9)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard now < deadline else { break }
            let ready = poll(&p, 1, Int32((deadline - now) / 1_000_000) + 1)
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { break }
            let n = read(fd, &chunk, chunk.count)
            if n < 0, errno == EINTR { continue }
            if n <= 0 { complete = n == 0; break }
            data.append(contentsOf: chunk[..<n])
        }
        close(fd)
        if !complete { kill(pid, SIGKILL) }
        // Wait without reaping first: once reaped, the pid could belong to a stranger that cancel() would hit.
        var info = siginfo_t()
        while waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) < 0, errno == EINTR {}
        let cancelled = state.withLock { s -> Bool in
            var status: Int32 = 0
            waitpid(pid, &status, 0)
            s.pid = 0
            return s.cancelled
        }
        return complete && !cancelled ? String(decoding: data, as: UTF8.self) : nil
    }
}

enum Parse {
    /// Lines of "ps -Axo pid=,time=,rss=". CPU time in nanoseconds, memory in bytes.
    static func ps(_ text: String) -> [Int32: (cpu: UInt64, memory: UInt64)] {
        var result: [Int32: (cpu: UInt64, memory: UInt64)] = [:]
        for line in text.split(separator: "\n") {
            let f = line.split(separator: " ")
            guard f.count == 3, let pid = Int32(f[0]), let time = cpuTime(f[1]), let kb = UInt64(f[2]) else { continue }
            result[pid] = (UInt64(time * 1e9), kb * 1024)
        }
        return result
    }

    /// "1-02:03:04.56", "02:03:04" or "123:45.67" in seconds.
    static func cpuTime(_ s: Substring) -> Double? {
        let days = s.split(separator: "-")
        guard let clock = days.last, days.count <= 2 else { return nil }
        var seconds = 0.0
        for part in clock.split(separator: ":") {
            guard let v = Double(part), v >= 0 else { return nil }
            seconds = seconds * 60 + v
        }
        if days.count == 2 {
            guard let d = Double(days[0]) else { return nil }
            seconds += d * 86400
        }
        return seconds.isFinite && seconds < 1e10 ? seconds : nil
    }

    /// CSV of "nettop -P -n -x -L 1 -J bytes_in,bytes_out": "name.pid,in,out,". Names may contain commas and dots.
    static func nettop(_ text: String) -> [Int32: NetCount] {
        var result: [Int32: NetCount] = [:]
        for line in text.split(separator: "\n") {
            var f = line.split(separator: ",", omittingEmptySubsequences: false)
            if f.last?.isEmpty == true { f.removeLast() }
            guard f.count >= 3, let sent = UInt64(f[f.count - 1]), let received = UInt64(f[f.count - 2]) else { continue }
            guard let pid = f[f.count - 3].split(separator: ".").last.flatMap({ Int32($0) }) else { continue }
            result[pid, default: NetCount()].received += received
            result[pid]!.sent += sent
        }
        return result
    }
}
