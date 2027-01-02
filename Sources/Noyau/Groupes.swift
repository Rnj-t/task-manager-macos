public struct Groupe: Equatable, Sendable {
    public var pid: Int32
    public var fenetres: [Fenetre]
}

/// Place disponible à l'écran, aux mesures du design : celle de l'écran divisée par l'agrandissement choisi.
public struct Place: Equatable, Sendable {
    public var largeur: Double
    public var hauteur: Double

    public init(largeur: Double, hauteur: Double) {
        self.largeur = largeur
        self.hauteur = hauteur
    }

    /// Un écran 4K reste large même agrandi : les aperçus et les titres en profitent.
    public var estLarge: Bool { largeur >= 1500 && hauteur >= 700 }
}

/// Ce qui change dans le panneau selon la place et le nombre de fenêtres.
public struct MesuresPanneau: Equatable, Sendable {
    public var largeur: Double
    public var hauteurLigne: Double
    /// Entre le bord d'une carte et ses lignes.
    public var marge: Double
    public var ecartCartes: Double
    public var vignetteRecente: Double
    public var avecRecentes: Bool
    /// Sans aperçus, le bas du panneau propose de les activer.
    public var avecApercus: Bool

    /// Titre « Récentes », vignettes et leurs noms, puis titre de la liste.
    public var recentes: Double { avecRecentes ? 28 + carteRecente + 24 + 28 : 0 }
    public var carteRecente: Double { vignetteRecente + 28 }
    /// Un titre peut prendre deux lignes quand la place le permet.
    public var titreSurDeuxLignes: Bool { hauteurLigne >= 64 }
    /// Ligne fixe sous la liste, même quand elle défile.
    public var pied: Double { avecApercus ? 0 : 44 }
}

/// Place de chaque carte et de chaque ligne, depuis le haut de la liste.
public struct PlanListe: Equatable, Sendable {
    public struct Carte: Equatable, Sendable {
        public var y: Double
        public var hauteur: Double
        /// L'icône et le nom de l'app ne sont en tête que s'il y a plusieurs fenêtres à regrouper.
        public var avecEntete: Bool
        public var lignes: [Double]

        /// Un filet entre deux fenêtres de la même app : ni sous l'en-tête, ni en bas de la carte.
        public var filets: [Double] { Array(lignes.dropFirst()) }
    }

    public var cartes: [Carte] = []
    public var hauteur = 0.0
}

/// Carte du sélecteur : une vignette, le titre, puis l'app.
public struct MesuresCarte: Equatable, Sendable {
    public var largeur: Double
    public var hauteurVignette: Double

    public var vignette: Double { largeur - 2 * Coins.margeCarteSelecteur }
    public var hauteur: Double { hauteurVignette + 62 }
}

/// Contenu et dimensions du panneau et du sélecteur, aux mesures du design.
public enum Disposition {
    /// Marge du panneau, champ de recherche et espace qui le suit.
    public static let bord = 18.0
    public static let recherche = 42.0
    public static let entete = bord + recherche + 20
    /// Choix du bureau, et le même espace dessous qu'après la recherche.
    public static let bureaux = 54.0
    public static let enteteCarte = 26.0
    public static let listeVide = 42.0

    /// La largeur ne dépend que de l'écran : ouvrir une fenêtre ne la change pas.
    public static func largeur(dans place: Place) -> Double { place.estLarge ? 460 : 420 }

    /// Moins il y a de fenêtres, plus les lignes sont hautes, sans jamais passer sous 60.
    /// Quand la hauteur manque, les récentes s'effacent : elles répètent la liste. Ensuite, la liste défile.
    public static func mesurer(_ groupes: [Groupe], avecRecentes: Bool, avecBureaux: Bool, avecApercus: Bool, dans place: Place) -> MesuresPanneau {
        func mesures(_ ligne: Double, _ marge: Double, _ ecart: Double, _ vignette: Double, _ recentes: Bool) -> MesuresPanneau {
            MesuresPanneau(largeur: largeur(dans: place), hauteurLigne: ligne, marge: marge, ecartCartes: ecart,
                           vignetteRecente: vignette, avecRecentes: recentes, avecApercus: avecApercus)
        }
        func amples(_ recentes: Bool) -> [MesuresPanneau] {
            let standard = mesures(60, 6, 10, 64, recentes)
            return avecApercus ? [mesures(76, 8, 12, 80, recentes), mesures(68, 8, 12, 76, recentes), standard] : [standard]
        }
        let essais = (avecRecentes ? amples(true) : []) + amples(false)
        return essais.first { hauteurVoulue(groupes, $0, avecBureaux: avecBureaux) <= place.hauteur } ?? essais[essais.count - 1]
    }

