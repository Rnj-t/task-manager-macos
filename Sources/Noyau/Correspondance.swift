/// Une fenêtre décrite par son app, à relier à celle que liste macOS.
public struct Candidate: Equatable, Sendable {
    public var titre: String?
    public var cadre: Cadre?

    public init(titre: String?, cadre: Cadre?) {
        self.titre = titre
        self.cadre = cadre
    }
}

public enum Correspondance {
    /// Indice de la candidate qui désigne `fenetre`, ou nil si le doute subsiste.
    /// Mieux vaut activer seulement l'app que d'agir sur la mauvaise fenêtre.
    public static func trouver(_ fenetre: Fenetre, parmi candidates: [Candidate]) -> Int? {
        let titre = fenetre.titre.flatMap { $0.isEmpty ? nil : $0 }
        let memeCadre = candidates.indices.filter { candidates[$0].cadre?.proche(de: fenetre.cadre) ?? false }

        if let titre {
            let exactes = memeCadre.filter { candidates[$0].titre == titre }
            if exactes.count == 1 { return exactes[0] }
            if exactes.count > 1 { return nil }
        }
        if memeCadre.count == 1 { return memeCadre[0] }
        if let titre {
            let memeTitre = candidates.indices.filter { candidates[$0].titre == titre }
            if memeTitre.count == 1 { return memeTitre[0] }
        }
        return nil
    }
}
