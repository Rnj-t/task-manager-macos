import Foundation

/// Durée et rebond d'un ressort, comptés comme dans SwiftUI : `.spring(duration:bounce:)`.
public struct ReglageRessort: Equatable, Sendable {
    public let duree: Double
    public let rebond: Double

    public init(_ duree: Double, _ rebond: Double) {
        self.duree = duree
        self.rebond = rebond
    }

    public static let ouverture = ReglageRessort(0.42, 0.12)
    public static let repli = ReglageRessort(0.34, 0)
    public static let approche = ReglageRessort(0.25, 0.1)
    /// La sélection qui glisse, au clavier.
    public static let selection = ReglageRessort(0.15, 0)
    /// La sélection qui s'allume sur place, à la souris.
    public static let allumage = ReglageRessort(0.2, 0.2)
    public static let carte = ReglageRessort(0.45, 0.1)
    public static let vif = ReglageRessort(0.3, 0.22)
}

/// Valeur attirée par sa cible. Elle garde sa vitesse quand la cible change en route : le mouvement continue sans à-coup.
public struct Ressort: Equatable, Sendable {
    public var valeur: Double
    public var cible: Double
    public var vitesse = 0.0

    public init(_ valeur: Double) {
        self.valeur = valeur
        cible = valeur
    }

    public mutating func poser(_ v: Double) {
        valeur = v
        cible = v
        vitesse = 0
    }

    public mutating func avancer(_ secondes: Double, _ r: ReglageRessort) {
        let pulsation = 2 * Double.pi / r.duree
        let raideur = pulsation * pulsation, frottement = 2 * pulsation * (1 - r.rebond)
        // De petits pas gardent le calcul stable, même quand une image arrive en retard.
        var reste = secondes
        while reste > 0 {
            let pas = min(reste, 0.004)
            vitesse += (-raideur * (valeur - cible) - frottement * vitesse) * pas
            valeur += vitesse * pas
            reste -= pas
        }
    }

    public func estArrive(a tolerance: Double) -> Bool {
        abs(valeur - cible) < tolerance && abs(vitesse) < tolerance * 12
    }
}

/// Un mouvement de ressort calculé d'avance, de bout en bout. Le système peut alors le jouer seul, même quand l'app est occupée.
public struct Trajet: Equatable, Sendable {
    /// Entre deux positions. Le système complète pour les écrans plus rapides.
    public static let pas = 1.0 / 120

    public private(set) var valeurs: [Double] = []
    private var vitesses: [Double] = []

    public init(de depart: Double, a arrivee: Double, vitesse: Double = 0, _ reglage: ReglageRessort) {
        var ressort = Ressort(depart)
        ressort.cible = arrivee
        ressort.vitesse = vitesse
        let tolerance = max(abs(arrivee - depart) / 1000, 0.01)
        while !ressort.estArrive(a: tolerance), valeurs.count < 360 {
            valeurs.append(ressort.valeur)
            vitesses.append(ressort.vitesse)
            ressort.avancer(Self.pas, reglage)
        }
        valeurs.append(arrivee)
        vitesses.append(0)
    }

    public var duree: Double { Double(valeurs.count - 1) * Self.pas }

    /// Position et vitesse après ce temps, pour repartir de là si le mouvement change en route.
    public func etat(a secondes: Double) -> (valeur: Double, vitesse: Double) {
        let rang = min(max(secondes, 0) / Self.pas, Double(valeurs.count - 1))
        let i = Int(rang), j = min(i + 1, valeurs.count - 1), part = rang - Double(i)
        return (valeurs[i] + (valeurs[j] - valeurs[i]) * part, vitesses[i] + (vitesses[j] - vitesses[i]) * part)
    }
}
