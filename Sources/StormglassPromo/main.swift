// Pictures for the release page, without a screen: StormglassPromo stills <folder> | video <folder>
import AppKit
import StormglassModel
import SwiftUI

@MainActor func save(_ scene: Scene, _ path: String, scale: CGFloat) {
    let r = ImageRenderer(content: scene)
    r.scale = scale
    r.isOpaque = true
    guard let image = r.cgImage, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fatalError("cannot render \(path)")
    }
    try! data.write(to: URL(fileURLWithPath: path))
}

let shortcut = ["⌃", "⌥", "⌘", "M"]

@MainActor func stills(_ dir: String) {
    let scenes: [(String, Scene)] = [
        ("1-glance", Scene(snapshot: Sample.busy, headline: "See what’s brewing on your Mac.",
                           text: "Hold a key and see how busy your Mac is, and which app is behind it. Let go and it’s gone.", keys: shortcut)),
        ("2-services", Scene(snapshot: Sample.services, expanded: true, dark: true, headline: "Plain names for cryptic services.",
                             text: "What is mds_stores, and why is it so busy? Stormglass tells you in a few words.", keys: ["⇧"], panelScale: 1.25)),
        ("3-stuck", Scene(snapshot: Sample.calm, stuck: Sample.stuck, headline: "Finds the app that’s stuck.",
                          text: "When an app no longer responds, it shows up at the bottom, with how long it has been stuck.", panelScale: 1.5)),
        ("4-calm", Scene(snapshot: Sample.calm, dark: true, headline: "Quiet when you’re not looking.",
                         text: "No menu bar icon and no background sampling. It asks for no permissions and never goes online.")),
    ]
    for (name, scene) in scenes { save(scene, "\(dir)/\(name).png", scale: 2) }
}

/// 0 before a, 1 after b, eased in between.
func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double {
    let x = min(1, max(0, (t - a) / (b - a)))
    return x * x * (3 - 2 * x)
}

@MainActor func video(_ dir: String) {
    let fps = 30.0, length = 19.0
    for frame in 0..<Int(length * fps) {
        let t = Double(frame) / fps
        var s = Scene(snapshot: Sample.busy)
        s.keys = shortcut
        switch t {
        case ..<7:
            // Hold: the first rough figures, then the settled ones.
            s.headline = "See what’s brewing on your Mac."
            s.text = t < 5.8 ? "Hold a key to look." : "Let go and it’s gone."
            s.pressed = t >= 1.5 && t < 5.8
            s.copyOpacity = ramp(t, 0.1, 0.6) * (1 - ramp(t, 6.6, 7))
            s.panelOpacity = ramp(t, 1.5, 1.6) * (1 - ramp(t, 5.8, 5.95))
            let since = t - 1.5
            s.snapshot = since < 0.13 ? Sample.with(Snapshot.empty, refinement: 0)
                : Sample.with(Sample.busy, refinement: 0.1 + 0.9 * ramp(since, 0, 2), provisional: since < 0.5)
            if since > 2.2 { s.snapshot.refinement = 1 }
        case ..<13:
            s.dark = true
            s.headline = "Plain names for cryptic services."
            s.text = "Tap ⇧ for the top three, and for what usually keeps them busy."
            s.snapshot = Sample.services
            s.expanded = t >= 9
            s.keys = ["⇧"]
            s.pressed = t >= 8.9 && t < 9.15
            s.panelScale = 1.25
            s.copyOpacity = ramp(t, 7, 7.4) * (1 - ramp(t, 12.6, 13))
            s.panelOpacity = ramp(t, 7.1, 7.3) * (1 - ramp(t, 12.7, 13))
        case ..<16:
            s.headline = "Finds the app that’s stuck."
            s.text = "And tells you how long it has been stuck."
            s.keys = []
            s.snapshot = Sample.calm
            var app = Sample.stuck[0]
            app.seconds = 20 + (t - 13).rounded(.down)
            s.stuck = [app]
            s.copyOpacity = ramp(t, 13, 13.4) * (1 - ramp(t, 15.6, 16))
            s.panelOpacity = ramp(t, 13.1, 13.3) * (1 - ramp(t, 15.7, 16))
        default:
            s.headline = "Stormglass"
            s.text = "Free. For Macs with Apple silicon and macOS 26 or later."
            s.keys = []
            s.snapshot = Sample.calm
            s.copyOpacity = ramp(t, 16, 16.5)
            s.panelOpacity = ramp(t, 16.1, 16.5)
        }
        autoreleasepool { save(s, String(format: "%@/%04d.png", dir, frame), scale: 4 / 3) }
    }
}

let arguments = CommandLine.arguments
guard arguments.count == 3, ["stills", "video"].contains(arguments[1]) else {
    print("Usage: StormglassPromo stills|video <folder>")
    exit(64)
}
MainActor.assumeIsolated {
    try! FileManager.default.createDirectory(atPath: arguments[2], withIntermediateDirectories: true)
    if arguments[1] == "stills" { stills(arguments[2]) } else { video(arguments[2]) }
}
