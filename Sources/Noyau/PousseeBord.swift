public enum Bord: String, Sendable {
    case gauche, droite
}

/// Reconnaît une poussée volontaire : le pointeur est au bord et la souris continue vers l'extérieur.
public struct PousseeBord: Sendable {
    public var dureeMinimale: Double
    public var pauseMaximale: Double
    private var debut: Double?
    private var dernier: Double?
    private var declenchee = false

    public init(dureeMinimale: Double = 0.18, pauseMaximale: Double = 0.15) {
        self.dureeMinimale = dureeMinimale
        self.pauseMaximale = pauseMaximale
    }

    /// Renvoie true une seule fois par poussée. `deltaX` est négatif vers la gauche.
    public mutating func mouvement(auBord: Bool, deltaX: Double, bord: Bord, instant: Double) -> Bool {
        let versExterieur = bord == .gauche ? deltaX < 0 : deltaX > 0
        guard auBord else {
            reinitialiser()
            return false
        }
        guard versExterieur else {
            // Un mouvement purement vertical n'annule pas la poussée, un retour vers l'intérieur si.
            if deltaX != 0 { reinitialiser() }
            return false
        }
        if let dernier, instant - dernier > pauseMaximale { reinitialiser() }
        let depart = debut ?? instant
        debut = depart
        dernier = instant
        guard !declenchee, instant - depart >= dureeMinimale else { return false }
        declenchee = true
        return true
    }

    public mutating func reinitialiser() {
        debut = nil
        dernier = nil
        declenchee = false
    }
}