    /// Un groupe par app. L'ordre suit les numéros, pour que rien ne bouge d'une ouverture à l'autre.
    public static func grouper(_ fenetres: [Fenetre], numero: (Fenetre) -> Int?) -> [Groupe] {
        var groupes: [Groupe] = []
        for (_, f) in fenetres.enumerated().sorted(by: {
            (numero($0.element) ?? .max, $0.offset) < (numero($1.element) ?? .max, $1.offset)
        }) {
            if let i = groupes.firstIndex(where: { $0.pid == f.pid }) {
                groupes[i].fenetres.append(f)
            } else {
                groupes.append(Groupe(pid: f.pid, fenetres: [f]))
            }
        }
        return groupes
    }

    /// Les trois dernières fenêtres utilisées, sans celle qui est déjà devant.
    public static func recentes(_ fenetres: [Fenetre]) -> [Fenetre] {
        Array(fenetres.dropFirst().filter { !$0.rentree }.prefix(3))
    }

    public static func planifier(_ groupes: [Groupe], _ m: MesuresPanneau) -> PlanListe {
        var plan = PlanListe()
        var y = 0.0
        for groupe in groupes {
            let avecEntete = groupe.fenetres.count > 1
            let haut = y + m.marge + (avecEntete ? enteteCarte : 0)
            let lignes = groupe.fenetres.indices.map { haut + Double($0) * m.hauteurLigne }
            let bas = haut + Double(lignes.count) * m.hauteurLigne + m.marge
            plan.cartes.append(.init(y: y, hauteur: bas - y, avecEntete: avecEntete, lignes: lignes))
            plan.hauteur = bas
            y = bas + m.ecartCartes
        }
        if groupes.isEmpty { plan.hauteur = listeVide }
        return plan
    }

    /// Tout ce qui précède les cartes.
    private static func haut(_ m: MesuresPanneau, avecBureaux: Bool) -> Double { entete + (avecBureaux ? bureaux : 0) + m.recentes }

    private static func hauteurVoulue(_ groupes: [Groupe], _ m: MesuresPanneau, avecBureaux: Bool) -> Double {
        haut(m, avecBureaux: avecBureaux) + planifier(groupes, m).hauteur + max(m.pied, bord)
    }

    /// Une liste qui défile est coupée au milieu d'une ligne : on voit qu'il y a une suite.
    public static func hauteurPanneau(_ groupes: [Groupe], _ m: MesuresPanneau, avecBureaux: Bool = false, dans place: Place) -> Double {
        let voulue = hauteurVoulue(groupes, m, avecBureaux: avecBureaux)
        guard voulue > place.hauteur else { return voulue }
        let debut = haut(m, avecBureaux: avecBureaux) + m.pied
        let coupes = planifier(groupes, m).cartes.flatMap(\.lignes).map { debut + $0 + m.hauteurLigne * 0.8 }
        return coupes.last { $0 <= place.hauteur } ?? place.hauteur
    }

    /// La plus grande carte qui garde cinq colonnes sans couvrir tout l'écran.
    public static func carte(nombre: Int, dans place: Place) -> MesuresCarte {
        for (largeur, vignette) in [(300.0, 184.0), (264, 160), (224, 132)] {
            let carte = MesuresCarte(largeur: largeur, hauteurVignette: vignette)
            let pleine = grille(nombre: max(nombre, 5), carte: carte, largeurMaximale: .infinity)
            if pleine.largeur <= place.largeur * 0.9, pleine.hauteur <= place.hauteur { return carte }
        }
        return MesuresCarte(largeur: 192, hauteurVignette: 112)
    }

    public static let margeGrille = 32.0
    public static let hautGrille = 74.0
    public static let ecartColonnes = 16.0
    public static let ecartRangees = 18.0

    /// Cinq colonnes au plus, moins si la largeur manque.
    public static func grille(nombre: Int, carte: MesuresCarte, largeurMaximale: Double) -> (colonnes: Int, largeur: Double, hauteur: Double) {
        let pas = carte.largeur + ecartColonnes
        let colonnes = Int(max(1, min(5, (largeurMaximale - 2 * margeGrille + ecartColonnes) / pas)))
        let largeur = max(Double(min(max(nombre, 3), colonnes)) * pas - ecartColonnes + 2 * margeGrille, 640)
        let rangees = Double((max(nombre, 1) + colonnes - 1) / colonnes)
        return (colonnes, largeur, hautGrille + rangees * (carte.hauteur + ecartRangees) - ecartRangees + 66)
    }
}
