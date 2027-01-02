import AppKit
import Noyau

/// Ce qui reste visible au bord de l'écran quand le panneau est fermé.
enum Reglette: String, CaseIterable {
    case efface, toujours, bord, cachee

    /// Le panneau est rangé hors de l'écran et sort au simple survol.
    var auSurvol: Bool { self == .bord || self == .cachee }
}

/// Façon de montrer la fenêtre survolée ou choisie, dans le panneau et dans ⌥Tab.
enum StyleSelection: String, CaseIterable {
    /// Un contour de lumière, comme le bord du panneau.
    case reflet
    /// Aucun contour : les autres fenêtres s'estompent.
    case miseAuPoint
    /// Un trait fin, bleu en mode clair.
    case contour
}

/// Réglages enregistrés sur ce Mac. Chaque changement prévient le reste de l'app.
final class Preferences {
    static let partagees = Preferences()
    static let changement = Notification.Name("local.task-manager.preferences")
    static let teintes: [(code: String, nom: String)] = [
        ("", "Neutre"), ("1668D9", "Bleu"), ("6B4FD0", "Violet"), ("B92F66", "Rose"), ("935700", "Ambre"), ("1E7A4C", "Vert"),
    ]

    private let magasin: UserDefaults

    init(magasin: UserDefaults = .standard) {
        self.magasin = magasin
        magasin.register(defaults: [
            "cote": Bord.gauche.rawValue, "poussee": 1, "reglette": Reglette.bord.rawValue, "confirmer": true,
            "sobre": false, "taille": 100, "teinteAuto": true, "force": 60, "couleur": "", "fondUni": false, "majAuto": true,
            "curseur": SuiviCurseur.autreEcran.rawValue, "selection": StyleSelection.reflet.rawValue,
        ])
    }

    private func ecrire(_ valeur: Any, _ cle: String) {
        magasin.set(valeur, forKey: cle)
        NotificationCenter.default.post(name: Self.changement, object: self, userInfo: ["cle": cle])
    }

    /// Seule l'intensité du verre a changé : le curseur l'envoie à chaque cran, et rien n'est à reconstruire.
    static func intensiteSeule(_ notification: Notification) -> Bool { notification.userInfo?["cle"] as? String == "force" }

    var cote: Bord {
        get { Bord(rawValue: magasin.string(forKey: "cote") ?? "") ?? .gauche }
        set { ecrire(newValue.rawValue, "cote") }
    }

    /// Identifiant de l'écran choisi, vide pour laisser l'app suivre le pointeur.
    var ecran: String { magasin.string(forKey: "ecran") ?? "" }

    /// Gardé pour nommer l'écran quand il est débranché.
    var nomEcran: String { magasin.string(forKey: "nomEcran") ?? "" }

    func choisirEcran(_ identifiant: String, nom: String) {
        magasin.set(nom, forKey: "nomEcran")
        ecrire(identifiant, "ecran")
    }

    /// 0 légère, 1 moyenne, 2 ferme.
    var poussee: Int {
        get { min(max(magasin.integer(forKey: "poussee"), 0), 2) }
        set { ecrire(newValue, "poussee") }
    }

    var dureePoussee: Double { [0.08, 0.18, 0.35][poussee] }

    var reglette: Reglette {
        get { Reglette(rawValue: magasin.string(forKey: "reglette") ?? "") ?? .bord }
        set { ecrire(newValue.rawValue, "reglette") }
    }

    var confirmerFermeture: Bool {
        get { magasin.bool(forKey: "confirmer") }
        set { ecrire(newValue, "confirmer") }
    }

    var suiviCurseur: SuiviCurseur {
        get { SuiviCurseur(rawValue: magasin.string(forKey: "curseur") ?? "") ?? .autreEcran }
        set { ecrire(newValue.rawValue, "curseur") }
    }

    var styleSelection: StyleSelection {
        get { StyleSelection(rawValue: magasin.string(forKey: "selection") ?? "") ?? .reflet }
        set { ecrire(newValue.rawValue, "selection") }
    }

    var majAuto: Bool {
        get { magasin.bool(forKey: "majAuto") }
        set { ecrire(newValue, "majAuto") }
    }

    var animationsSobres: Bool {
        get { magasin.bool(forKey: "sobre") }
        set { ecrire(newValue, "sobre") }
    }

    /// Animations réduites, par choix ici ou dans les réglages de macOS.
    var sansMouvement: Bool { animationsSobres || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var appsIgnorees: Set<String> {
        get { Set(magasin.stringArray(forKey: "ignorees") ?? []) }
        set { ecrire(newValue.sorted(), "ignorees") }
    }

    /// Taille de l'affichage, en pourcentage, quand elle est la même partout.
    var taille: Int {
        get { Taille.proche(magasin.integer(forKey: "taille")) }
        set { ecrire(newValue, "taille") }
    }

    var tailleParEcran: Bool {
        get { magasin.bool(forKey: "tailleParEcran") }
        set { ecrire(newValue, "tailleParEcran") }
    }

    /// Taille sur un écran. Tant qu'il n'a pas la sienne, il garde la taille commune.
    func taille(sur ecran: NSScreen?) -> Int {
        guard tailleParEcran, let ecran, let valeur = magasin.dictionary(forKey: "tailles")?[Ecrans.identifiant(ecran)] as? Int else { return taille }
        return Taille.proche(valeur)
    }

    func choisirTaille(_ valeur: Int, sur identifiant: String) {
        var tailles = magasin.dictionary(forKey: "tailles") ?? [:]
        tailles[identifiant] = valeur
        ecrire(tailles, "tailles")
    }

    /// Agrandissement des surfaces de l'app sur cet écran.
    func echelle(sur ecran: NSScreen?) -> CGFloat { CGFloat(taille(sur: ecran)) / 100 }

    var teinteAuto: Bool {
        get { magasin.bool(forKey: "teinteAuto") }
        set { ecrire(newValue, "teinteAuto") }
    }

    /// Un fond uni remplace le verre, blanc en mode clair et noir en mode sombre : macOS n'a plus ni flou ni reflets à calculer.
    var fondUni: Bool {
        get { magasin.bool(forKey: "fondUni") }
        set { ecrire(newValue, "fondUni") }
    }

    /// 0 : verre clair, 100 : verre presque plein.
    var force: Int {
        get { min(max(magasin.integer(forKey: "force"), 0), 100) }
        set {
            // Un glissement repasse souvent par la même valeur.
            guard newValue != force else { return }
            ecrire(newValue, "force")
        }
    }

    var couleur: String {
        get { magasin.string(forKey: "couleur") ?? "" }
        set { ecrire(newValue, "couleur") }
    }
}
