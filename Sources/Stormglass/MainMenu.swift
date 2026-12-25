import AppKit

/// An agent shows no menu bar, but its windows still need ⌘W and ⌘Q.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Quit Stormglass", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let main = NSMenu()
        for menu in [app, window] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
