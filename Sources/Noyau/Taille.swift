/// Taille de l'affichage choisie dans les réglages, en pourcentage de celle du design.
public enum Taille {
    public static let choix = [100, 125, 150, 175, 200]

    /// Valeur proposée la plus proche, pour un réglage venu d'ailleurs.
    public static func proche(_ valeur: Int) -> Int {
        choix.min { abs($0 - valeur) < abs($1 - valeur) } ?? 100
    }

    /// Agrandissement voulu, réduit si le contenu ne tient pas dans la place disponible. Jamais sous la taille du design.
    public static func limiter(_ voulue: Double, largeur: Double, hauteur: Double, dans place: (largeur: Double, hauteur: Double)) -> Double {
        guard largeur > 0, hauteur > 0 else { return voulue }
        return max(1, min(voulue, place.largeur / largeur, place.hauteur / hauteur))
    }
}
