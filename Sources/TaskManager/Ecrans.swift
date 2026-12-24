import AppKit
import Noyau

/// Relie le choix enregistré aux écrans branchés.
enum Ecrans {
    /// Identifiant qui reste le même quand l'écran est débranché puis rebranché.
    static func identifiant(_ ecran: NSScreen) -> String {
        guard let numero = ecran.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return ecran.localizedName }
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(numero)?.takeRetainedValue() else { return String(numero) }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// Écran choisi dans les réglages, s'il est branché.
    static var choisi: NSScreen? {
        let voulu = Preferences.partagees.ecran
        return voulu.isEmpty ? nil : NSScreen.screens.first { identifiant($0) == voulu }
    }

    /// Écran qui montre la plus grande part de la fenêtre.
    static func principal(de f: Fenetre) -> NSScreen? {
        let ecrans = NSScreen.screens
        return ChoixEcran.principal(de: f.cadre, parmi: ecrans.map { Cadre(appKit: $0.frame) }).map { ecrans[$0] }
    }

    /// Place du panneau en hauteur. Il descend à côté du Dock s'il reste assez de largeur, sinon il s'arrête au-dessus.
    static func zonePanneau(_ ecran: NSScreen) -> NSRect {
        var zone = ecran.visibleFrame
        let dock = zone.minY - ecran.frame.minY
        // En dessous, c'est un Dock masqué ou placé sur un côté.
        guard dock > 20 else { return zone }
        let libre = (ecran.frame.width - largeurDock(epaisseur: dock)) / 2
        guard libre >= 500 * Preferences.partagees.echelle(sur: ecran) else { return zone }
        zone.size.height += dock
        zone.origin.y = ecran.frame.minY
        return zone
    }

    /// macOS ne donne pas la largeur du Dock : elle est estimée, plutôt trop large, d'après ce qu'il contient.
    private static func largeurDock(epaisseur: CGFloat) -> CGFloat {
        let reglages = UserDefaults(suiteName: "com.apple.dock")
        func nombre(_ cle: String) -> Int { reglages?.array(forKey: cle)?.count ?? 0 }
        let ouvertes = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.count
        // Le Finder, la corbeille et les séparateurs s'ajoutent à ce que l'on y range.
        let cases = nombre("persistent-apps") + nombre("persistent-others") + nombre("recent-apps") + ouvertes + 3
        return CGFloat(cases) * epaisseur
    }

    /// Écran où montrer le sélecteur et les messages.
    static var actif: NSScreen? { choisi ?? NSScreen.main ?? NSScreen.screens.first }

    /// Écran et côté du panneau au repos.
    static func place() -> (ecran: NSScreen, bord: Bord, exterieur: Bool)? {
        let ecrans = NSScreen.screens
        let moniteurs = ecrans.map { e in
            Moniteur(identifiant: identifiant(e), cadre: Cadre(x: e.frame.minX, y: e.frame.minY, largeur: e.frame.width, hauteur: e.frame.height),
                     dock: e.visibleFrame.minX - e.frame.minX > 20 ? .gauche : e.frame.maxX - e.visibleFrame.maxX > 20 ? .droite : nil)
        }
        let p = Preferences.partagees
        return ChoixEcran.place(moniteurs, choisi: p.ecran.isEmpty ? nil : p.ecran, voulu: p.cote, gaucheOccupee: Bureaux.stageManager)
            .map { (ecrans[$0.indice], $0.bord, ChoixEcran.estExterieur($0.bord, $0.indice, moniteurs)) }
    }

    /// Noms à proposer, numérotés quand deux écrans portent le même.
    static func noms() -> [(identifiant: String, nom: String)] {
        let ecrans = NSScreen.screens
        var vus: [String: Int] = [:]
        return ecrans.map { e in
            let nom = e.localizedName
            vus[nom, default: 0] += 1
            let plusieurs = ecrans.filter { $0.localizedName == nom }.count > 1
            return (identifiant(e), plusieurs ? "\(nom) (\(vus[nom] ?? 1))" : nom)
        }
    }
}
