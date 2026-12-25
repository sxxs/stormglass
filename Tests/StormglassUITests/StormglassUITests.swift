import StormglassModel
import Testing
@testable import StormglassUI

@Suite struct RowTextTests {
    private func state(_ metric: Metric, in snapshot: Snapshot) -> RowText.State {
        RowText(snapshot[metric], othersMeasured: snapshot.hasSettledRate).state
    }

    @Test func nothingReadsUnavailableBeforeTheFirstRates() {
        // What the sampler delivers at once: memory settled, the GPU total provisional, the rest unmeasured.
        var s = Snapshot.empty
        s.readings[2] = Reading(metric: .memory, total: 20e9, level: 0.3,
                                top: [ProcessUse(id: "a", name: "Safari", value: 4e9)], confidence: .settled)
        s.readings[1] = Reading(metric: .gpu, total: 0.2, level: 0.2, confidence: .provisional)
        #expect(state(.cpu, in: s) == .waiting && state(.disk, in: s) == .waiting && state(.network, in: s) == .waiting)
        #expect(state(.memory, in: s) == .busy)
    }

    @Test func aSilentSourceIsUnavailableOnceOthersSettled() {
        var s = Snapshot.empty
        s.readings[0] = Reading(metric: .cpu, total: 0.1, level: 0.2, confidence: .settled)
        #expect(state(.network, in: s) == .unavailable)
    }

    @Test func loadWithoutANameIsNotIdle() {
        let busy = Reading(metric: .disk, total: 5e6, level: 0.4, flow: .write, confidence: .settled)
        #expect(RowText(busy, othersMeasured: true).state == .unattributed)
        let quiet = Reading(metric: .disk, total: 0, level: 0, confidence: .settled)
        #expect(RowText(quiet, othersMeasured: true).state == .idle)
    }
}

@Suite struct SegmentCounterTests {
    @Test func smallChangesDoNotFlipASegment() {
        var c = SegmentCounter()
        var lit: [Int] = []
        for level in [0.56, 0.57, 0.59, 0.56] {
            c.update(level: level, confidence: .settled)
            lit.append(c.lit)
        }
        #expect(lit == [4, 4, 5, 5])
    }

    @Test func boundsAndGarbage() {
        var c = SegmentCounter()
        c.update(level: 7, confidence: .settled)
        #expect(c.lit == 8 && c.isHot)
        c.update(level: .nan, confidence: .settled)
        #expect(c.lit == 0)
        c.update(level: 0.9, confidence: .none)
        #expect(c.lit == 0)
    }
}

@Suite struct FormatTests {
    @Test func figures() {
        #expect(Format.percent(0.004) == "<1%" && Format.percent(1.4) == "100%" && Format.percent(.nan) == "0%")
        #expect(Format.cores(1.0) == "1 core" && Format.cores(9.8) == "9.8 cores" && Format.cores(0.01) == "<0.1 cores")
        #expect(Format.rate(1_500_000) == "1.5 MB/s" && Format.rate(923_000) == "923 KB/s" && Format.rate(500) == "<1 KB/s")
        #expect(Format.watts(28.3) == "28 W" && Format.watts(2.14) == "2.1 W" && Format.watts(0.01) == "<0.1 W")
        #expect(Format.memory(8.5 * 1_073_741_824) == "8.5 GB")
    }
}
