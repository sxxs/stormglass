import os

/// Small lock around shared state; critical sections never call out.
struct Locked<Value>: @unchecked Sendable {
    private let lock: OSAllocatedUnfairLock<Value>
    init(_ value: Value) { lock = OSAllocatedUnfairLock(uncheckedState: value) }
    func withLock<R>(_ body: (inout Value) -> R) -> R { lock.withLockUnchecked(body) }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
