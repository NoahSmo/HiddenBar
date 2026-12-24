import AppKit
import ServiceManagement

/// Réglages de l'utilisateur, enregistrés dans UserDefaults.
@MainActor
final class Settings: ObservableObject {
    private enum Key {
        static let autoHideDelay = "autoHideDelay"
        static let hideAtLaunch = "hideAtLaunch"
        static let shortcutEnabled = "shortcutEnabled"
    }

    private let defaults = UserDefaults.standard

    /// Secondes avant de recacher les icônes ; 0 = jamais.
    @Published var autoHideDelay: Int {
        didSet { defaults.set(autoHideDelay, forKey: Key.autoHideDelay) }
    }
    @Published var hideAtLaunch: Bool {
        didSet { defaults.set(hideAtLaunch, forKey: Key.hideAtLaunch) }
    }
    @Published var shortcutEnabled: Bool {
        didSet { defaults.set(shortcutEnabled, forKey: Key.shortcutEnabled) }
    }
    /// Autorisation Accessibilité, nécessaire pour cacher sans le bouton « « » (macOS 27).
    @Published var canReadIcons = MenuBarIcons.canRead
    /// Le raccourci est activé mais une autre app l'utilise déjà.
    @Published var shortcutUnavailable = false
    @Published private(set) var loginStatus = SMAppService.mainApp.status

    init() {
        defaults.register(defaults: [Key.hideAtLaunch: true])
        autoHideDelay = defaults.integer(forKey: Key.autoHideDelay)
        hideAtLaunch = defaults.bool(forKey: Key.hideAtLaunch)
        shortcutEnabled = defaults.bool(forKey: Key.shortcutEnabled)
    }

    var launchAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    /// L'utilisateur a pu changer ce réglage dans Réglages Système.
    func refreshLoginStatus() {
        loginStatus = SMAppService.mainApp.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("HiddenBar: launch at login error: \(error)")
        }
        refreshLoginStatus()
        if enabled, loginStatus == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
