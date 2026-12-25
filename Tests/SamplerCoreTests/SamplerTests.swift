import CSampler
import Foundation
import StormglassModel
import Testing
@testable import SamplerCore

/// Runs against the real machine, one test at a time, because they count descriptors and children.
@Suite(.serialized) @MainActor struct SamplerTests {
    final class Box { var snapshots: [Snapshot] = [] }

    private func descriptors() -> Int { (0..<Int32(getdtablesize())).count { fcntl($0, F_GETFD) != -1 } }

    @Test(arguments: [true, false]) func deliversTheAgreedSequence(usePrivateInterfaces: Bool) async throws {
        let box = Box(), sampler = Sampler(usePrivateInterfaces: usePrivateInterfaces)
        sampler.start { box.snapshots.append($0) }
        try await Task.sleep(for: .milliseconds(1700))
        sampler.stop()
        let count = box.snapshots.count
        try #require(count >= 3)
        for s in box.snapshots {
            #expect(s.readings.map(\.metric) == Metric.allCases)
            #expect(s.readings.allSatisfy { (0...1).contains($0.level) && $0.top.count <= 3 })
            #expect(s.readings.flatMap(\.top).allSatisfy { $0.value.isFinite && $0.value > 0 && !$0.name.isEmpty && $0.count >= 1 })
        }
        #expect(box.snapshots[0][.memory].confidence == .settled && !box.snapshots[0][.memory].top.isEmpty)
        #expect(box.snapshots[0][.cpu].confidence == .none)
        #expect(box.snapshots[1][.cpu].confidence == .provisional)
        #expect(box.snapshots[2][.cpu].confidence == .settled)
        try await Task.sleep(for: .milliseconds(1200))
        #expect(box.snapshots.count == count)
    }

    @Test func stopIsSafeAtAnyMoment() async throws {
        let sampler = Sampler(), box = Box()
        sampler.stop()
        sampler.start { box.snapshots.append($0) }
        sampler.start { box.snapshots.append($0) }
        sampler.stop()
        sampler.stop()
        try await Task.sleep(for: .milliseconds(400))
        #expect(box.snapshots.isEmpty)
        do { let dropped = Sampler(); dropped.start { box.snapshots.append($0) } }
        try await Task.sleep(for: .milliseconds(400))
        #expect(box.snapshots.isEmpty)
    }

    @Test(arguments: [true, false]) func cyclesLeaveNoDescriptorsOrChildren(usePrivateInterfaces: Bool) async throws {
        let sampler = Sampler(usePrivateInterfaces: usePrivateInterfaces)
        sampler.start { _ in }
        try await Task.sleep(for: .milliseconds(300))
        sampler.stop()
        try await Task.sleep(for: .milliseconds(300))
        let before = descriptors()
        for i in 0..<60 {
            sampler.start { _ in }
            try await Task.sleep(for: .milliseconds(i * 7 % 160))
            sampler.stop()
        }
        try await Task.sleep(for: .milliseconds(500))
        #expect(descriptors() <= before)
        var info = siginfo_t()
        // No child at all: one that still runs would not fail the call.
        let result = waitid(P_ALL, 0, &info, WEXITED | WNOHANG | WNOWAIT), error = errno
        #expect(result == -1 && error == ECHILD)
    }

    @Test func exitedChildrenAreNoProcesses() {
        var pid: Int32 = 0, argv: [UnsafeMutablePointer<CChar>?] = [strdup("/usr/bin/true"), nil]
        defer { free(argv[0]) }
        #expect(posix_spawn(&pid, "/usr/bin/true", nil, nil, &argv, nil) == 0)
        var info = siginfo_t()
        #expect(waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT) == 0)
        let capacity = ls_process_capacity()
        let list = [ls_proc](unsafeUninitializedCapacity: Int(capacity)) { $1 = Int(ls_processes($0.baseAddress, capacity)) }
        #expect(list.contains { $0.pid == getpid() } && list.contains { $0.pid == 0 } && !list.contains { $0.pid == pid })
        waitpid(pid, nil, 0)
    }

    /// A shell that execs, seen as another user's process: without start time and image.
    @Test func execOfAnUnreadableProcessIsNoticed() async throws {
        var pid: Int32 = 0
        let words = ["/bin/sh", "-c", "sleep 0.4; exec /bin/sleep 5"]
        var argv: [UnsafeMutablePointer<CChar>?] = words.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        #expect(posix_spawn(&pid, "/bin/sh", nil, nil, &argv, nil) == 0)
        defer { kill(pid, SIGKILL); waitpid(pid, nil, 0) }
        let catalog = Catalog(), p = ls_proc(pid: pid, readable: false, coalition: 0, start: 0, image: 0, cpu: 0, footprint: 0, diskRead: 0, diskWritten: 0, energy: 0)
        catalog.beginRound([p])
        let before = catalog.group(of: p)
        catalog.endRound()
        try await Task.sleep(for: .milliseconds(1000))
        catalog.beginRound([p])
        #expect(before.service != "sleep" && catalog.group(of: p).service == "sleep")
    }

    @Test func childRunnerReadsTimesOutAndCancels() async {
        #expect(ChildRunner().run(["/bin/echo", "a b"]) == "a b\n")
        #expect(ChildRunner().run(["/nonexistent"]) == nil)
        let begin = Date()
        #expect(ChildRunner().run(["/bin/sleep", "5"], timeout: 0.1) == nil)
        let runner = ChildRunner()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { runner.cancel() }
        #expect(runner.run(["/bin/sleep", "5"], timeout: 4) == nil)
        #expect(runner.run(["/bin/echo", "late"]) == nil)
        #expect(Date().timeIntervalSince(begin) < 2)
    }

    @Test func ticksConvertToNanoseconds() {
        // One day of CPU time must survive the conversion on a 125/3 timebase.
        let day = UInt64(86400) * 24_000_000
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        #expect(ls_ticks_to_ns(day) == day * UInt64(base.numer) / UInt64(base.denom))
    }
}
