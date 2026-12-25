import SwiftUI

/// Fills once while the measurement settles, then goes away. It keeps to the panel's edge and moves in one
/// direction only: anything livelier, or anything close to the figures, keeps the eye from reading them.
struct ProgressLine: View {
    let refinement: Double
    let palette: Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let done = refinement >= 1
        Capsule().fill(palette.progress)
            .frame(height: 2)
            .scaleEffect(x: max(0, min(refinement, 1)), anchor: .leading)
            // A new start jumps back to the left instead of running backwards.
            .animation(reduceMotion || refinement == 0 ? nil : .easeOut(duration: 0.6), value: refinement)
            .opacity(done ? 0 : 1)
            .animation(done ? .easeOut(duration: 0.3).delay(0.35) : nil, value: done)
            .accessibilityHidden(true)
    }
}
