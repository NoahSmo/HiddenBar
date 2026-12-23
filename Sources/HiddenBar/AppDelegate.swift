import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar = StatusBarController()
    }

    /// Relancer l'app (Finder, Spotlight) déplie tout : issue de secours
    /// si le chevron est introuvable.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBar?.expand()
        return false
    }

    /// hiddenbar://toggle, show, hide, settings : pour Raccourcis, Raycast, scripts…
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            switch url.host {
            case "toggle": statusBar?.toggle()
            case "show": statusBar?.expand()
            case "hide": statusBar?.collapse()
            case "settings": statusBar?.showSettings()
            default: break
            }
        }
    }
}
