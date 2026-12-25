import CSampler
import Foundation
import StormglassModel
import Testing
@testable import SamplerCore

/// Runs against the real machine, one test at a time, because they count descriptors and threads.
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
        #expect(waitid(P_ALL, 0, &info, WEXITED | WNOHANG | WNOWAIT) == -1 || info.si_pid == 0)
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
