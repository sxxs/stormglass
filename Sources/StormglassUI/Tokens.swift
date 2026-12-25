import SwiftUI

/// Every size and colour of the panel in one place.
enum Token {
    static let corner: CGFloat = 26
    static let padding: CGFloat = 10
    /// Concentric with the panel's corner.
    static let moduleCorner: CGFloat = 16
    static let modulePadding: CGFloat = 8
    static let badge: CGFloat = 32
    static let badgeGap: CGFloat = 11
    static let columnGap: CGFloat = 18
    static let whoWidth: CGFloat = 180
    static let rowHeight: CGFloat = 38
    static let rowHeightExpanded: CGFloat = 84
    static let rowGap: CGFloat = 5

    static let nameFont = Font.system(size: 16, weight: .semibold)
    static let valueFont = Font.system(size: 13, weight: .semibold).monospacedDigit()
    static let labelFont = Font.system(size: 12, weight: .medium)
    static let purposeFont = Font.system(size: 11)
    static let detailFont = Font.system(size: 12, weight: .medium).monospacedDigit()
}

/// Colours are explicit rather than hierarchical styles, so their contrast does not depend on
/// what the glass decides to do with vibrancy.
struct Palette {
    let dark: Bool
    let increasedContrast: Bool

    var ink: Color { dark ? .white : .black }
    var text: Color { ink.opacity(dark ? 0.96 : 0.9) }
    var secondary: Color { ink.opacity(increasedContrast ? 0.92 : (dark ? 0.74 : 0.68)) }
    var segmentOn: Color { ink.opacity(dark ? 0.92 : 0.78) }
    var segmentOff: Color { ink.opacity(increasedContrast ? 0.3 : (dark ? 0.16 : 0.12)) }
    var badge: Color { ink.opacity(dark ? 0.13 : 0.08) }
    var hot: Color { dark ? Color(red: 1, green: 0.58, blue: 0.16) : Color(red: 0.86, green: 0.33, blue: 0) }
    var progress: Color { ink.opacity(increasedContrast ? 0.7 : (dark ? 0.42 : 0.34)) }
    var onHot: Color { dark ? Color(red: 0.16, green: 0.07, blue: 0) : .white }
    /// Pulls the glass towards the scheme, so text stays legible even with the system's glass tint at zero.
    var veil: Color { dark ? .black.opacity(increasedContrast ? 0.6 : 0.35) : .white.opacity(increasedContrast ? 0.7 : 0.38) }
    /// Rows are plates in the direction of the scheme, which also raises the contrast of the text on them.
    var module: Color { dark ? .black.opacity(0.2) : .white.opacity(0.4) }
    var moduleEdge: Color { ink.opacity(increasedContrast ? 0.4 : (dark ? 0.09 : 0.05)) }
    var edge: Color { ink.opacity(increasedContrast ? 0.7 : (dark ? 0.16 : 0.08)) }
    var opaque: Color { dark ? Color(white: 0.13) : Color(white: 0.96) }
}
