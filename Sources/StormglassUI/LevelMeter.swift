import SwiftUI

/// Eight chunky segments with a wider gap in the middle, so half full is seen and not measured.
struct LevelMeter: View {
    let lit: Int
    let hot: Bool
    let palette: Palette

    static let segment = CGSize(width: 14, height: 16)
    static let gap: CGFloat = 3
    static let middleGap: CGFloat = 7
    static let width = segment.width * 8 + gap * 6 + middleGap

    var body: some View {
        HStack(spacing: Self.middleGap) {
            half(0..<4)
            half(4..<8)
        }
        .frame(width: Self.width, height: Self.segment.height)
    }

    private func half(_ range: Range<Int>) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(range, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(i < lit ? (hot ? palette.hot : palette.segmentOn) : palette.segmentOff)
                    .frame(width: Self.segment.width, height: Self.segment.height)
            }
        }
    }
}
