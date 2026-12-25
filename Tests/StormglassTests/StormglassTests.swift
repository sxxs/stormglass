import Carbon.HIToolbox
import Foundation
import Testing
@testable import Stormglass

struct TriggerMachineTests {
    @Test func tapLatchesAndSecondTapCloses() {
        var m = TriggerMachine()
        #expect(m.handle(.press(expanded: false, at: 10)) == .show(expanded: false))
        #expect(m.handle(.release(at: 10.29)) == nil)
        #expect(m.state == .latched(expanded: false))
        #expect(m.handle(.press(expanded: false, at: 12)) == .hide)
        #expect(m.handle(.release(at: 12.1)) == nil)
        #expect(m.state == .hidden)
    }

    @Test func holdPeeks() {
        var m = TriggerMachine()
        _ = m.handle(.press(expanded: true, at: 10))
        #expect(m.state == .held(since: 10, expanded: true))
        #expect(m.handle(.release(at: 10.31)) == .hide)
        #expect(m.state == .hidden)
    }

    @Test func thresholdCountsAsHold() {
        var m = TriggerMachine()
        _ = m.handle(.press(expanded: false, at: 0))
        #expect(m.handle(.release(at: TriggerMachine.holdThreshold)) == .hide)
    }

    @Test func otherVariantSwitchesInsteadOfClosing() {
        var m = TriggerMachine()
        _ = m.handle(.show(expanded: false))
        #expect(m.handle(.press(expanded: true, at: 5)) == .show(expanded: true))
        #expect(m.handle(.release(at: 9)) == nil)
        #expect(m.state == .latched(expanded: true))
        #expect(m.handle(.press(expanded: true, at: 10)) == .hide)
    }

    @Test func plainShortcutClosesTheTopThree() {
        for event in [TriggerMachine.Event.press(expanded: false, at: 5), .toggle(expanded: false)] {
            var m = TriggerMachine()
            _ = m.handle(.show(expanded: false))
            #expect(m.handle(.switchView) == .show(expanded: true))
            #expect(m.handle(event) == .hide)
        }
    }

    @Test func lostReleaseIsClosedByNextPress() {
        var m = TriggerMachine()
        _ = m.handle(.press(expanded: false, at: 0))
        #expect(m.handle(.press(expanded: false, at: 8)) == .hide)
        #expect(m.handle(.release(at: 8.1)) == nil)
        #expect(m.state == .hidden)
    }

    @Test func otherVariantDuringHoldKeepsPeeking() {
        var m = TriggerMachine()
        _ = m.handle(.press(expanded: false, at: 0))
        #expect(m.handle(.press(expanded: true, at: 1)) == .show(expanded: true))
        #expect(m.state == .held(since: 0, expanded: true))
        #expect(m.handle(.release(at: 1.2)) == .hide)
        #expect(m.handle(.release(at: 1.3)) == nil)
    }

    @Test func dismissDuringHoldIgnoresTheLateRelease() {
        var m = TriggerMachine()
        _ = m.handle(.press(expanded: false, at: 0))
        #expect(m.handle(.dismiss) == .hide)
        #expect(m.handle(.release(at: 0.1)) == nil)
        #expect(m.state == .hidden)
        #expect(m.handle(.dismiss) == nil)
    }

    @Test func toggle() {
        var m = TriggerMachine()
        #expect(m.handle(.toggle(expanded: false)) == .show(expanded: false))
        #expect(m.handle(.toggle(expanded: false)) == .hide)
    }
}

struct PracticeTests {
    private func run(_ events: [TriggerMachine.Event]) -> Practice {
        var machine = TriggerMachine(), practice = Practice()
        for event in events {
            let old = machine.state
            _ = machine.handle(event)
            practice.observe(event, from: old, to: machine.state)
        }
        return practice
    }

    @Test func countsWhatTheMachineMadeOfIt() {
        #expect(run([.press(expanded: false, at: 0)]).done.isEmpty)
        #expect(run([.press(expanded: false, at: 0), .release(at: 1)]).done == [.hold])
        #expect(run([.press(expanded: false, at: 0), .release(at: 0.1)]).done == [.tap])
        #expect(run([.press(expanded: false, at: 0), .release(at: 0.1), .switchView]).done == [.tap, .topThree])
        #expect(run([.show(expanded: false), .dismiss]).done.isEmpty)
        #expect(run([.show(expanded: true), .switchView]).done.isEmpty)
    }

    @Test func leadsThroughTheSteps() {
        #expect(Practice().next == .hold)
        #expect(run([.press(expanded: false, at: 0), .release(at: 0.1)]).next == .hold)
        #expect(run([.press(expanded: false, at: 0), .release(at: 1), .press(expanded: true, at: 2), .release(at: 2.1)]).next == nil)
    }
}

struct CommandTests {
    @Test(arguments: [
        ("stormglass://show", Command.show(expanded: false)), ("stormglass://show?top=3", .show(expanded: true)),
        ("STORMGLASS://Toggle", .toggle(expanded: false)), ("stormglass://hide", .hide), ("stormglass://settings", .settings),
        ("stormglass://pin?top=3", .pin(expanded: true)),
    ])
    func parses(_ text: String, _ command: Command) throws {
        #expect(Command(url: try #require(URL(string: text))) == command)
    }

    @Test(arguments: ["stormglass://", "stormglass://kill", "http://show", "stormglass:show"])
    func rejects(_ text: String) throws {
        #expect(Command(url: try #require(URL(string: text))) == nil)
    }
}

struct PlacementTests {
    let frame = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let visible = CGRect(x: 0, y: 70, width: 1512, height: 879)

