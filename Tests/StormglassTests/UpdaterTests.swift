import Foundation
import Testing
@testable import Stormglass

struct UpdaterTests {
    private func release(_ version: String) -> Release { Release(version: version, notes: []) }

    @Test func comparesVersionsAsNumbers() {
        #expect(release("1.0.1").isNewer(than: "1.0"))
        #expect(release("1.10").isNewer(than: "1.9"))
        #expect(!release("1.1").isNewer(than: "1.1"))
        #expect(!release("1.0.9").isNewer(than: "1.1"))
    }

    @Test func onlyDigitsAndDotsBecomePartOfTheAddress() {
        for good in ["1", "1.1", "12.0.3"] { #expect(release(good).isPlausible) }
        for bad in ["", ".", "1.", "1..2", "../1", "1.0/x", "1.0-beta", "1 0", "١.٢", String(repeating: "1", count: 21)] {
            #expect(!release(bad).isPlausible)
        }
    }

    @Test func waitsAWeekAndADayAfterAFailure() {
        let last = Date(timeIntervalSince1970: 0), day: TimeInterval = 86400
        #expect(Updater.nextCheck(last: last, lastFailure: nil) == last + 7 * day)
        #expect(Updater.nextCheck(last: last, lastFailure: last + 7 * day) == last + 8 * day)
        #expect(Updater.nextCheck(last: last, lastFailure: last + day) == last + 7 * day)
    }

    @Test func acceptsNoAppOfSomebodyElse() throws {
        #expect(!Updater.isGenuine(URL(fileURLWithPath: "/System/Applications/Calculator.app")))
        #expect(!Updater.isGenuine(FileManager.default.temporaryDirectory.appendingPathComponent("missing.app")))
    }

    @MainActor @Test func seesThatAProcessIsGone() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        #expect(AppDelegate.isAlive(child.processIdentifier))
        child.terminate()
        child.waitUntilExit()
        #expect(!AppDelegate.isAlive(child.processIdentifier))
    }

    @MainActor @Test func firstCheckIsAWeekAwayAndCanBeTurnedOff() throws {
        // Always the same name: macOS keeps an empty file for each.
        let suite = "stormglass.tests.updater"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults), now = Date()
        #expect(preferences.checksForUpdates)
        preferences.checksForUpdates = false
        let updater = Updater(preferences: preferences)
        updater.schedule(now: now)
        #expect(preferences.lastUpdateCheck == nil)
        preferences.checksForUpdates = true
        updater.schedule(now: now)
        #expect(preferences.lastUpdateCheck == now)
        #expect(Preferences(defaults: defaults).checksForUpdates)
        // A clock that was wrong must not put off the check for years.
        preferences.lastUpdateCheck = now + 1e9
        updater.schedule(now: now)
        #expect(preferences.lastUpdateCheck == now)
        preferences.checksForUpdates = false
        updater.schedule(now: now)
    }
}
