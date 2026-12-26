import Foundation

public struct Cadre: Equatable, Sendable {
    public var x, y, largeur, hauteur: Double

    public init(x: Double, y: Double, largeur: Double, hauteur: Double) {
        self.x = x
        self.y = y
        self.largeur = largeur
        self.hauteur = hauteur
    }

    /// Partie commune avec un autre cadre. Vide, elle a une taille nulle.
    public func commun(avec autre: Cadre) -> Cadre {
        let gauche = max(x, autre.x), haut = max(y, autre.y)
        return Cadre(x: gauche, y: haut, largeur: max(min(x + largeur, autre.x + autre.largeur) - gauche, 0),
                     hauteur: max(min(y + hauteur, autre.y + autre.hauteur) - haut, 0))
    }

    public func contient(x px: Double, y py: Double) -> Bool { px >= x && px < x + largeur && py >= y && py < y + hauteur }

    func proche(de autre: Cadre, tolerance: Double = 2) -> Bool {
        abs(x - autre.x) <= tolerance && abs(y - autre.y) <= tolerance
            && abs(largeur - autre.largeur) <= tolerance && abs(hauteur - autre.hauteur) <= tolerance
    }
}

public struct Fenetre: Equatable, Sendable {
    /// Identifiant donné par macOS. Absent pour une fenêtre réduite, connue seulement par son app.
    public var identifiant: UInt32?
    /// Identifiant d'une fenêtre réduite, donné par son app. Il sert à la retrouver, pas à la montrer.
    public var reference: UInt32?
    /// Distingue deux fenêtres réduites de même titre, quand leur app ne donne pas d'identifiant.
    public private(set) var rang = 0
    public var pid: Int32
    public var app: String
    public var titre: String?
    public var cadre: Cadre
    public var reduite: Bool
    /// Bureau ou écran où se trouve la fenêtre. Absent si elle est sous les yeux.
    public var lieu: String?
    /// Elle est sur un bureau qui n'est pas affiché en ce moment.
    public var autreBureau = false
    /// Son app est masquée (⌘H) : toutes ses fenêtres ont quitté l'écran, et la rejoindre les fait revenir.
    public var masquee = false
    /// Elle n'est pas à l'écran, même si son bureau est affiché.
    public var rentree: Bool { reduite || masquee }

    public init(identifiant: UInt32?, pid: Int32, app: String, titre: String?, cadre: Cadre, reduite: Bool = false,
                lieu: String? = nil) {
        self.identifiant = identifiant
        self.pid = pid
        self.app = app
        self.titre = titre
        self.cadre = cadre
        self.reduite = reduite
        self.lieu = lieu
    }

    /// Désigne la fenêtre dans les listes : jamais deux fois la même clé.
    public var cle: String {
        if let identifiant { return "f\(identifiant)" }
        if let reference { return "m\(reference)" }
        return "r\(pid)-\(rang)-\(titre ?? "")"
    }

    /// Numérote les fenêtres que rien d'autre ne distingue.
    public static func distinguer(_ fenetres: [Fenetre]) -> [Fenetre] {
        var vues: [String: Int] = [:]
        return fenetres.map { f in
            var f = f
            f.rang = 0
            let cle = f.cle
            f.rang = vues[cle, default: 0]
            vues[cle] = f.rang + 1
            return f
        }
    }

    /// Le lieu, assez court pour une ligne : « Écran Retina intégré » devient « Retina intégré ».
    public var lieuCourt: String? {
        guard let lieu, !autreBureau, lieu.hasPrefix("Écran "), lieu.split(separator: " ").count > 2 else { return lieu }
        let reste = lieu.dropFirst("Écran ".count)
        return reste.prefix(1).uppercased() + reste.dropFirst()
    }

    public var libelle: String {
        guard let titre, !titre.isEmpty else { return app }
        return titre
    }
}

public enum Tri {
    /// Écarte les menus, ombres, bulles et autres surfaces qui ne sont pas de vraies fenêtres.
    public static func estUneVraieFenetre(couche: Int, opacite: Double, cadre: Cadre) -> Bool {
        couche == 0 && opacite > 0.01 && cadre.largeur >= 100 && cadre.hauteur >= 60
    }
}
