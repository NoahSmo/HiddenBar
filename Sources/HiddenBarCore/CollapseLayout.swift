import CoreGraphics

/// Largeurs du séparateur.
///
/// Sur macOS 27, la barre des menus ne bouge pas du tout si un item est trop large,
/// et la limite dépend de l'écran (mesuré sur un écran de 1800 pt à encoche : 664 pt,
/// soit la place entre l'encoche et les items système). On propose donc plusieurs
/// largeurs ; l'app garde la première qui a réellement déplacé le séparateur.
public enum CollapseLayout {
    public static let expandedLength: CGFloat = 8

    /// Avant macOS 27, pas de limite : le séparateur déborde simplement.
    public static let legacyCollapsedLength: CGFloat = 10_000

    /// Padding ajouté par macOS 27 autour de chaque item (mesuré : 16 pt).
    static let itemPadding: CGFloat = 16

    /// Largeurs à essayer sur macOS 27, de la plus large à la plus étroite.
    /// - Parameters:
    ///   - separatorMaxX: bord droit du séparateur déplié.
    ///   - notchMaxX: bord droit de l'encoche, `nil` sans encoche.
    public static func collapsedLengths(
        screenWidth: CGFloat, separatorMaxX: CGFloat, notchMaxX: CGFloat?
    ) -> [CGFloat] {
        guard let notchMaxX else {
            // Au-delà de la moitié de l'écran, l'item est ignoré.
            return [0.5, 0.4, 0.3, 0.2].map { (screenWidth * $0).rounded(.down) - itemPadding - 8 }
        }
        // Il suffit de remplir la place jusqu'à l'encoche. La marge évite que des icônes
        // réapparaissent si un item à droite du séparateur disparaît.
        let needed = max(0, separatorMaxX - notchMaxX).rounded(.up)
        return [200, 100, 40, 0].map { max(40, needed + $0) }
    }
}
