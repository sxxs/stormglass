import CSampler
import Foundation
import StormglassModel

/// Measures all metrics between start() and stop() and does nothing at all otherwise.
/// Both may be called from any thread, in any order and any number of times.
public final class Sampler: Sampling {
    private let options: Options
    private let session = Locked<Session?>(nil)
    private let relaxed = Locked(false)

    public var isRelaxed: Bool {
        get { relaxed.withLock { $0 } }
        set { relaxed.withLock { $0 = newValue } }
    }

    public init() { options = Options() }

    /// For tests and diagnostics: false does without NetworkStatistics and coalitions, the two that have a fallback.
    package init(usePrivateInterfaces: Bool) {
        options = Options(useNetworkStatistics: usePrivateInterfaces, useCoalitions: usePrivateInterfaces)
    }

    deinit { session.withLock { $0 }?.cancel() }

    /// A running session is replaced.
    public func start(_ onSnapshot: @escaping @MainActor @Sendable (Snapshot) -> Void) {
        let new = Session(options: options, relaxed: relaxed, onSnapshot: onSnapshot)
        let old = session.withLock { s -> Session? in
            defer { s = new }
            return s
        }
        old?.cancel()
        new.begin()
    }

    /// Returns at once. No snapshot is delivered afterwards when called on the main actor.
    public func stop() {
        let old = session.withLock { s -> Session? in
            defer { s = nil }
            return s
        }
        old?.cancel()
    }
}

/// One showing of the panel. Every session has its own queue and counters, so that a quick
/// stop and start never waits for, or mixes with, the previous one.
private final class Session: @unchecked Sendable {
    private struct Shared {
        var cancelled = false
        var timer: DispatchSourceTimer?
        var net: NetSource?
    }

    private let shared = Locked(Shared())
    private let queue = DispatchQueue(label: "stormglass.sampler", qos: .userInitiated)
    private let relaxed: Locked<Bool>
    private let onSnapshot: @MainActor @Sendable (Snapshot) -> Void
    private let children = ChildRunner()
    private let cores = Double(ProcessInfo.processInfo.processorCount)

    // On the queue only.
    private let sweeper: Sweeper
    private let catalog = Catalog()
    private let presenter = Presenter()
    private var previous: Raw?
    private var step = 0
    private var origin: UInt64 = 0
    /// End of the current window, in seconds after the baseline.
    private var due = 0.0

    init(options: Options, relaxed: Locked<Bool>, onSnapshot: @escaping @MainActor @Sendable (Snapshot) -> Void) {
        self.onSnapshot = onSnapshot
        self.relaxed = relaxed
        sweeper = Sweeper(options: options, children: children)
    }

    private var isCancelled: Bool { shared.withLock { $0.cancelled } }

    func begin() { queue.async { self.first() } }

    func cancel() {
        let (timer, net) = shared.withLock { s -> (DispatchSourceTimer?, NetSource?) in
            defer { s = Shared(cancelled: true) }
            return (s.timer, s.net)
        }
        timer?.cancel()
        net?.destroy()
        children.cancel()
    }

    private func first() {
        guard !isCancelled else { return }
        let net = sweeper.open()
        let keep = shared.withLock { s -> Bool in
            if !s.cancelled { s.net = net }
            return !s.cancelled
        }
        guard keep else { net?.destroy(); return }
        guard let raw = sweeper.sweep(isCancelled: { self.isCancelled }) else { return }
        origin = raw.processes.time
        previous = raw
        presentInstant(raw)
        deliver()
        schedule()
    }

    /// Windows end 130 ms, 500 ms, 1 s, 2 s, ... after the baseline.
    private func schedule() {
        let elapsed = Difference.seconds(origin, ls_now())
        switch step {
        case 0: due = 0.13
        case 1: due = 0.5
        case 2: due = 1
        // After a hold-up, go on from now instead of catching up.
        default: due = max(due, elapsed - 0.5) + (relaxed.withLock { $0 } ? 2 : 1)
        }
        let delay = max(0.02, due - elapsed)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + delay, leeway: .milliseconds(step < 2 ? 2 : 50))
        timer.setEventHandler { [weak self] in self?.tick() }
        let start = shared.withLock { s -> Bool in
            guard !s.cancelled else { return false }
            s.timer = timer
            return true
        }
        // A dispatch source must be activated before it may be released, even if it is cancelled.
        if !start { timer.cancel() }
        timer.activate()
    }

    private func tick() {
        guard !isCancelled, let previous else { return }
        if step == 1 { sweeper.checkNetwork() }
        guard let raw = sweeper.sweep(isCancelled: { self.isCancelled }) else { return }
        if raw.slept > previous.slept + 100_000_000 {
            // The Mac slept in between: start over instead of showing the wake-up storm as a rate.
            origin = raw.processes.time
            step = 0
            self.previous = raw
            presenter.forget()
            return schedule()
        }
        catalog.beginRound(raw.processes.value.values)
        var rates = Difference.rates(from: previous, to: raw, catalog: catalog, cores: cores)
        // Looking up a thousand names keeps us busy ourselves at first. On an idle Mac that alone would rank first.
        if step < 2, let own = raw.processes.value[getpid()] { rates.cpu.shares[catalog.group(of: own)] = nil; rates.power.shares[catalog.group(of: own)] = nil }
        let confidence: Confidence = step == 0 ? .provisional : .settled
        let average = step >= 2
        let alive = presentMemory(raw)
        // GPU first: it tells for whom WindowServer spends its CPU time.
        presenter.update(.gpu, with: rates.gpu, confidence: confidence, average: average, alive: alive)
        presenter.update(.cpu, with: rates.cpu, confidence: confidence, average: average, alive: alive, cores: cores)
        presenter.update(.disk, with: rates.disk, confidence: confidence, average: average, alive: alive)
        presenter.update(.network, with: rates.network, confidence: confidence, average: average, alive: alive, drives: raw.drives)
        // Graphics energy arrives in steps of 500 ms, so this one takes a window longer to settle.
        presenter.update(.power, with: rates.power, confidence: step < 2 ? .provisional : .settled, average: average, alive: alive)
        catalog.endRound()
        // The first two windows share the baseline, so the second one is longer and steadier.
        if step >= 1 { self.previous = raw }
        step += 1
        deliver()
        schedule()
    }

    private func presentInstant(_ raw: Raw) {
        catalog.beginRound(raw.processes.value.values)
        let alive = presentMemory(raw)
        if let percent = raw.gpuPercent {
            presenter.update(.gpu, with: Load(total: (Double(percent) / 100, 0)), confidence: .provisional, average: false, alive: alive)
        }
        if let watts = raw.watts {
            presenter.update(.power, with: Load(total: (watts, 0)), confidence: .provisional, average: false, alive: alive)
        }
        catalog.endRound()
    }

    private func presentMemory(_ raw: Raw) -> Set<Group> {
        let load = Difference.memory(raw, catalog: catalog)
        let m = raw.memory
        let pressure = m.map { (Double($0.used) / Double(max($0.physical, 1)), Int($0.freePercent), Int($0.pressure)) }
        let alive = Set(raw.processes.value.values.map { catalog.group(of: $0) })
        presenter.update(.memory, with: load, confidence: .settled, average: false, alive: alive, memory: pressure)
        return alive
    }

    private func deliver() {
        var snapshot = presenter.snapshot
        // step counts the windows that are complete.
        snapshot.refinement = [0, 0.3, 0.6, 0.85][safe: step] ?? 1
        DispatchQueue.main.async {
            guard !self.isCancelled else { return }
            MainActor.assumeIsolated { self.onSnapshot(snapshot) }
        }
    }
}
