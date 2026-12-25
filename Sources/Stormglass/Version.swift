import Foundation

/// What the Info.plist of a copy of the app says about its version.
struct Version: Equatable {
    var marketing: String
    var build: String

    var label: String { "\(marketing) (\(build))" }

    init(info: [String: Any]) {
        marketing = info["CFBundleShortVersionString"] as? String ?? "?"
        build = info["CFBundleVersion"] as? String ?? "?"
    }

    static let running = Version(info: Bundle.main.infoDictionary ?? [:])

    /// Read from the disk, as Bundle would remember an older copy at the same place.
    init?(bundle: URL) {
        guard let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")) as? [String: Any] else { return nil }
        self.init(info: info)
    }
}
