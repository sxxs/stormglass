import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import StormglassModel
import StormglassUI
import SwiftUI

/// The storm behind everything: the colours of the icon.
struct Sky: View {
    var body: some View {
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5, 0], [1, 0], [0, 0.55], [0.62, 0.45], [1, 0.5], [0, 1], [0.45, 1], [1, 1]],
                     colors: [Color(red: 0.12, green: 0.20, blue: 0.31), Color(red: 0.27, green: 0.42, blue: 0.53), Color(red: 0.42, green: 0.58, blue: 0.66),
                              Color(red: 0.07, green: 0.12, blue: 0.21), Color(red: 0.18, green: 0.30, blue: 0.43), Color(red: 0.30, green: 0.45, blue: 0.56),
                              Color(red: 0.03, green: 0.06, blue: 0.12), Color(red: 0.06, green: 0.10, blue: 0.19), Color(red: 0.12, green: 0.18, blue: 0.29)])
    }
}

/// A plain text window, so that the panel has something to lie on.
struct Work: View {
    let dark: Bool
    var body: some View {
        let widths: [CGFloat] = [0.62, 0.88, 0.79, 0.93, 0.41, 0, 0.84, 0.9, 0.72, 0.86, 0.55, 0, 0.91, 0.67, 0.83, 0.88, 0.3, 0, 0.77, 0.9, 0.85, 0.49]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(0..<3) { _ in Circle().fill(.primary.opacity(0.18)).frame(width: 12) }
            }
            .padding(16)
            VStack(alignment: .leading, spacing: 15) {
                RoundedRectangle(cornerRadius: 5).fill(.primary.opacity(0.42)).frame(width: 250, height: 20).padding(.bottom, 8)
                ForEach(widths.indices, id: \.self) { i in
                    Capsule().fill(.primary.opacity(0.16)).frame(width: 752 * widths[i], height: 9)
                }
            }
            .padding(.horizontal, 44).padding(.top, 12)
            Spacer(minLength: 0)
        }
        .frame(width: 840, height: 740, alignment: .topLeading)
        .background(dark ? Color(white: 0.13) : Color(white: 0.985), in: .rect(cornerRadius: 18))
        .shadow(color: .black.opacity(0.35), radius: 40, y: 22)
    }
}

/// The background, sharp and as seen through glass. SwiftUI's own blur leaves stains when there is no screen.
@MainActor
struct Backdrop {
    let sharp: CGImage
    let frosted: CGImage

    static let light = Backdrop(dark: false)
    static let dark = Backdrop(dark: true)

    private init(dark: Bool) {
        let view = ZStack {
            Sky()
            Work(dark: dark).position(x: 1070, y: 480)
        }
        .frame(width: Scene.size.width, height: Scene.size.height)
        .environment(\.colorScheme, dark ? .dark : .light)
        let r = ImageRenderer(content: view)
        r.scale = 2
        r.isOpaque = true
        sharp = r.cgImage!
        let input = CIImage(cgImage: sharp)
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = input.clampedToExtent()
        blur.radius = 44
        let colour = CIFilter.colorControls()
        colour.inputImage = blur.outputImage
        colour.saturation = 1.4
        frosted = CIContext().createCGImage(colour.outputImage!, from: input.extent, format: .RGBA8,
                                            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
    }
}

struct Scene: View {
    static let size = CGSize(width: 1440, height: 900)
    var snapshot: Snapshot
    var expanded = false
    var stuck: [StuckApp] = []
    var dark = false
    var headline = ""
    var text = ""
    var keys: [String] = []
    var pressed = true
    var panelScale: CGFloat = 1.5
    var panelOpacity = 1.0
    var copyOpacity = 1.0
    private let centre = CGPoint(x: 1040, y: 450)

    var body: some View {
        let panel = PanelView(snapshot: snapshot, expanded: expanded, stuck: stuck).environment(\.drawsGlass, false)
        let backdrop = dark ? Backdrop.dark : Backdrop.light
        ZStack {
            Image(decorative: backdrop.sharp, scale: 2)
            ZStack {
                // Stands in for the system's glass, which needs a screen.
                Image(decorative: backdrop.frosted, scale: 2)
                    .mask {
                        RoundedRectangle(cornerRadius: 26 * panelScale, style: .continuous)
                            .frame(width: 414 * panelScale, height: height * panelScale).position(centre)
                    }
                panel.scaleEffect(panelScale).position(centre)
            }
            .opacity(panelOpacity)
            copy.opacity(copyOpacity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    /// Of the glass: rows, gaps and padding as in Token.
    private var height: CGFloat {
        let row: CGFloat = expanded ? 100 : 54
        return 6 * row + 5 * 5 + 20 + (stuck.isEmpty ? 0 : 59)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(headline).font(.system(size: 58, weight: .bold)).tracking(-1.2).lineSpacing(-2)
                .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.system(size: 23, weight: .regular)).lineSpacing(5)
                .foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
            if !keys.isEmpty {
                HStack(spacing: 10) { ForEach(keys, id: \.self) { Key(label: $0, pressed: pressed) } }.padding(.top, 14)
            }
        }
        .frame(width: 500, alignment: .leading)
        .position(x: 72 + 250, y: 450)
    }
}

struct Key: View {
    let label: String
    let pressed: Bool
    var body: some View {
        Text(label).font(.system(size: 28, weight: .medium)).foregroundStyle(.white.opacity(pressed ? 1 : 0.8))
            .frame(minWidth: 34).padding(.horizontal, 14).frame(height: 62)
            .background(.white.opacity(pressed ? 0.3 : 0.12), in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(pressed ? 0.6 : 0.3)))
            .offset(y: pressed ? 3 : 0)
    }
}
