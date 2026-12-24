/// Places proposées pour une fenêtre. Les cadres ont leur origine en haut à gauche, comme les fenêtres de macOS.
public enum Rangement: String, CaseIterable, Sendable {
    case gauche, droite, remplir, centrer

    public static let marge = 8.0

    public var nom: String {
        switch self {
        case .gauche: "À gauche"
        case .droite: "À droite"
        case .remplir: "Remplir"
        case .centrer: "Centrer"
        }
    }

    public var resultat: String {
        switch self {
        case .gauche: "rangée à gauche"
        case .droite: "rangée à droite"
        case .remplir: "agrandie"
        case .centrer: "centrée"
        }
    }

    /// `zone` : partie de l'écran sans la barre des menus ni le Dock.
    public func cadre(dans zone: Cadre) -> Cadre {
        let m = Self.marge
        let hauteur = zone.hauteur - 2 * m
        let moitie = ((zone.largeur - 3 * m) / 2).rounded(.down)
        switch self {
        case .gauche: return Cadre(x: zone.x + m, y: zone.y + m, largeur: moitie, hauteur: hauteur)
        case .droite: return Cadre(x: zone.x + zone.largeur - m - moitie, y: zone.y + m, largeur: moitie, hauteur: hauteur)
        case .remplir: return Cadre(x: zone.x + m, y: zone.y + m, largeur: zone.largeur - 2 * m, hauteur: hauteur)
        case .centrer:
            let l = min(760, zone.largeur - 2 * m), h = min(600, hauteur)
            return Cadre(x: (zone.x + (zone.largeur - l) / 2).rounded(), y: (zone.y + (zone.hauteur - h) / 2).rounded(),
                         largeur: l, hauteur: h)
        }
    }
}
