import Foundation
import Observation
import ServiceManagement

/// Open at login. The system keeps the state; it is read whenever the settings window comes to the front.
@MainActor @Observable
final class LoginItem {
    private(set) var isOn = false
    private(set) var needsApproval = false
    private(set) var error: String?
    /// A copy opened from Downloads may run from a temporary place, which macOS could not find again at login.
    let isInstalled = LoginItem.isInstalled(Bundle.main.bundlePath)

    nonisolated static func isInstalled(_ path: String) -> Bool {
        path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/")
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    func set(_ on: Bool) {
        error = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
