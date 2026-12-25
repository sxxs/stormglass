import Foundation

/// stormglass://show, stormglass://toggle, stormglass://pin, stormglass://settings and stormglass://hide, for LaunchBar, Hammerspoon, scripts.
/// `?top=3` opens the view with three processes per row.
enum Command: Equatable {
    case show(expanded: Bool)
    case toggle(expanded: Bool)
    /// Opens the panel to stay, or lets it go again.
    case pin(expanded: Bool)
    case settings
    case hide

    init?(url: URL) {
        guard url.scheme?.lowercased() == "stormglass",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let expanded = parts.queryItems?.contains { $0.name == "top" && $0.value == "3" } ?? false
        switch parts.host?.lowercased() {
        case "show": self = .show(expanded: expanded)
        case "toggle": self = .toggle(expanded: expanded)
        case "pin": self = .pin(expanded: expanded)
        case "settings": self = .settings
        case "hide": self = .hide
        default: return nil
        }
    }

    var event: TriggerMachine.Event {
        switch self {
        case let .show(expanded), let .pin(expanded): .show(expanded: expanded)
        case let .toggle(expanded): .toggle(expanded: expanded)
        case .hide, .settings: .dismiss
        }
    }
}
