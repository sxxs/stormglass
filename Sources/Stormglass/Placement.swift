import Foundation

enum Placement {
    static let topFraction = 0.22
    static let margin = 12.0

    /// Centred, the top edge about 22% below the top of the screen, moved up if the panel would not fit.
    /// `frame` and `visible` are the screen's frame with and without menu bar and Dock.
    /// `offset` is how far the user has dragged it from there.
    static func origin(for size: CGSize, frame: CGRect, visible: CGRect, offset: CGVector = .zero) -> CGPoint {
        let usable = visible.insetBy(dx: margin, dy: margin)
        let home = home(for: size, frame: frame)
        var x = home.x + offset.dx
        var y = home.y + offset.dy
        x = max(usable.minX, min(x, usable.maxX - size.width))
        // Bottom first, then top: if the panel is taller than the screen, its first rows stay visible.
        y = max(y, usable.minY)
        y = min(y, usable.maxY - size.height)
        return CGPoint(x: x.rounded(), y: y.rounded())
    }

    /// For a window that must stay readable while the panel is open: left of the panel's usual place,
    /// or at the lower edge if the screen is too narrow for both.
    static func beside(_ panel: CGSize, size: CGSize, frame: CGRect, visible: CGRect) -> CGPoint {
        let usable = visible.insetBy(dx: margin, dy: margin), home = home(for: panel, frame: frame)
        let left = home.x - 2 * margin - size.width
        guard left >= usable.minX else { return CGPoint(x: (frame.midX - size.width / 2).rounded(), y: usable.minY) }
        let y = max(usable.minY, min(home.y + panel.height - size.height, usable.maxY - size.height))
        return CGPoint(x: left.rounded(), y: y.rounded())
    }

    static func home(for size: CGSize, frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX - size.width / 2, y: frame.maxY - frame.height * topFraction - size.height)
    }
}
