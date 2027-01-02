/// Coins emboîtés : l'écart reste le même sur les bords et dans l'angle quand le rayon extérieur vaut le rayon intérieur plus la marge.
/// Les rayons se déduisent ici, aux mesures du design : changer une marge ne casse pas l'accord.
public enum Coins {
    /// Rayon de la surface qui entoure un élément.
    public static func autour(_ rayon: Double, marge: Double) -> Double { rayon + marge }
    /// Rayon de l'élément posé dans une surface.
    public static func dans(_ rayon: Double, marge: Double) -> Double { max(rayon - marge, 0) }

    /// Panneau, autour de ses cartes.
    public static let carte = 18.0
    public static let panneau = autour(carte, marge: Disposition.bord)

    /// Vignette récente, et la sélection qui en déborde.
    public static let vignette = 12.0
    public static let debordRecente = 7.0
    public static let selectionRecente = autour(vignette, marge: debordRecente)

    /// Carte du sélecteur, autour de sa vignette.
    public static let margeCarteSelecteur = 8.0
    public static let carteSelecteur = autour(vignette, marge: margeCarteSelecteur)

    /// Bulles ouvertes à côté du panneau : même marge sur les quatre bords.
    public static let margeBulle = 18.0
    public static let interrupteur = 13.0
    public static let bulleTeinte = autour(interrupteur, marge: margeBulle)
    public static let tuile = 14.0
    public static let bulleRangement = autour(tuile, marge: margeBulle)

    /// Réglette, et le fond de l'app active.
    public static let reglette = 16.0
    public static let margeReglette = 2.0
    public static let appActive = dans(reglette, marge: margeReglette)

    /// Message en bas de l'écran, autour de son bouton de 36 de haut.
    public static let message = autour(36 / 2, marge: 8)
}
