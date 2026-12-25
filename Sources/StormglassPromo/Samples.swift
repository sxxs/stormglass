import StormglassModel

/// Made-up readings for pictures.
enum Sample {
    static let gb = 1_073_741_824.0, mb = 1e6

    private static func use(_ name: String, _ value: Double, in host: String? = nil, x count: Int = 1,
                            real process: String? = nil, _ purpose: String? = nil, suspect: String? = nil) -> ProcessUse {
        ProcessUse(id: name, name: name, host: host, count: count, value: value, process: process, purpose: purpose, suspect: suspect)
    }
    private static func reading(_ m: Metric, _ total: Double, _ level: Double, _ flow: Flow? = nil, _ top: [ProcessUse]) -> Reading {
        Reading(metric: m, total: total, level: level, flow: flow, top: top, confidence: .settled)
    }

    /// A video being converted while a backup runs.
    static let busy = Snapshot(readings: [
        reading(.cpu, 0.87, 0.92, nil, [use("ffmpeg", 9.6, in: "Terminal", "Converts audio and video"), use("Safari", 0.6), use("Mail", 0.2)]),
        reading(.gpu, 0.31, 0.5, nil, [use("Screen drawing", 0.18, real: "WindowServer", "Often: Many windows, animations, video or high-resolution displays", suspect: "Safari"), use("Safari", 0.11), use("Maps", 0.02)]),
        reading(.memory, 21.4 * gb, 0.38, nil, [use("Safari", 5.2 * gb), use("Xcode", 3.9 * gb), use("Photos", 1.8 * gb)]),
        reading(.disk, 212 * mb, 0.74, .write, [use("ffmpeg", 188 * mb, in: "Terminal", "Converts audio and video"), use("Time Machine", 21 * mb), use("Spotlight index", 3 * mb)]),
        reading(.network, 4.2 * mb, 0.62, .up, [use("Photos", 3.8 * mb), use("Mail", 0.2 * mb), use("Safari", 0.1 * mb)]),
        reading(.power, 46, 0.68, nil, [use("ffmpeg", 24, in: "Terminal"), use("Safari", 1.9), use("Photos", 0.8)]),
    ])

    /// Nothing the user started, yet the fans run: background services.
    static let services = Snapshot(readings: [
        reading(.cpu, 0.44, 0.6, nil, [use("Spotlight index", 3.1, real: "mds_stores", "Often: Many new or changed files, or after a macOS update"), use("Photo analysis", 1.2), use("macOS kernel", 0.4)]),
        reading(.gpu, 0.12, 0.27, nil, [use("Photo analysis", 0.09, real: "photoanalysisd", "Often: New photos, while the Mac is idle and charging"), use("Screen drawing", 0.03)]),
        reading(.memory, 17.8 * gb, 0.3, nil, [use("Safari", 4.4 * gb), use("Mail", 0.9 * gb), use("Finder", 0.3 * gb)]),
        reading(.disk, 38 * mb, 0.58, .read, [use("Spotlight index", 31 * mb, real: "mds_stores", "Often: Many new or changed files, or after a macOS update"), use("Photo analysis", 6 * mb)]),
        reading(.network, 26 * mb, 0.82, .down, [use("Network drive", 24 * mb, in: "Archive", "Files on a server, read or written by macOS"), use("Mail", 0.3 * mb)]),
        reading(.power, 27, 0.53, nil, [use("Spotlight index", 6.4, real: "mds_stores"), use("Photo analysis", 3.1), use("Safari", 0.4)]),
    ])

    static let calm = Snapshot(readings: [
        reading(.cpu, 0.05, 0.17, nil, [use("Safari", 0.3), use("Music", 0.1)]),
        reading(.gpu, 0.04, 0.14, nil, [use("Safari", 0.03)]),
        reading(.memory, 14.2 * gb, 0.24, nil, [use("Safari", 3.6 * gb), use("Mail", 0.8 * gb)]),
        reading(.disk, 0, 0, nil, []),
        reading(.network, 0.04 * mb, 0.15, .down, [use("Music", 0.03 * mb)]),
        reading(.power, 8, 0.19, nil, [use("Safari", 0.6), use("Music", 0.2)]),
    ])

    static let stuck = [StuckApp(id: 1, name: "Preview", seconds: 23, isConfirmed: true)]

    static func with(_ s: Snapshot, refinement: Double, provisional: Bool = false) -> Snapshot {
        var s = s
        s.refinement = refinement
        if provisional { for i in s.readings.indices where s.readings[i].metric != .memory { s.readings[i].confidence = .provisional } }
        return s
    }
}
