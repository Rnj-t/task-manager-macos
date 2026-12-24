import Foundation

public struct Cadre: Equatable, Sendable {
    public var x, y, largeur, hauteur: Double

    public init(x: Double, y: Double, largeur: Double, hauteur: Double) {
        self.x = x
        self.y = y
        self.largeur = largeur
        self.hauteur = hauteur
    }

    func proche(de autre: Cadre, tolerance: Double = 2) -> Bool {
        abs(x - autre.x) <= tolerance && abs(y - autre.y) <= tolerance
            && abs(largeur - autre.largeur) <= tolerance && abs(hauteur - autre.hauteur) <= tolerance
    }
}

public struct Fenetre: Equatable, Sendable {
    /// Identifiant donné par macOS. Absent pour une fenêtre réduite, connue seulement par son app.
    public var identifiant: UInt32?
    public var pid: Int32
    public var app: String
    public var titre: String?
    public var cadre: Cadre
    public var reduite: Bool
    /// Bureau ou écran où se trouve la fenêtre. Absent si elle est sous les yeux.
    public var lieu: String?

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
