import AppKit
import HiddenBarCore

@objc private protocol MenuBarAssertion {
    @objc(activateWithConfiguration:completionHandler:)
    func activate(with configuration: AnyObject, completionHandler: @escaping @Sendable (NSError?) -> Void)
    func invalidate()
}

/// Demande à macOS 27 de retirer lui-même les icônes des apps choisies. Rien ne déborde,
/// donc macOS n'affiche pas son bouton « « ».
///
/// API privée (MenuBarClientCore) : tout est vérifié à l'exécution, et `isAvailable` vaut
/// `false` si Apple la change. macOS lève la restriction dès que HiddenBar se ferme.
@MainActor
final class SystemHider {
    private static let configurationInit = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")

    private let assertionClass: NSObject.Type?
    private let configurationClass: NSObject.Type?
    private var active: (assertion: MenuBarAssertion, allowed: [String])?
    private var pending: MenuBarAssertion?

    init() {
        let path = "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore"
        guard #available(macOS 27, *), dlopen(path, RTLD_NOW) != nil,
              let assertion = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
              let configuration = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              assertion.instancesRespond(to: #selector(MenuBarAssertion.activate(with:completionHandler:))),
              assertion.instancesRespond(to: #selector(MenuBarAssertion.invalidate)),
              configuration.instancesRespond(to: Self.configurationInit)
        else {
            assertionClass = nil
            configurationClass = nil
            return
        }
        assertionClass = assertion
        configurationClass = configuration
    }

    var isAvailable: Bool { assertionClass != nil }

    /// `completion` reçoit `false` si macOS refuse ; elle n'est pas appelée si la demande
    /// a été remplacée ou annulée entre-temps.
    func hide(_ hidden: Set<String>, completion: @escaping @MainActor (Bool) -> Void) {
        let allowed = AllowList.bundleIDs(
            running: NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier),
            hidden: hidden, own: Bundle.main.bundleIdentifier ?? ""
        )
        if pending == nil, active?.allowed == allowed { return completion(true) }
        pending?.invalidate()
        pending = nil
        guard let assertionClass, let configuration = makeConfiguration(allowed: allowed) else { return completion(false) }

        let assertion = unsafeBitCast(assertionClass.init(), to: MenuBarAssertion.self)
        pending = assertion
        assertion.activate(with: configuration) { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.pending === assertion else { return }
                self.pending = nil
                if let error {
                    NSLog("HiddenBar: macOS refused to hide icons: \(error)")
                    assertion.invalidate()
                    completion(false)
                } else {
                    // L'ancienne n'est levée qu'une fois la nouvelle en place : pas de clignotement.
                    self.active?.assertion.invalidate()
                    self.active = (assertion, allowed)
                    completion(true)
                }
            }
        }
    }

    func showAll() {
        pending?.invalidate()
        pending = nil
        active?.assertion.invalidate()
        active = nil
    }

    private func makeConfiguration(allowed: [String]) -> AnyObject? {
        // Tous les éléments système (horloge, Wi-Fi, batterie…) restent autorisés.
        let systemItems = (0..<256).map { NSNumber(value: $0) } as NSArray
        // `alloc` rend un objet que `init` consomme ; `init` en rend un qui nous appartient.
        let allocated = (configurationClass as AnyObject?)?.perform(NSSelectorFromString("alloc"))?.takeUnretainedValue()
        return allocated?.perform(Self.configurationInit, with: systemItems, with: allowed as NSArray)?.takeRetainedValue()
    }
}
