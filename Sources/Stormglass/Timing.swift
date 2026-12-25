import AppKit
import QuartzCore

/// Measures the time from the show handler to the first frame. Does nothing unless STORMGLASS_TIMING is set.
@MainActor
final class Timing: NSObject {
    private let enabled = ProcessInfo.processInfo.environment["STORMGLASS_TIMING"] != nil
    private var start = 0.0
    private var link: CADisplayLink?

    func begin() {
        if enabled { start = CACurrentMediaTime() }
    }

    func trackFirstFrame(of window: NSWindow) {
        guard enabled, let view = window.contentView else { return }
        CATransaction.flush()
        report("commit", CACurrentMediaTime())
        link?.invalidate()
        link = view.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        report("first frame target", link.targetTimestamp)
        link.invalidate()
        self.link = nil
    }

    private func report(_ what: String, _ time: Double) {
        FileHandle.standardError.write(Data(String(format: "%@ %.1f ms\n", what, (time - start) * 1000).utf8))
    }
}
