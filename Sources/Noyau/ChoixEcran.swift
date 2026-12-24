/// Un écran, vu par le choix de la place du panneau. Le premier de la liste est l'écran principal.
public struct Moniteur: Equatable, Sendable {
    public var identifiant: String
    public var cadre: Cadre
    /// Côté occupé par le Dock.
    public var dock: Bord?

    public init(identifiant: String, cadre: Cadre, dock: Bord? = nil) {
        self.identifiant = identifiant
        self.cadre = cadre
        self.dock = dock
    }
}

/// Décide sur quel écran et de quel côté ranger le panneau.
public enum ChoixEcran {
    /// L'écran qui montre la plus grande part d'une fenêtre. Aucun si elle est hors de tous.
    public static func principal(de fenetre: Cadre, parmi ecrans: [Cadre]) -> Int? {
        let parts = ecrans.map { e in
            let c = fenetre.commun(avec: e)
            return c.largeur * c.hauteur
        }
        return parts.indices.filter { parts[$0] > 0 }.max { parts[$0] < parts[$1] }
    }

    public struct Place: Equatable, Sendable {
        public var indice: Int
        public var bord: Bord

        public init(indice: Int, bord: Bord) {
            self.indice = indice
            self.bord = bord
        }
    }

    /// Un bord extérieur arrête le pointeur. Un bord intérieur touche un autre écran.
    public static func estExterieur(_ bord: Bord, _ i: Int, _ moniteurs: [Moniteur]) -> Bool {
        let c = moniteurs[i].cadre
        let x = bord == .gauche ? c.x - 1 : c.x + c.largeur + 1
        return !moniteurs.indices.contains { j in
            let a = moniteurs[j].cadre
            return j != i && a.x <= x && x <= a.x + a.largeur && a.y < c.y + c.hauteur && c.y < a.y + a.hauteur
        }
    }

    /// `choisi` : écran demandé. Il garde le côté voulu, même contre un autre écran. S'il est débranché, ou sans choix,
    /// le panneau prend un bord extérieur, de préférence du côté voulu.
    /// `gaucheOccupee` : Stage Manager y range ses vignettes.
    public static func place(_ moniteurs: [Moniteur], choisi: String?, voulu: Bord, gaucheOccupee: Bool) -> Place? {
        let autre: Bord = voulu == .gauche ? .droite : .gauche
        func libre(_ bord: Bord, _ i: Int) -> Bool { moniteurs[i].dock != bord && !(bord == .gauche && gaucheOccupee) }

        if let choisi, let i = moniteurs.firstIndex(where: { $0.identifiant == choisi }) {
            return Place(indice: i, bord: libre(voulu, i) || !libre(autre, i) ? voulu : autre)
        }
        let ordre = moniteurs.indices.filter { estExterieur(voulu, $0, moniteurs) } + Array(moniteurs.indices)
        for i in ordre {
            let possibles = [voulu, autre].filter { estExterieur($0, i, moniteurs) }
            if let bord = possibles.first(where: { libre($0, i) }) ?? possibles.first { return Place(indice: i, bord: bord) }
        }
        return nil
    }
}
