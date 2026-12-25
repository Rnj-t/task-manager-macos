/// Une fenêtre décrite par son app, à relier à celle que liste macOS.
public struct Candidate: Equatable, Sendable {
    /// Le même que dans la liste de macOS. Absent si macOS ne sait pas le donner.
    public var identifiant: UInt32?
    public var titre: String?
    public var cadre: Cadre?

    public init(identifiant: UInt32? = nil, titre: String?, cadre: Cadre?) {
        self.identifiant = identifiant
        self.titre = titre
        self.cadre = cadre
    }
}

public enum Correspondance {
    /// Indice de la candidate qui désigne `fenetre`, ou nil si le doute subsiste.
    /// Mieux vaut activer seulement l'app que d'agir sur la mauvaise fenêtre.
    /// `strict` : une fenêtre qui a changé de titre n'est plus reconnue à sa seule place. Pour ce qui ne s'annule pas.
    public static func trouver(_ fenetre: Fenetre, parmi candidates: [Candidate], strict: Bool = false) -> Int? {
        var possibles = Array(candidates.indices)
        if let voulu = fenetre.identifiant ?? fenetre.reference {
            if let i = possibles.first(where: { candidates[$0].identifiant == voulu }) { return i }
            // Un autre identifiant, c'est une autre fenêtre, même au même endroit.
            possibles.removeAll { candidates[$0].identifiant != nil }
        }
        let titre = fenetre.titre.flatMap { $0.isEmpty ? nil : $0 }
        let memeCadre = possibles.filter { candidates[$0].cadre?.proche(de: fenetre.cadre) ?? false }

        if let titre {
            let exactes = memeCadre.filter { candidates[$0].titre == titre }
            if exactes.count == 1 { return exactes[0] }
            if exactes.count > 1 { return nil }
        }
        if memeCadre.count == 1, !strict || titre == nil || (candidates[memeCadre[0]].titre ?? "").isEmpty { return memeCadre[0] }
        if let titre {
            let memeTitre = possibles.filter { candidates[$0].titre == titre }
            if memeTitre.count == 1 { return memeTitre[0] }
        }
        return nil
    }
}
