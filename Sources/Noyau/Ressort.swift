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
    public static let selection = ReglageRessort(0.28, 0.14)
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
