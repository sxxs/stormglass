import Testing
import StormglassModel

@Test func emptySnapshotHasAllMetricsInOrder() {
    #expect(Snapshot.empty.readings.map(\.metric) == Metric.allCases)
    // A hidden panel holds this one. Anything below 1 keeps an animation, and so the CPU, running.
    #expect(Snapshot.resting.refinement == 1)
}
