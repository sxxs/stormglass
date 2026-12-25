import SwiftUI
import StormglassModel

/// Appears below the others, so that nothing the eye is resting on moves.
struct StuckRow: View {
    let apps: [StuckApp]
    let palette: Palette

    var body: some View {
        if let first = apps.first {
            HStack(alignment: .top, spacing: 0) {
                Image(systemName: "hourglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(first.isConfirmed ? palette.onHot : palette.text)
                    .frame(width: Token.badge, height: Token.badge)
                    .background(first.isConfirmed ? palette.hot : palette.badge, in: .circle)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Self.title(first)).font(Token.valueFont).foregroundStyle(palette.text).frame(height: 19)
                    Text(Self.duration(first.seconds) ?? " ").font(Token.detailFont).foregroundStyle(palette.secondary)
                        .frame(height: 15)
                }
                .frame(width: LevelMeter.width, alignment: .leading)
                .padding(.leading, Token.badgeGap)
                VStack(alignment: .leading, spacing: 1) {
                    Text(first.name).font(Token.nameFont).foregroundStyle(palette.text).frame(height: 19)
                    Text(Self.detail(apps)).font(Token.detailFont).foregroundStyle(palette.secondary).frame(height: 15)
                }
                .frame(width: Token.whoWidth, alignment: .leading)
                .padding(.leading, Token.columnGap)
            }
            .lineLimit(1)
            .frame(height: Token.rowHeight, alignment: .top)
            .padding(Token.modulePadding)
            .background {
                let shape = RoundedRectangle(cornerRadius: Token.moduleCorner, style: .continuous)
                shape.fill(palette.module).overlay(shape.strokeBorder(palette.moduleEdge))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.title(first))
            .accessibilityValue(apps.map(\.name).joined(separator: ", "))
        }
    }

    static func title(_ app: StuckApp) -> String { app.isConfirmed ? "Not responding" : "Slow to respond" }

    static func duration(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds >= 1 else { return nil }
        if seconds < 60 { return "for \(Int(seconds)) s" }
        if seconds < 3600 { return "for \(Int(seconds / 60)) min" }
        return "for \(Int(seconds / 3600)) h"
    }

    static func detail(_ apps: [StuckApp]) -> String {
        switch apps.count {
        case 1: apps[0].isConfirmed ? "⌥⌘Esc to force quit" : "May recover by itself"
        case 2: "and \(apps[1].name)"
        default: "and \(apps.count - 1) more"
        }
    }
}
