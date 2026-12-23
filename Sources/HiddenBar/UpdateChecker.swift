import AppKit
import HiddenBarCore

/// Compare la version installée à la dernière release GitHub.
/// Ne télécharge rien : indique seulement qu'une mise à jour existe
/// et ouvre la page de la release (`brew upgrade` ou zip).
@MainActor
final class UpdateChecker {
    private enum Key {
        static let lastCheck = "lastUpdateCheck"
        static let version = "latestReleaseVersion"
        static let page = "latestReleasePage"
    }

    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/NoahSmo/HiddenBar/releases/latest")!
    private static let checkInterval: TimeInterval = 24 * 3600

    private let defaults = UserDefaults.standard
    private var timer: Timer?

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// Dernière release plus récente que l'app installée, sinon `nil`.
    /// Relue depuis les réglages : un relancement ne fait pas oublier la mise à jour.
    var availableUpdate: Release? {
        guard let version = defaults.string(forKey: Key.version),
              let page = defaults.string(forKey: Key.page),
              Release.isVersion(version, newerThan: currentVersion)
        else { return nil }
        return Release(version: version, page: page)
    }

    /// Vérifie au plus une fois par jour, même si l'app tourne pendant des semaines.
    func startAutomaticChecks() {
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        timer?.tolerance = 600
    }

    private func checkIfDue() {
        if let last = defaults.object(forKey: Key.lastCheck) as? Date,
           Date().timeIntervalSince(last) < Self.checkInterval { return }
        Task { await check() }
    }

    /// Vérification immédiate. Renvoie `false` en cas d'erreur.
    @discardableResult
    func check() async -> Bool {
        var request = URLRequest(url: Self.latestReleaseAPI, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let release = Release(json: data)
        else { return false }
        defaults.set(Date(), forKey: Key.lastCheck)
        defaults.set(release.version, forKey: Key.version)
        defaults.set(release.url.absoluteString, forKey: Key.page)
        return true
    }

    func openReleasePage() {
        guard let update = availableUpdate else { return }
        NSWorkspace.shared.open(update.url)
    }
}
