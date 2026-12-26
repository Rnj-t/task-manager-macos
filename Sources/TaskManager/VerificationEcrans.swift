#if ESSAIS
import AppKit
import Noyau

/// Choix de l'écran, avec un second écran simulé à droite du premier. Réservé aux tests automatiques.
enum VerificationEcrans {
    static func lancer() -> Bool {
        guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true" else { return false }
        NSApp.finishLaunching()
        Verification.attendre(0.5)
        for e in NSScreen.screens { print("écran : \(e.localizedName) \(e.frame)") }
        guard NSScreen.screens.count == 2, let principal = NSScreen.screens.first, let second = NSScreen.screens.last else {
            print("✗ deux écrans attendus")
            return false
        }
        var echecs = 0
        func controler(_ nom: String, _ condition: @autoclosure () -> Bool) {
            let reussi = Verification.attendreQue(condition)
            print("\(reussi ? "✓" : "✗") \(nom)")
            if !reussi { echecs += 1 }
        }
        let prefs = Preferences.partagees
        let service = ServiceFenetres()
        let panneau = Panneau(service: service)
        panneau.installer()
        func choisir(_ e: NSScreen, _ cote: Bord, _ reglette: Reglette) {
            prefs.reglette = reglette
            prefs.cote = cote
            prefs.choisirEcran(Ecrans.identifiant(e), nom: e.localizedName)
            Verification.attendre(0.6)
        }
        /// Amène le pointeur au bord, comme à la main.
        func approcher(_ e: NSScreen, _ cote: Bord) {
            let y = principal.frame.maxY - e.visibleFrame.midY
            let bord = cote == .gauche ? e.frame.minX + 3 : e.frame.maxX - 3
            for i in stride(from: 8.0, through: 0, by: -1) {
                Verification.deplacerSouris(bord + (cote == .gauche ? 1 : -1) * i * 25, y)
                Verification.attendre(0.02)
            }
            Verification.attendrePanneau(panneau, ouvert: true)
            // Le temps que les aperçus de la liste arrivent.
            Verification.attendre(0.6)
        }
        func partir() {
            Verification.deplacerSouris(principal.frame.midX, 40)
            Verification.attendre(0.3)
            Verification.attendrePanneau(panneau, ouvert: false)
        }
        /// Aucune partie du panneau ne doit toucher l'autre écran, même transparente.
        func reste(_ e: NSScreen) -> Bool { e.frame.minX <= panneau.cadreFenetre.minX && panneau.cadreFenetre.maxX <= e.frame.maxX }

        partir()
        choisir(second, .gauche, .bord)
        controler("le bord se place sur l'écran choisi", panneau.cadreVisible.maxX == second.frame.minX + 14)
        controler("au repos, rien ne déborde sur l'écran voisin", reste(second))
        Verification.photographier("21-second-ecran-repos", ecran: 2)
        Verification.photographier("21b-ecran-voisin")
        approcher(second, .gauche)
        controler("le panneau s'ouvre contre l'autre écran", panneau.estOuvert && abs(panneau.cadreVisible.minX - second.frame.minX - 12) < 1)
        controler("ouvert, rien ne déborde sur l'écran voisin", reste(second))
        let lieux = capsulesAffichees()
        controler("chaque ligne dit son écran en entier", lieux.count >= 4 && !lieux.contains(where: \.estCoupee))
        Verification.photographier("22-second-ecran-ouvert", ecran: 2)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        // Le verre passe au sombre en fondu.
        Verification.attendre(2)
        Verification.photographier("22b-second-ecran-sombre", ecran: 2)
        NSApp.appearance = nil
        partir()
        controler("le panneau se replie", !panneau.estOuvert)

        choisir(second, .droite, .bord)
        approcher(second, .droite)
        controler("le panneau s'ouvre au bord extérieur", panneau.estOuvert && second.frame.contains(panneau.cadreVisible))
        partir()

        choisir(principal, .droite, .toujours)
        Verification.photographier("23-reglette-entre-deux-ecrans")
        approcher(principal, .droite)
        controler("la réglette ouvre le panneau entre deux écrans", panneau.estOuvert && principal.frame.contains(panneau.cadreVisible))
        Verification.photographier("23b-panneau-entre-deux-ecrans")
        partir()

        choisir(second, .gauche, .bord)
        let selecteur = Selecteur(service: service)
        selecteur.ouvrir(maintenu: false)
        controler("le sélecteur s'affiche sur l'écran choisi", selecteur.cadreVisible.map(second.frame.contains) ?? false)
        selecteur.fermer()
        // Le premier écran est assez large pour les grandes lignes et les grandes vignettes.
        choisir(principal, .gauche, .bord)
        approcher(principal, .gauche)
        controler("écran large : le panneau s'élargit", panneau.estOuvert && abs(panneau.cadreVisible.width - 460) < 1)
        controler("écran large : les lignes grandissent, avec les récentes", (panneau.premiereLigne?.cadre.height ?? 0) >= 68 && panneau.recentesVisibles)
        Verification.photographier("30-ecran-large-panneau")
        if let long = panneau.cleDuTitre("Compte rendu") { panneau.survoler(long) }
        Verification.attendre(1)
        Verification.photographier("30-ecran-large-survol")
        partir()
        selecteur.ouvrir(maintenu: false)
        Verification.attendre(1.5)
        controler("écran large : le sélecteur a de grandes vignettes et tient dans l'écran",
                  selecteur.cadreVisible.map { $0.width > 1092 && principal.visibleFrame.contains($0) } ?? false)
        Verification.photographier("30-ecran-large-selecteur")
        selecteur.fermer()
        // Une fenêtre de l'autre écran : montrée en réduction ici, entourée là-bas, et le pointeur la rejoint.
        if let f = service.fenetresVisibles().first(where: { $0.libelle.hasPrefix("Voyage") }) {
            let la = NSRect(x: second.frame.minX + 300, y: second.frame.minY + 200, width: 700, height: 420)
            func voyage() -> Fenetre? { service.fenetresVisibles().first { $0.identifiant == f.identifiant } }
            service.agir(.placer(Cadre(appKit: la)), sur: f) { if !$0 { print("  fenêtre non placée") } }
            controler("la fenêtre d'essai est sur le second écran", voyage().map { second.frame.contains($0.cadre.rectAppKit) } ?? false)
            func ouvrirEtSurvoler() -> String? {
                partir()
                approcher(principal, .gauche)
                guard let cle = panneau.cleDuTitre("Voyage") else { return nil }
                panneau.survoler(cle)
                return cle
            }
            if let cle = ouvrirEtSurvoler() {
                controler("elle est montrée entière à côté du panneau",
                          panneau.cadreApercu.map { principal.visibleFrame.contains($0) && $0.minX >= panneau.cadreVisible.maxX && $0.width < 700 } ?? false)
                controler("un contour la désigne sur son écran", panneau.cadreContour == voyage()?.cadre.rectAppKit)
                Verification.attendre(0.5)
                let capsules = capsulesAffichees()
                controler("les noms d'écran sont entiers, dans la liste et sous l'aperçu", capsules.count >= 2 && !capsules.contains(where: \.estCoupee))
                Verification.photographier("31-apercu-autre-ecran")
                Verification.photographier("31b-contour-autre-ecran", ecran: 2)
                panneau.allerPourEssai(cle)
                controler("le pointeur rejoint la fenêtre choisie", voyage()?.cadre.rectAppKit.contains(NSEvent.mouseLocation) ?? false)
                controler("le contour disparaît", panneau.cadreContour == nil)
            } else {
                controler("retrouver la fenêtre d'essai dans la liste", false)
            }
            prefs.suiviCurseur = .jamais
            if let cle = ouvrirEtSurvoler() {
                let avant = NSEvent.mouseLocation
                panneau.allerPourEssai(cle)
                Verification.attendre(1)
                controler("réglé sur « Jamais », il reste en place", NSEvent.mouseLocation == avant)
            }
            prefs.suiviCurseur = .autreEcran
            if let actuelle = voyage() { service.agir(.placer(f.cadre), sur: actuelle) { _ in } }
            Verification.attendre(1)
            partir()
        } else {
            controler("retrouver Voyage.txt", false)
        }
        // Une taille par écran.
        prefs.taille = 125
        prefs.tailleParEcran = true
        prefs.choisirTaille(150, sur: Ecrans.identifiant(second))
        choisir(second, .gauche, .bord)
        controler("le second écran a sa taille", panneau.cadreVisible.maxX == second.frame.minX + 21)
        approcher(second, .gauche)
        controler("le panneau s'y ouvre à 150 %", panneau.estOuvert && abs(panneau.cadreVisible.width - 630) < 1)
        controler("agrandi, rien ne déborde sur l'écran voisin", reste(second))
        Verification.photographier("29-taille-second-ecran", ecran: 2)
        partir()
        choisir(principal, .gauche, .bord)
        controler("l'autre écran garde la taille commune", panneau.cadreVisible.maxX == principal.frame.minX + 18)
        prefs.choisirTaille(100, sur: Ecrans.identifiant(principal))
        Verification.attendre(0.6)
        controler("il change sans toucher au second", panneau.cadreVisible.maxX == principal.frame.minX + 14 && prefs.taille(sur: second) == 150)
        let reglages = Reglages()
        reglages.ouvrir(.taille)
        Verification.attendre(0.8)
        Verification.photographier("29-taille-par-ecran")
        prefs.tailleParEcran = false
        Verification.attendre(0.6)
        controler("une seule taille partout", panneau.cadreVisible.maxX == principal.frame.minX + 18 && prefs.taille(sur: second) == 125)
        Verification.photographier("29-taille-commune")
        prefs.taille = 100
        choisir(second, .gauche, .bord)
        reglages.ouvrir()
        Verification.attendre(0.8)
        Verification.photographier("24-reglage-ecran")

        // Débranche l'écran simulé.
        if let pid = ProcessInfo.processInfo.environment["TM_ECRAN"].flatMap(pid_t.init) { kill(pid, SIGTERM) }
        controler("écran débranché : le panneau revient sur l'écran restant",
                  NSScreen.screens.count == 1 && panneau.cadreVisible.maxX == NSScreen.screens[0].frame.minX + 14)
        Verification.attendre(1)
        Verification.photographier("25-ecran-debranche")
        reglages.fermer()
        prefs.choisirEcran("", nom: "")
        return echecs == 0
    }

    /// Les capsules des fenêtres de l'app à l'écran.
    private static func capsulesAffichees() -> [CapsuleLieu] {
        func dans(_ vue: NSView) -> [CapsuleLieu] { vue.subviews.flatMap { ($0 as? CapsuleLieu).map { [$0] } ?? dans($0) } }
        return NSApp.windows.filter(\.isVisible).compactMap(\.contentView).flatMap(dans)
    }
}
#endif
