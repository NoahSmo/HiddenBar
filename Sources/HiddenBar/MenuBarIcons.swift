import AppKit
import ApplicationServices
import HiddenBarCore

/// Position des icônes des autres apps. macOS ne la donne qu'avec l'autorisation Accessibilité.
enum MenuBarIcons {
    static var canRead: Bool { AXIsProcessTrusted() }

    /// Ouvre la demande d'autorisation de macOS.
    static func requestAccess() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Apps (bundle ID) dont les icônes sont à gauche du séparateur.
    /// Hors du thread principal : une app bloquée peut mettre du temps à répondre.
    static func apps(leftOf separatorMaxX: CGFloat) async -> Set<String> {
        let own = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> (id: String, pid: pid_t)? in
            guard let id = app.bundleIdentifier, app.processIdentifier != own,
                  app.activationPolicy != .prohibited else { return nil }
            return (id, app.processIdentifier)
        }
        return await Task.detached(priority: .userInitiated) {
            var positions: [String: [CGFloat]] = [:]
            for app in apps { positions[app.id, default: []] += iconPositions(pid: app.pid) }
            return AllowList.apps(leftOf: separatorMaxX, iconPositions: positions)
        }.value
    }

    /// Bord droit (x) de chaque icône de l'app dans la barre des menus.
    static func iconPositions(pid: pid_t) -> [CGFloat] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let bar = attribute("AXExtrasMenuBar", of: app), CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let items = attribute(kAXChildrenAttribute, of: bar as! AXUIElement) as? [AXUIElement]
        else { return [] }
        return items.compactMap { item in
            var origin = CGPoint.zero
            var size = CGSize.zero
            guard let position = attribute(kAXPositionAttribute, of: item), CFGetTypeID(position) == AXValueGetTypeID(),
                  let extent = attribute(kAXSizeAttribute, of: item), CFGetTypeID(extent) == AXValueGetTypeID(),
                  AXValueGetValue(position as! AXValue, .cgPoint, &origin),
                  AXValueGetValue(extent as! AXValue, .cgSize, &size)
            else { return nil }
            return origin.x + size.width
        }
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
