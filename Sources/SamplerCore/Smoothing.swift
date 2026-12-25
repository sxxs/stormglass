/// Exponential average per key. Keys that vanish fade out instead of dropping to nothing.
struct Smoother<Key: Hashable> {
    var weight = 0.5
    private(set) var values: [Key: Double] = [:]

    mutating func reset(to new: [Key: Double]) { values = new }

    mutating func scale(by factor: Double) { values = values.mapValues { $0 * factor } }

    mutating func add(_ new: [Key: Double], alive: (Key) -> Bool, floor: Double) {
        for key in values.keys where new[key] == nil {
            let faded = values[key]! * (1 - weight)
            values[key] = alive(key) && faded > floor ? faded : nil
        }
        for (key, v) in new { values[key] = values[key, default: 0] * (1 - weight) + v * weight }
    }
}

/// Keeps the first name steady while two processes are about equally busy.
struct Leader<Key: Hashable> {
    private(set) var current: Key?
    private var challenger: Key?
    private var wins = 0

    /// ranked: busiest first. Returns the same entries with the holder of the first place on top.
    /// patience: how many samples in a row a challenger has to win.
    mutating func settle(_ ranked: [(key: Key, value: Double)], patience: Int = 2, alive: (Key) -> Bool) -> [(key: Key, value: Double)] {
        guard let first = ranked.first else { self = Leader(); return [] }
        guard let current, current != first.key, alive(current),
              let index = ranked.firstIndex(where: { $0.key == current }) else {
            crown(first.key)
            return ranked
        }
        let lead = first.value / max(ranked[index].value, .leastNormalMagnitude)
        if lead >= 1.15 {
            wins = challenger == first.key ? wins + 1 : 1
            challenger = first.key
        } else {
            challenger = nil
            wins = 0
        }
        // Twice the load is not a photo finish; waiting another second would show the wrong name.
        if wins >= patience || lead >= 2 {
            crown(first.key)
            return ranked
        }
        var kept = ranked
        kept.insert(kept.remove(at: index), at: 0)
        return kept
    }

    private mutating func crown(_ key: Key) { current = key; challenger = nil; wins = 0 }
}
