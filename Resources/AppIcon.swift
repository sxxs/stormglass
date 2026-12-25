// Draws the app icon: swift AppIcon.swift <output.iconset>, then iconutil -c icns.
//
// A storm glass: a sealed glass whose crystals grow when a storm is coming. They stand at different
// heights, like the meters of the panel, and one of them glows.
import AppKit
import SwiftUI

/// A column with a slanted tip. The two halves are its facets.
struct Crystal: Shape {
    enum Part { case whole, shaded }
    var part = Part.whole
    /// Where the tip sits, as a share of the width.
    let tip: CGFloat
    func path(in r: CGRect) -> Path {
        let x = r.minX + r.width * tip, left = r.minY + r.width * 0.95 * tip + r.width * 0.25
        let right = r.minY + r.width * 0.95 * (1 - tip) + r.width * 0.25
        return Path { p in
            p.move(to: CGPoint(x: x, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: right))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: part == .whole ? r.minX : x, y: r.maxY))
            if part == .whole { p.addLine(to: CGPoint(x: r.minX, y: left)) }
            p.closeSubpath()
        }
    }
}

struct Icon: View {
    /// Fewer, larger parts below 64 px, where details would turn to mush.
    let small: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 186, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(red: 0.36, green: 0.52, blue: 0.62), Color(red: 0.14, green: 0.24, blue: 0.36),
                                               Color(red: 0.05, green: 0.09, blue: 0.17)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.32), radius: 14, y: 11)
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05), .white.opacity(0.14)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 5)
            glass
        }
        .frame(width: 824, height: 824)
        .frame(width: 1024, height: 1024)
    }

    private var glass: some View {
        let size = small ? CGSize(width: 500, height: 560) : CGSize(width: 470, height: 580)
        let radius: CGFloat = small ? 190 : 186, wall: CGFloat = small ? 42 : 20
        let vial = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let inside = RoundedRectangle(cornerRadius: radius - wall, style: .continuous)
        let rim = LinearGradient(colors: [.white, .white.opacity(0.6), .white.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
        return VStack(spacing: small ? -10 : -8) {
            // The stopper.
            RoundedRectangle(cornerRadius: small ? 36 : 28, style: .continuous).fill(rim)
                .frame(width: small ? 260 : 206, height: small ? 90 : 66)
            ZStack {
                vial.fill(LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.22)], startPoint: .top, endPoint: .bottom))
                crystals.frame(width: size.width - 2 * wall, height: size.height - 2 * wall, alignment: .bottom).clipShape(inside)
                if !small {
                    Capsule().fill(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 20, height: 170).offset(x: -174, y: -96)
                }
                vial.strokeBorder(rim, lineWidth: wall)
            }
            .frame(width: size.width, height: size.height)
        }
        .shadow(color: .black.opacity(small ? 0 : 0.35), radius: 26, y: 18)
    }

    /// They grow from one spot on the ground, as real ones do.
    private var crystals: some View {
        ZStack(alignment: .bottom) {
            if small {
                crystal(120, 300, tip: 0.3).rotationEffect(.degrees(-30), anchor: .bottom)
                crystal(120, 330, tip: 0.7).rotationEffect(.degrees(30), anchor: .bottom)
                crystal(140, 450, tip: 0.5, hot: true)
            } else {
                crystal(72, 236, tip: 0.3).rotationEffect(.degrees(-60), anchor: .bottom)
                crystal(70, 250, tip: 0.7).rotationEffect(.degrees(58), anchor: .bottom)
                crystal(78, 330, tip: 0.35).rotationEffect(.degrees(-29), anchor: .bottom)
                crystal(76, 300, tip: 0.65).rotationEffect(.degrees(29), anchor: .bottom)
                crystal(98, 462, tip: 0.42, hot: true).rotationEffect(.degrees(2), anchor: .bottom)
            }
        }
        .offset(y: small ? 30 : 34)
    }

    private func crystal(_ width: CGFloat, _ height: CGFloat, tip: CGFloat, hot: Bool = false) -> some View {
        let light = hot ? [Color(red: 1, green: 0.82, blue: 0.4), Color(red: 1, green: 0.58, blue: 0.14)] : [.white, Color(red: 0.8, green: 0.89, blue: 0.95)]
        let dark = hot ? Color(red: 0.96, green: 0.38, blue: 0.02) : Color(red: 0.6, green: 0.74, blue: 0.84)
        return ZStack {
            Crystal(tip: tip).fill(LinearGradient(colors: light, startPoint: .top, endPoint: .bottom))
            Crystal(part: .shaded, tip: tip).fill(dark)
        }
        .frame(width: width, height: height)
        // One silhouette, or each facet would cast its shadow on the other.
        .compositingGroup()
        .shadow(color: hot ? .orange.opacity(small ? 0 : 0.8) : .black.opacity(small ? 0 : 0.18), radius: hot ? 34 : 8)
    }
}

MainActor.assumeIsolated {
    let dir = CommandLine.arguments[1]
    try! FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let px = points * scale
            let r = ImageRenderer(content: Icon(small: px <= 64))
            r.scale = CGFloat(px) / 1024
            let rep = NSBitmapImageRep(cgImage: r.cgImage!)
            rep.size = NSSize(width: points, height: points)
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name))
        }
    }
}
