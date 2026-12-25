import AppKit
import Observation
import Security

/// What the website says about the newest version. It cannot name an address: the app builds that itself.
struct Release: Codable, Equatable, Sendable {
    var version: String
    var notes: [String]

    /// Digits and dots only, as it becomes part of a URL.
    var isPlausible: Bool {
        version.count <= 20 && version.split(separator: ".", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }
    }

    func isNewer(than other: String) -> Bool { version.compare(other, options: .numeric) == .orderedDescending }
}

/// Asks the website for a newer version, at most every seven days, and installs it once the user has agreed.
@MainActor @Observable
final class Updater {
    enum State: Equatable {
        case idle, checking, upToDate
        case available(Release)
        case installing(Release)
        case failed(String)
    }

    struct Failure: Error { var message: String }

    nonisolated static let interval: TimeInterval = 7 * 24 * 3600
    /// After a failure in the background, such as no connection.
    nonisolated static let retry: TimeInterval = 24 * 3600
    static let page = URL(string: "https://getstormglass.com/")!

    private(set) var state = State.idle
    /// Called for a new version found in the background, or on demand.
    @ObservationIgnored var onAvailable: ((_ byHand: Bool) -> Void)?
    @ObservationIgnored var relaunch: (() -> Void)?

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let site: URL
    @ObservationIgnored private let app: URL
    @ObservationIgnored private let running: String
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastFailure: Date?

    init(preferences: Preferences, site: URL = page, app: URL = Bundle.main.bundleURL, running: String = Version.running.marketing) {
        self.preferences = preferences
        self.site = site
        self.app = app
        self.running = running
    }

    // MARK: When

    nonisolated static func nextCheck(last: Date, lastFailure: Date?) -> Date {
        let due = last.addingTimeInterval(interval)
        return lastFailure.map { max(due, $0.addingTimeInterval(retry)) } ?? due
    }

    /// Also after waking up and whenever the setting changes. The first check comes a week after the first start.
    func schedule(now: Date = Date()) {
        timer?.invalidate()
        timer = nil
        guard preferences.checksForUpdates else { return }
        // A date in the future comes from a clock that was wrong.
        if preferences.lastUpdateCheck.map({ $0 > now }) ?? true { preferences.lastUpdateCheck = now }
        let due = Self.nextCheck(last: preferences.lastUpdateCheck ?? now, lastFailure: lastFailure)
        let new = Timer(fire: max(due, now.addingTimeInterval(10)), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.check(byHand: false) } }
        }
        new.tolerance = 60
        RunLoop.main.add(new, forMode: .common)
        timer = new
    }

    // MARK: Check

    func check(byHand: Bool) async {
        switch state {
        case .checking, .installing: return
        default: state = .checking
        }
        do {
            let release = try await newest()
            preferences.lastUpdateCheck = Date()
            lastFailure = nil
            if release.isNewer(than: running) {
                state = .available(release)
                onAvailable?(byHand)
            } else {
                state = .upToDate
            }
        } catch {
            lastFailure = Date()
            // Nobody asked, so nobody needs to hear about it.
            state = byHand ? .failed("The website could not be reached. Try again later.") : .idle
        }
        schedule()
    }

    private func newest() async throws -> Release {
        let (data, response) = try await Self.session.data(for: request("latest.json"))
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 100_000 else { throw Failure(message: "No answer") }
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard release.isPlausible else { throw Failure(message: "No version") }
        return release
    }

    private func request(_ path: String) -> URLRequest {
        var request = URLRequest(url: site.appendingPathComponent(path), cachePolicy: .reloadIgnoringLocalCacheData)
        // The default would tell the versions of the app and of macOS.
        request.setValue("Stormglass", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// No cookies, nothing kept on disk.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    // MARK: Install

    /// Only after the user has agreed.
    func install() async {
        guard case let .available(release) = state else { return }
        state = .installing(release)
        do {
            guard FileManager.default.isWritableFile(atPath: app.path),
                  FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
                throw Failure(message: "Stormglass cannot replace itself at its present place. Move it to the Applications folder, or download the new version by hand.")
            }
            let (zip, response) = try await Self.session.download(for: request("Stormglass-\(release.version).zip"))
            defer { try? FileManager.default.removeItem(at: zip) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(message: "The new version could not be downloaded.") }
            let target = app
            try await Task.detached { try Self.replace(target, from: zip, version: release.version) }.value
            state = .idle
            relaunch?()
        } catch {
            state = .failed((error as? Failure)?.message ?? "The new version could not be installed.")
        }
    }

    nonisolated private static func replace(_ app: URL, from zip: URL, version: String) throws {
        let files = FileManager.default
        // On the volume of the app, so that the exchange at the end is a rename.
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: folder) }
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, folder.path]
        ditto.standardError = FileHandle.nullDevice
        try ditto.run()
        ditto.waitUntilExit()
        let new = folder.appendingPathComponent("Stormglass.app")
        guard ditto.terminationStatus == 0, isGenuine(new) else {
            throw Failure(message: "The download is damaged or not from the maker of Stormglass. Nothing was changed.")
        }
        // An old version with its old faults is genuine, too.
        guard Version(bundle: new)?.marketing == version else {
            throw Failure(message: "The website offers another version than it announced. Nothing was changed.")
        }
        _ = try files.replaceItemAt(app, withItemAt: new)
    }

    /// Signed with the maker's Developer ID and notarized by Apple. This, not the connection, is what makes an update safe.
    nonisolated static func isGenuine(_ bundle: URL) -> Bool {
        let rule = """
        anchor apple generic and identifier "de.dominikherrmann.stormglass" \
        and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13] \
        and certificate leaf[subject.OU] = "JRWV6YXJM6" and notarized
        """
        var code: SecStaticCode?, requirement: SecRequirement?
        guard (try? bundle.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
              SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess, let requirement else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }
}
