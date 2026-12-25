import AppKit
import CSampler
import StormglassModel

/// Asks the window server which apps have stopped answering, the same question Activity Monitor asks.
public enum StuckApps {
    /// Many apps stall for a moment. macOS itself waits 15 seconds before it calls one unresponsive.
    static let patience = 5.0
    private static let queue = DispatchQueue(label: "stormglass.stuck", qos: .userInitiated)

    /// Longest first. Off the main thread, as the first call of a process takes a few frames.
    @MainActor
    public static func find(_ done: @escaping @MainActor @Sendable ([StuckApp]) -> Void) {
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> (Int32, String)? in
            // One background XPC service of macOS is flagged for ever.
            guard app.activationPolicy != .prohibited, app.bundleURL?.pathExtension != "xpc",
                  app.processIdentifier > 0, app.processIdentifier != getpid() else { return nil }
            return (app.processIdentifier, app.localizedName ?? "Unknown app")
        }
        queue.async {
            let stuck = apps.compactMap { pid, name -> StuckApp? in
                var seconds = 0.0
                return judge(ls_app_hang(pid, &seconds), seconds).map {
                    StuckApp(id: pid, name: DisplayName.clean(name), seconds: seconds, isConfirmed: $0)
                }
            }.sorted { ($0.isConfirmed ? 1 : 0, $0.seconds) > ($1.isConfirmed ? 1 : 0, $1.seconds) }
            DispatchQueue.main.async { done(stuck) }
        }
    }

    /// nil: fine. Otherwise whether macOS has given the app up.
    static func judge(_ state: ls_hang, _ seconds: Double) -> Bool? {
        switch state {
        case LS_HANG_NOT_RESPONDING: true
        case LS_HANG_WAITING where seconds >= patience: false
        default: nil
        }
    }
}
