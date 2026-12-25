import Darwin
import Foundation
import StormglassModel
import SamplerCore

let help = """
Usage: stormglass-cli [--once | --watch] [--json] [--top N] [--settle] [--public-only]

  --once         Print one reading after about 130 ms and exit (default).
  --watch        Keep printing until interrupted, about once per second.
  --json         Print one JSON object per reading.
  --top N        Processes per metric, 1 to 3 (default 1).
  --settle       With --once: wait 500 ms for steadier values.
  --public-only  Do without NetworkStatistics and coalitions, to test the nettop and ps fallbacks.
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(64)
}

var watch = false, once = false, json = false, settle = false, publicOnly = false, top = 1
var arguments = CommandLine.arguments.dropFirst()
while let a = arguments.popFirst() {
    switch a {
    case "--once": once = true
    case "--watch": watch = true
    case "--json": json = true
    case "--settle": settle = true
    case "--public-only": publicOnly = true
    case "--top":
        guard let n = arguments.popFirst().flatMap({ Int($0) }), (1...3).contains(n) else { fail("--top needs a number from 1 to 3") }
        top = n
    case "-h", "--help": print(help); exit(0)
    default: fail("Unknown option \(a)\n\n\(help)")
    }
}
if watch && once { fail("Use either --once or --watch") }

struct Line: Encodable {
    /// Milliseconds since the start.
    var elapsed: Int
    var readings: [Reading]
}

enum Text {
    static func bytes(_ v: Double) -> String {
        var v = v, unit = 0
        let units = ["B", "KB", "MB", "GB", "TB"]
        while v >= 999.5, unit < units.count - 1 { v /= 1000; unit += 1 }
        return String(format: v < 10 && unit > 0 ? "%.1f %@" : "%.0f %@", v, units[unit])
    }

    static func value(_ v: Double, _ metric: Metric) -> String {
        switch metric {
        case .cpu: String(format: "%.1f cores", v)
        case .gpu: String(format: "%.0f%%", v * 100)
        case .memory: String(format: "%.1f GB", v / 1_073_741_824)
        case .disk, .network: bytes(v) + "/s"
        case .power: String(format: "%.1f W", v)
        }
    }

    static func process(_ p: ProcessUse, _ metric: Metric) -> String {
        p.name + (p.count > 1 ? " ×\(p.count)" : "") + (p.host.map { " (\($0))" } ?? "")
            + (p.process.map { " [\($0)]" } ?? "") + (p.suspect.map { " probably \($0)" } ?? "") + " " + value(p.value, metric)
    }

    static func reading(_ r: Reading, top: Int) -> String {
        let label = r.metric.rawValue.capitalized.padding(toLength: 8, withPad: " ", startingAt: 0)
        let filled = Int((r.level * 8).rounded())
        let meter = String(repeating: "▮", count: filled) + String(repeating: "▯", count: 8 - filled)
        let total = r.total.map { r.metric == .cpu ? String(format: "%.0f%%", $0 * 100) : value($0, r.metric) } ?? "–"
        let arrow = r.flow.map { [.read: "R", .write: "W", .down: "↓", .up: "↑"][$0]! + " " } ?? ""
        let names = r.top.prefix(top).map { process($0, r.metric) }.joined(separator: ", ")
        return "\(label) \(meter) \((arrow + total).padding(toLength: 12, withPad: " ", startingAt: 0)) \(names)\(r.viaVPN ? " via VPN" : "")"
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
let sampler = publicOnly ? Sampler(usePrivateInterfaces: false) : Sampler()
let begin = DispatchTime.now().uptimeNanoseconds
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

for number in [SIGINT, SIGTERM] { signal(number, SIG_IGN) }
let interrupts = [SIGINT, SIGTERM].map { number in
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler { sampler.stop(); exit(0) }
    source.activate()
    return source
}

sampler.start { snapshot in
    let isDone = snapshot[.cpu].confidence >= (settle ? .settled : .provisional)
    guard watch || isDone else { return }
    let elapsed = Int((DispatchTime.now().uptimeNanoseconds - begin) / 1_000_000)
    var readings = snapshot.readings
    for i in readings.indices { readings[i].top = Array(readings[i].top.prefix(top)) }
    if json {
        if let data = try? encoder.encode(Line(elapsed: elapsed, readings: readings)) { print(String(decoding: data, as: UTF8.self)) }
    } else {
        if watch { print(isatty(STDOUT_FILENO) == 1 ? "\u{1B}[H\u{1B}[2J" : "-- \(elapsed) ms") }
        print(readings.map { Text.reading($0, top: top) }.joined(separator: "\n"))
    }
    if !watch {
        sampler.stop()
        exit(0)
    }
}
dispatchMain()