    @Test func centredBelowTheTop() {
        let o = Placement.origin(for: CGSize(width: 400, height: 260), frame: frame, visible: visible)
        #expect(o.x == 556)
        #expect(abs((982 - o.y - 260) / 982 - 0.22) < 0.001)
    }

    @Test func staysOnScreenWhenTall() {
        let size = CGSize(width: 400, height: 760)
        let o = Placement.origin(for: size, frame: frame, visible: visible)
        #expect(visible.contains(CGRect(origin: o, size: size)))
    }

    @Test func secondScreenWithNegativeOrigin() {
        let second = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        let size = CGSize(width: 400, height: 260)
        let o = Placement.origin(for: size, frame: second, visible: second)
        #expect(o.x == -1160)
        #expect(second.contains(CGRect(origin: o, size: size)))
    }

    @Test func welcomeWindowLeavesThePanelFree() {
        let panel = CGSize(width: 440, height: 370), size = CGSize(width: 420, height: 560)
        let place = CGRect(origin: Placement.beside(panel, size: size, frame: frame, visible: visible), size: size)
        #expect(visible.contains(place))
        #expect(!place.intersects(CGRect(origin: Placement.home(for: panel, frame: frame), size: panel)))
        let narrow = CGRect(x: 0, y: 0, width: 1024, height: 768)
        #expect(narrow.contains(CGRect(origin: Placement.beside(panel, size: size, frame: narrow, visible: narrow), size: size)))
    }

    @Test func tooTallKeepsTheTop() {
        let o = Placement.origin(for: CGSize(width: 400, height: 2000), frame: frame, visible: visible)
        #expect(o.y + 2000 <= visible.maxY)
    }
}

@MainActor
struct ShortcutTests {
    private func shortcut(_ key: Int, _ mods: Int) -> Shortcut { Shortcut(keyCode: UInt32(key), modifiers: UInt32(mods)) }

    @Test func needsAModifierUnlessFunctionKey() {
        #expect(shortcut(kVK_F6, controlKey).check == .ok)
        #expect(shortcut(kVK_ANSI_A, controlKey).check == .ok)
        for mods in [0, shiftKey, cmdKey] {
            guard case .rejected = shortcut(kVK_ANSI_A, mods).check else { Issue.record("accepted \(mods)"); continue }
        }
        for mods in [optionKey, cmdKey | shiftKey] {
            guard case .warning = shortcut(kVK_ANSI_A, mods).check else { Issue.record("no warning for \(mods)"); continue }
        }
    }

    @Test func onlyAnInstalledCopyOpensAtLogin() {
        #expect(LoginItem.isInstalled("/Applications/Stormglass.app"))
        #expect(!LoginItem.isInstalled("/private/var/folders/x/AppTranslocation/y/d/Stormglass.app"))
        #expect(!LoginItem.isInstalled(NSHomeDirectory() + "/Downloads/Stormglass.app"))
    }

    @Test func shiftVariant() {
        #expect(shortcut(kVK_ANSI_M, controlKey).withShift == shortcut(kVK_ANSI_M, controlKey | shiftKey))
        #expect(shortcut(kVK_ANSI_M, controlKey | shiftKey).withShift == nil)
    }

    private func layout(_ name: String) throws -> Data {
        let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(name)"] as CFDictionary
        let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource]
        return try #require(KeyNames.layoutData(list?.first))
    }

    @Test func namesFollowTheLayout() throws {
        let german = try layout("German"), french = try layout("French"), us = try layout("US")
        #expect(KeyNames.name(UInt32(kVK_ANSI_Y), layout: us) == "Y")
        #expect(KeyNames.name(UInt32(kVK_ANSI_Y), layout: german) == "Z")
        #expect(KeyNames.name(UInt32(kVK_ANSI_Minus), layout: german) == "ß")
        #expect(KeyNames.name(UInt32(kVK_ANSI_Semicolon), layout: french) == "M")
        #expect(KeyNames.name(UInt32(kVK_Space), layout: us) == "Space")
    }

    @Test func preferencesSurviveAndRejectGarbage() throws {
        // Always the same name: macOS keeps an empty file for each.
        let suite = "stormglass.tests.preferences"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = Preferences(defaults: defaults)
        #expect(first.shortcut == .standard)
        #expect(first.autoCloseSeconds == 20)
        #expect(!first.escCloses)
        first.shortcut = shortcut(10, controlKey)
        first.autoCloseSeconds = 5
        #expect(first.panelOffset == .zero)
        first.panelOffset = CGVector(dx: -30, dy: 12)
        let second = Preferences(defaults: defaults)
        #expect(second.shortcut == shortcut(10, controlKey))
        #expect(second.autoCloseSeconds == 5)
        #expect(second.panelOffset == CGVector(dx: -30, dy: 12))
        defaults.set(-4, forKey: "shortcutKeyCode")
        defaults.set(-1, forKey: "autoCloseSeconds")
        defaults.set(Double.infinity, forKey: "panelOffsetX")
        let third = Preferences(defaults: defaults)
        #expect(third.shortcut == .standard)
        #expect(third.autoCloseSeconds == 20)
        #expect(third.panelOffset == .zero)
    }

    @Test func versionIsReadFromTheDiskEachTime() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).app")
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: app) }
        #expect(Version(bundle: app) == nil)
        for build in ["7", "8"] {
            let info = ["CFBundleShortVersionString": "1.2", "CFBundleVersion": build]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
            #expect(Version(bundle: app) == Version(info: info))
            #expect(Version(bundle: app)?.label == "1.2 (\(build))")
        }
    }
}
