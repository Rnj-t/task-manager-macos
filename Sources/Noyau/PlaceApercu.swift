/// Place l'aperçu d'une fenêtre à côté du panneau, sans le faire sortir de l'écran.
public enum PlaceApercu {
    public static let marge = 16.0

    /// Position de départ sur un axe. Une fenêtre qui se trouve ailleurs, sur un autre écran, est ramenée sur celui-ci.
    public static func ramener(_ debut: Double, taille: Double, ecran: Double) -> Double {
        guard debut + taille <= 0 || debut >= ecran else { return debut }
        return max(marge, min(debut, ecran - marge - taille))
    }

    /// `limite` : bord du panneau, marge comprise. La fenêtre s'en écarte tant qu'elle tient dans l'écran.
    /// Trop large, elle passe en partie sous le panneau.
    public static func abscisse(_ x: Double, largeur: Double, panneau: Bord, limite: Double, ecran: Double) -> Double {
        switch panneau {
        case .gauche: return x + max(0, min(limite - x, ecran - marge - x - largeur))
        case .droite: return x + min(0, max(marge - x, limite - x - largeur))
        }
    }
}
