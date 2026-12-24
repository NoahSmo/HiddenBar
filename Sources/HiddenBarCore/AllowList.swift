import CoreGraphics

public enum AllowList {
    /// macOS 27 cache toute app absente de la liste : on autorise donc tout ce qui
    /// tourne, sauf les apps choisies. Notre propre chevron reste toujours visible.
    public static func bundleIDs(running: [String], hidden: Set<String>, own: String) -> [String] {
        Set(running).subtracting(hidden).union([own]).sorted()
    }

    /// macOS cache toutes les icônes d'une app à la fois : si l'une d'elles est à droite
    /// du séparateur, l'app reste affichée.
    ///
    /// On compare les bords droits : quand la barre est pleine, macOS empile les icônes
    /// qui débordent (séparateur compris) en les alignant à droite. Elles comptent comme
    /// étant à gauche, puisqu'elles sont déjà hors de la barre.
    public static func apps(leftOf separatorMaxX: CGFloat, iconPositions: [String: [CGFloat]]) -> Set<String> {
        Set(iconPositions.filter { !$0.value.isEmpty && $0.value.allSatisfy { $0 <= separatorMaxX + 0.5 } }.keys)
    }
}
