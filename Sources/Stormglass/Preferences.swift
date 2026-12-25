import Foundation
import Observation

@MainActor @Observable
final class Preferences {
    static let autoCloseChoices = [5, 10, 20, 30, 60]

    private enum Key {
        static let keyCode = "shortcutKeyCode", modifiers = "shortcutModifiers"
        static let escCloses = "escCloses", autoClose = "autoCloseSeconds", welcomed = "welcomed"
        static let checksForUpdates = "checksForUpdates", lastUpdateCheck = "lastUpdateCheck"
        static let offsetX = "panelOffsetX", offsetY = "panelOffsetY"
    }

    private let defaults: UserDefaults

    var shortcut: Shortcut {
        didSet {
            defaults.set(Int(shortcut.keyCode), forKey: Key.keyCode)
            defaults.set(Int(shortcut.modifiers), forKey: Key.modifiers)
        }
    }
    var escCloses: Bool { didSet { defaults.set(escCloses, forKey: Key.escCloses) } }
    var autoCloseSeconds: Int { didSet { defaults.set(autoCloseSeconds, forKey: Key.autoClose) } }
    /// How far the user has dragged the panel from its usual place.
    var panelOffset: CGVector {
        didSet {
            defaults.set(panelOffset.dx, forKey: Key.offsetX)
            defaults.set(panelOffset.dy, forKey: Key.offsetY)
        }
    }
    var checksForUpdates: Bool { didSet { defaults.set(checksForUpdates, forKey: Key.checksForUpdates) } }
    var lastUpdateCheck: Date? { didSet { defaults.set(lastUpdateCheck, forKey: Key.lastUpdateCheck) } }
    var welcomed: Bool { didSet { defaults.set(welcomed, forKey: Key.welcomed) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let code = defaults.integer(forKey: Key.keyCode), modifiers = defaults.integer(forKey: Key.modifiers)
        // Without the check, a missing value would read as 0, which is the A key.
        if defaults.object(forKey: Key.keyCode) != nil, (0..<128).contains(code), modifiers >= 0 {
            shortcut = Shortcut(keyCode: UInt32(code), modifiers: UInt32(truncatingIfNeeded: modifiers))
        } else {
            shortcut = .standard
        }
        escCloses = defaults.bool(forKey: Key.escCloses)
        let seconds = defaults.integer(forKey: Key.autoClose)
        autoCloseSeconds = Self.autoCloseChoices.contains(seconds) ? seconds : 20
        let dx = defaults.double(forKey: Key.offsetX), dy = defaults.double(forKey: Key.offsetY)
        panelOffset = dx.isFinite && dy.isFinite ? CGVector(dx: dx, dy: dy) : .zero
        checksForUpdates = defaults.object(forKey: Key.checksForUpdates) as? Bool ?? true
        lastUpdateCheck = defaults.object(forKey: Key.lastUpdateCheck) as? Date
        welcomed = defaults.bool(forKey: Key.welcomed)
    }
}
