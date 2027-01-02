#if ESSAIS
import AppKit
import Carbon.HIToolbox
import Noyau

/// Contrôle rapide sans intervention, utilisé par les tests automatiques.
enum Verification {
    static func lancer() -> Bool {
        NSApp.finishLaunching()
        let service = ServiceFenetres()
        let fenetres = service.fenetresVisibles()
        print("fenêtres visibles : \(fenetres.count)")
        for f in fenetres { print("  \(f.app) | \(f.libelle)") }
        print("contrôle de toutes les apps : \(Autorisations.accesComplet)")
        print("aperçus autorisés : \(Apercus.autorises)")
        let raccourcis = Raccourcis()
        let refuses = ActionClavier.allCases.filter { !raccourcis.ajouter($0.combinaison) {} }
        print("raccourcis refusés : \(refuses.map(\.nom))")
        raccourcis.toutRetirer()

        let panneau = Panneau(service: service)
        panneau.installer()
        attendre(0.6)
        photographier("01-bord-au-repos")
        let repos = visible(panneau)
        print("bord visible au repos : \(repos) points")

        // Un vrai déplacement du pointeur jusqu'au bord, comme à la main.
        let h = NSScreen.screens.first?.frame.height ?? 900
        deplacerSouris(300, h / 2)
        attendre(0.2)
        for x in stride(from: 200.0, through: 4, by: -28) { deplacerSouris(x, h / 2); attendre(0.02) }
        attendre(0.11 + 0.1)
        photographier("02-glissement")
        attendre(1)
        deplacerSouris(200, h / 2 + 190)
        attendre(0.8)
        let auSurvol = panneau.estOuvert
        print("pointeur : \(NSEvent.mouseLocation)")
        if !panneau.estOuvert {
            // Le reste de l'apparence se vérifie quand même.
            panneau.approcherPourEssai()
            attendre(1)
        }
        let ouvert = visible(panneau)
        print("panneau ouvert au survol : \(auSurvol), \(ouvert) points visibles")
        let avecRecentes = panneau.recentesVisibles
        print("récentes visibles à 100 % : \(avecRecentes)")
        photographier("03-panneau-ouvert")
        let prefs = Preferences.partagees
        prefs.teinteAuto = false
        attendre(0.5)
        photographier("03b-verre-teinte")
        prefs.teinteAuto = true
        NSApp.appearance = NSAppearance(named: .darkAqua)
        // Le verre passe au sombre en fondu.
        attendre(2)
        photographier("03c-sombre")
        panneau.survolerPourEssai(4)
        attendre(0.3)
        photographier("03g-selection-sombre")
        NSApp.appearance = nil
        // Des récentes à la liste, la sélection change de taille en route.
        panneau.survolerPourEssai(0)
        attendreQue { panneau.selectionEnPlace }
        // Le temps que macOS affiche la sélection et repasse au clair.
        attendre(0.6)
        photographier("03d-selection-recente")
        panneau.survolerPourEssai(4)
        // Sans attendre : à la souris, la sélection ne court pas après le pointeur.
        let immediate = panneau.selectionEnPlace
        attendre(0.03)
        photographier("03e-selection-suivante")
        panneau.deplacerPourEssai(1)
        let glisse = !panneau.selectionEnPlace
        let selection = attendreQue { panneau.selectionEnPlace } && immediate && glisse
        print("la sélection s'allume sur la ligne survolée : \(immediate), et glisse au clavier : \(glisse)")
        photographier("03f-selection-arrivee")
        let styles = stylesCorrects(panneau, prefs)
        panneau.survolerPourEssai(2)
        attendre(2.5)
        photographier("04-survol-et-apercu")
        panneau.rangerPourEssai(4)
        attendre(0.6)
        photographier("05-ranger")
        panneau.reglerVerre()
        attendre(0.6)
        photographier("06-teinte")
        let teinte = teinteLegere(prefs)
        let haut = panneau.cadreVisible.maxY, avant = panneau.cadreVisible.height
        panneau.saisir("co")
        attendre(0.8)
        let hautFixe = panneau.cadreVisible.maxY == haut && panneau.cadreVisible.height < avant
        print("le haut du panneau ne bouge pas pendant la recherche : \(hautFixe), hauteur \(avant) puis \(panneau.cadreVisible.height)")
        photographier("07-recherche")
        let rechercheOuverte = panneau.estOuvert
        print("panneau toujours ouvert pendant la recherche : \(rechercheOuverte)")
        let deplacees = service.fenetresVisibles().filter { f in fenetres.contains { $0.identifiant == f.identifiant && $0.cadre != f.cadre } }
        print("fenêtres déplacées sans demande : \(deplacees.map(\.libelle))")
        deplacerSouris(700, 40)
        attendre(1.6)
        print("panneau replié quand le pointeur s'éloigne : \(!panneau.estOuvert)")
        let replie = visible(panneau)
        print("bord après fermeture : \(replie) points")

        MainActor.assumeIsolated { VerificationNatif.photographier() }

        let selecteur = Selecteur(service: service)
        selecteur.ouvrir(maintenu: false)
        attendre(2)
        photographier("08-selecteur")
        NSApp.appearance = NSAppearance(named: .darkAqua)
        attendre(0.4)
        photographier("08b-selecteur-sombre")
        selecteur.fermer()
        for style in [StyleSelection.miseAuPoint, .contour] {
            prefs.styleSelection = style
            for sombre in [false, true] {
                NSApp.appearance = sombre ? NSAppearance(named: .darkAqua) : nil
                attendre(0.3)
                selecteur.ouvrir(maintenu: false)
                attendre(1.2)
                photographier("08c-selecteur-\(style.rawValue)-\(sombre ? "sombre" : "clair")")
                selecteur.fermer()
            }
        }
        prefs.styleSelection = .reflet
        NSApp.appearance = nil
        attendre(0.3)

        prefs.cote = .droite
        attendre(0.6)
        photographier("13-bord-droit")
        let l = NSScreen.screens.first?.frame.width ?? 1440
        for x in stride(from: l - 200, through: l - 4, by: 28) { deplacerSouris(x, h / 2); attendre(0.02) }
        attendre(1.2)
        deplacerSouris(l - 200, h / 2 + 170)
        attendre(0.6)
        let aDroite = panneau.estOuvert
        print("panneau ouvert au bord droit : \(aDroite)")
        photographier("13b-panneau-a-droite")
        deplacerSouris(300, 40)
        attendre(1.2)
        for (mode, nom) in [(Reglette.efface, "efface"), (.toujours, "visible"), (.cachee, "cachee")] {
            prefs.reglette = mode
            prefs.cote = .gauche
            attendre(1)
            photographier("14-reglette-\(nom)")
        }
        let icones = regletteCorrecte(panneau, service, prefs)
        prefs.reglette = .bord
        attendre(0.4)

        let taille = tailleCorrecte(panneau, service, prefs)
        let uni = uniCorrect(panneau, service, prefs)
        let bascule = basculeCorrecte(service, fenetres)
        photographierReglages()
        return refuses.isEmpty && auSurvol && repos == 14 && abs(ouvert - 432) < 1 && avecRecentes && replie == 14 && rechercheOuverte
            && deplacees.isEmpty && aDroite && bascule && hautFixe && icones && taille && selection && styles && teinte && uni
    }

    /// Les deux autres styles de sélection, panneau ouvert : changés dans les réglages, ils s'appliquent tout de suite.
    private static func stylesCorrects(_ panneau: Panneau, _ prefs: Preferences) -> Bool {
        var corrects = true
        func controler(_ nom: String, _ condition: @autoclosure () -> Bool) {
            let reussi = attendreQue(condition)
            print("\(reussi ? "✓" : "✗") \(nom)")
            if !reussi { corrects = false; print("  opacités : \(String(describing: panneau.opacites))") }
        }
        prefs.styleSelection = .miseAuPoint
        panneau.survolerPourEssai(4)
        controler("mise au point : les autres fenêtres s'estompent", panneau.opacites.map { $0.choisie == 1 && $0.autres == 0.5 } == true)
        panneau.survolerPourEssai(3)
        controler("mise au point : la suivante redevient nette", panneau.opacites.map { $0.choisie == 1 && $0.autres == 0.5 } == true)
        attendre(0.5)
        photographier("03h-mise-au-point-clair")
        prefs.styleSelection = .contour
        controler("contour fin : plus rien n'est estompé", panneau.opacites.map { $0.choisie == 1 && $0.autres == 1 } == true && panneau.selectionEnPlace)
        attendre(0.3)
        photographier("03h-contour-clair")
        NSApp.appearance = NSAppearance(named: .darkAqua)
        attendre(1.5)
        photographier("03h-contour-sombre")
        prefs.styleSelection = .miseAuPoint
        attendre(0.5)
        photographier("03h-mise-au-point-sombre")
        NSApp.appearance = nil
        prefs.styleSelection = .reflet
        controler("reflet : le style d'origine revient", panneau.opacites.map { $0.choisie == 1 && $0.autres == 1 } == true)
        attendre(0.6)
        return corrects
    }

    /// Glisse l'intensité du verre, panneau et bulle ouverts. Compare au chemin complet, suivi par les autres réglages.
    private static func teinteLegere(_ prefs: Preferences) -> Bool {
        func mesurer(_ changer: (Int) -> Void) -> (ms: Double, reconstructions: Int) {
            ContenuPanneau.reconstructions = 0
            let debut = CACurrentMediaTime()
            for i in 1...30 {
                changer(i * 3)
                NSApp.windows.filter(\.isVisible).forEach { $0.displayIfNeeded() }
                CATransaction.flush()
            }
            return ((CACurrentMediaTime() - debut) * 1000 / 30, ContenuPanneau.reconstructions)
        }
        prefs.teinteAuto = false
        prefs.force = 0
        attendre(0.5)
        let complet = mesurer {
            UserDefaults.standard.set($0, forKey: "force")
            NotificationCenter.default.post(name: Preferences.changement, object: prefs)
        }
        prefs.force = 0
        attendre(0.5)
        let leger = mesurer { prefs.force = $0 }
        print(String(format: "un cran de teinte : %.1f ms, contre %.1f ms en refaisant tout", leger.ms, complet.ms))
        let reussi = leger.reconstructions == 0 && complet.reconstructions == 30
        print("\(reussi ? "✓" : "✗") la teinte change sans refaire la liste : \(leger.reconstructions) fois, contre \(complet.reconstructions)")
        attendre(0.4)
        photographier("06b-teinte-glissee")
        prefs.force = 60
        prefs.teinteAuto = true
        attendre(0.4)
        return reussi
    }

    /// Fond uni : le verre est retiré, le fond suit le mode clair ou sombre, puis le verre revient. Réglé panneau ouvert, comme depuis sa bulle.
    private static func uniCorrect(_ panneau: Panneau, _ service: ServiceFenetres, _ prefs: Preferences) -> Bool {
        var corrects = true
        func controler(_ nom: String, _ condition: @autoclosure () -> Bool) {
            let reussi = attendreQue(condition)
            print("\(reussi ? "✓" : "✗") \(nom)")
            if !reussi { corrects = false; print("  clarté : \(String(describing: panneau.clarte))") }
        }
        deplacerSouris(700, 40)
        attendre(0.5)
        panneau.ouvrir(auClavier: true)
        attendreQue { !panneau.enMouvement }
        prefs.fondUni = true
        controler("fond uni : le verre est retiré, panneau ouvert", panneau.sansVerre && panneau.estOuvert)
        panneau.deplacerPourEssai(1)
        controler("fond uni : la sélection reste en place", panneau.selectionEnPlace)
        let reglette = prefs.reglette
        for (mode, apparence, clarte) in [("clair", nil, 1), ("sombre", NSAppearance(named: .darkAqua), 0)] as [(String, NSAppearance?, CGFloat)] {
            // Le mode change panneau ouvert : le fond doit suivre tout seul.
            if !panneau.estOuvert { panneau.ouvrir(auClavier: true); attendreQue { !panneau.enMouvement } }
            NSApp.appearance = apparence
            controler("fond uni : il suit le mode \(mode)", panneau.clarte == clarte && panneau.estOuvert)
            attendre(0.6)
            photographier("41-uni-\(mode)-panneau")
            panneau.reglerVerre()
            attendre(0.6)
            photographier("41-uni-\(mode)-bulle")
            panneau.fermer(anime: false)
            prefs.reglette = .toujours
            attendre(1)
            photographier("41-uni-\(mode)-reglette")
            prefs.reglette = reglette
            attendre(0.4)
            let selecteur = Selecteur(service: service)
            selecteur.ouvrir(maintenu: false)
            attendre(1.2)
            photographier("41-uni-\(mode)-selecteur")
            selecteur.fermer()
            let reglages = Reglages()
            reglages.ouvrir(.apparence)
            attendre(0.8)
            photographier("41-uni-\(mode)-reglages")
            reglages.fermer()
            attendre(0.3)
        }
        NSApp.appearance = nil
        prefs.fondUni = false
        controler("fond uni : le verre revient", !panneau.sansVerre)
        panneau.ouvrir(auClavier: true)
        attendreQue { !panneau.enMouvement }
        attendre(0.5)
        photographier("41-verre-revenu-panneau")
        panneau.fermer(anime: false)
        attendre(0.4)
        return corrects
    }

    private static func visible(_ p: Panneau) -> CGFloat {
        let ecran = NSScreen.screens.first?.frame ?? .zero
        return Preferences.partagees.cote == .gauche ? p.cadreVisible.maxX - ecran.minX : ecran.maxX - p.cadreVisible.minX
    }

    /// Réglette d'icônes : approche, clic, trait fin sous une fenêtre, fenêtre réduite.
    private static func regletteCorrecte(_ panneau: Panneau, _ service: ServiceFenetres, _ prefs: Preferences) -> Bool {
        guard let ecran = NSScreen.screens.first else { return false }
        var echecs = 0
        func controler(_ nom: String, _ condition: @autoclosure () -> Bool) {
            let reussi = attendreQue(condition)
            print("\(reussi ? "✓" : "✗") \(nom)")
            if !reussi { echecs += 1; print("  réglette : \(panneau.cadreReglette)") }
        }
        let y = ecran.frame.maxY - ecran.visibleFrame.midY
        func aller(_ x: Double) { for pas in [60.0, 30, 0] { deplacerSouris(x + pas, y); attendre(0.03) }; attendre(0.7) }
        func partir() { deplacerSouris(700, 40); attendre(1) }
        func largeur() -> CGFloat { panneau.cadreReglette.width }

        prefs.reglette = .toujours
        partir()
        controler("la réglette mesure 32 points au repos", largeur() == 32)
        final class Compteur { var valeur = 0 }
        let tailles = Compteur()
        let suivi = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: panneau.plaqueReglette, queue: nil) { _ in tailles.valeur += 1 }
        aller(20)
        controler("elle grossit à l'approche", largeur() == 40 && !panneau.estOuvert)
        NotificationCenter.default.removeObserver(suivi)
        controler("sa fenêtre ne change de taille qu'une fois (\(tailles.valeur))", tailles.valeur <= 1)
        photographier("14b-reglette-approchee")
        cliquer(20, y)
        attendre(0.8)
        controler("un clic dessus ouvre le panneau", panneau.estOuvert)
        partir()
        attendre(0.8)
        controler("elle reprend sa taille", !panneau.estOuvert && largeur() == 32)

        prefs.reglette = .efface
        attendre(0.6)
        guard let f = service.fenetresVisibles().first(where: { $0.libelle.hasPrefix("Voyage") }) else {
            controler("retrouver Voyage.txt", false)
            return false
        }
        func placer(_ cadre: Cadre) {
            guard let actuelle = service.fenetresVisibles().first(where: { $0.identifiant == f.identifiant }) else { return }
            service.agir(.placer(cadre), sur: actuelle) { if !$0 { print("  fenêtre non placée") } }
            attendre(2.6)
        }
        var dessous = f.cadre
        dessous.x = 0
        dessous.y = y - dessous.hauteur / 2
        placer(dessous)
        controler("une fenêtre glissée dessous la réduit à un trait", largeur() == 5)
        photographier("14c-trait-fin")
        aller(9)
        controler("le trait redevient réglette à l'approche", largeur() == 40 && !panneau.estOuvert)
        photographier("14d-trait-approche")
        partir()
        controler("il revient quand le pointeur s'en va", largeur() == 5)
        placer(f.cadre)
        controler("la réglette revient quand la fenêtre s'écarte", largeur() == 32)
        service.agir(.reduire(true), sur: f) { _ in }
        attendre(3.5)
        controler("une fenêtre réduite devient un point creux", panneau.pointsCreux == 1)
        photographier("14e-fenetre-reduite")
        var reduite = f
        reduite.reduite = true
        service.agir(.reduire(false), sur: reduite) { _ in }
        attendre(3.5)
        controler("et redevient un point plein", panneau.pointsCreux == 0)
        return echecs == 0
    }

    /// Affichage agrandi : mêmes gestes, et la souris tombe toujours sur la bonne ligne.
    private static func tailleCorrecte(_ panneau: Panneau, _ service: ServiceFenetres, _ prefs: Preferences) -> Bool {
        guard let ecran = NSScreen.screens.first else { return false }
        var echecs = 0
        func controler(_ nom: String, _ condition: @autoclosure () -> Bool) {
            let reussi = attendreQue(condition)
            print("\(reussi ? "✓" : "✗") \(nom)")
            if !reussi { echecs += 1; print("  panneau : \(panneau.cadreVisible)") }
        }
        let y = ecran.frame.maxY - ecran.visibleFrame.midY
        func partir() { deplacerSouris(ecran.frame.maxX - 60, 40); attendre(1.3) }
        for taille in [150, 200] {
            let k = CGFloat(taille) / 100
            partir()
            prefs.taille = taille
            attendre(0.6)
            controler("\(taille) % : le bord grandit", abs(visible(panneau) - 14 * k) < 1)
            for x in stride(from: 200.0, through: 4, by: -28) { deplacerSouris(x, y); attendre(0.02) }
            attendre(1.4)
            controler("\(taille) % : le panneau s'ouvre à sa nouvelle largeur", panneau.estOuvert && abs(visible(panneau) - 420 * k - 12) < 1)
            controler("\(taille) % : il tient dans l'écran", ecran.visibleFrame.contains(panneau.cadreVisible))
            controler("\(taille) % : les récentes laissent leur place à la liste", !panneau.recentesVisibles)
            if taille == 150 {
                attendreQue { !panneau.enMouvement }
                let ligne = panneau.premiereLigne
                if let c = ligne?.cadre, panneau.cadreVisible.contains(c) {
                    // Le pointeur bouge un peu jusqu'à la réponse, comme une main.
                    var d = 6.0
                    attendreQue {
                        d = d == 0 ? 6 : d - 3
                        deplacerSouris(c.midX + d, ecran.frame.maxY - c.midY)
                        attendre(0.1)
                        return panneau.choisie == ligne?.cle
                    }
                    controler("150 % : la ligne sous le pointeur est choisie", panneau.choisie == ligne?.cle)
                } else {
                    controler("150 % : la première ligne est visible", false)
                }
                photographier("28-taille-150-survol")
                // Vrai clic dans le champ de recherche, puis vraie touche.
                cliquer(panneau.cadreVisible.minX + 150 * k, ecran.frame.maxY - panneau.cadreVisible.maxY + 32 * k)
                attendre(0.3)
                for bas in [true, false] {
                    CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: bas)?.post(tap: .cghidEventTap)
                    attendre(0.05)
                }
                attendre(0.6)
                controler("150 % : la recherche reçoit le clavier", panneau.saisie == "c")
                photographier("28-taille-150-recherche")
                panneau.fermer(anime: false)
                partir()
                for x in stride(from: 200.0, through: 4, by: -28) { deplacerSouris(x, y); attendre(0.02) }
                attendre(1.4)
                attendreQue { !panneau.enMouvement }
            }
            photographier("28-taille-\(taille)-panneau")
            partir()
            let selecteur = Selecteur(service: service)
            selecteur.ouvrir(maintenu: false)
            attendre(1.2)
            controler("\(taille) % : le sélecteur tient dans l'écran", selecteur.cadreVisible.map(ecran.visibleFrame.contains) ?? false)
            photographier("28-taille-\(taille)-selecteur")
            selecteur.fermer()
            attendre(0.3)
        }
        prefs.reglette = .toujours
        attendre(0.8)
        controler("200 % : la réglette d'icônes double", panneau.cadreReglette.width == 64)
        photographier("28-taille-200-reglette")
        prefs.reglette = .bord
        let reglages = Reglages()
        reglages.ouvrir(.taille)
        let active = attendreQue { NSApp.isActive }
        attendre(0.6)
        print("réglages à 200 % : app \(active ? "active" : "inactive")")
        photographier("28-taille-200-reglages")
        // Vrai clic sur « 100 % », aux mesures du design : le réglage doit rester sous le pointeur.
        if let c = reglages.cadre {
            let z = c.width / 780
            cliquer(c.minX + 443 * z, ecran.frame.maxY - c.maxY + 149 * z)
        }
        attendre(0.8)
        controler("un clic dans les réglages change la taille", prefs.taille == 100 && reglages.cadre?.width == 780)
        prefs.taille = 100
        photographier("28-taille-100-reglages")
        reglages.fermer()
        controler("retour à 100 %", visible(panneau) == 14)
        return echecs == 0
    }

    static func cliquer(_ x: Double, _ y: Double) {
        let source = CGEventSource(stateID: .hidSystemState)
        deplacerSouris(x, y)
        attendre(0.2)
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap)
            attendre(0.08)
        }
    }

    static func deplacerSouris(_ x: Double, _ y: Double) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)?.post(tap: .cghidEventTap)
    }

    /// Laisse vivre l'app, événements de souris et de clavier compris.
    static func attendre(_ secondes: Double) {
        let fin = Date().addingTimeInterval(secondes)
        while Date() < fin {
            if let e = NSApp.nextEvent(matching: .any, until: fin, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
        }
    }

    /// Une machine chargée met plus de temps : attend que ce soit vrai, cinq secondes au plus.
    @discardableResult
    static func attendreQue(_ condition: () -> Bool) -> Bool {
        let fin = Date().addingTimeInterval(5)
        while !condition() {
            guard Date() < fin else { return false }
            attendre(0.1)
        }
        return true
    }

    /// Images pour contrôler l'apparence. Sans TM_CAPTURES, ne fait rien.
    static func photographier(_ nom: String, ecran: Int = 1) {
        guard let dossier = ProcessInfo.processInfo.environment["TM_CAPTURES"] else { return }
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-D", String(ecran), "\(dossier)/\(nom).png"]
        try? capture.run()
        capture.waitUntilExit()
    }

    private static func photographierReglages() {
        guard ProcessInfo.processInfo.environment["TM_CAPTURES"] != nil else { return }
        let reglages = Reglages()
        for r in Reglages.Rubrique.allCases {
            reglages.ouvrir(r)
            attendre(0.6)
            photographier("09-reglages-\(r.rawValue + 1)")
            print("réglages, rubrique \(r.nom) : app \(NSApp.isActive ? "active" : "inactive")")
        }
        // Teintes extrêmes : clair, très teinté, et en couleur dans le noir.
        let p = Preferences.partagees
        for (nom, force, couleur, sombre) in [("clair", 0, "", false), ("vert", 100, "1E7A4C", false), ("violet", 60, "6B4FD0", true)] {
            NSApp.appearance = sombre ? NSAppearance(named: .darkAqua) : nil
            p.teinteAuto = false
            p.force = force
            p.couleur = couleur
            reglages.ouvrir(.apparence)
            attendre(0.6)
            photographier("26-verre-\(nom)")
        }
        NSApp.appearance = nil
        p.force = 60
        p.couleur = ""
        p.teinteAuto = true
        reglages.fermer()
        let accueil = Accueil()
        for e in 0..<4 {
            accueil.ouvrir(etape: e)
            attendre(0.6)
            photographier("12-accueil-\(e + 1)")
        }
        accueil.fermer()
        Accueil.dejaVu = false
        let alerte = Reglages.confirmation()
        let minuterie = Timer(timeInterval: 1.5, repeats: false) { _ in
            photographier("10-desinstallation")
            NSApp.abortModal()
        }
        RunLoop.main.add(minuterie, forMode: .common)
        alerte.runModal()
    }

    /// Bascule vers la fenêtre la plus en arrière, puis vérifie qu'elle est passée devant.
    private static func basculeCorrecte(_ service: ServiceFenetres, _ fenetres: [Fenetre]) -> Bool {
        guard fenetres.count > 1, let cible = fenetres.last else {
            print("bascule : non vérifiée, moins de deux fenêtres")
            return ProcessInfo.processInfo.environment["TM_FENETRES_ATTENDUES"] == nil
        }
        service.basculer(vers: cible)
        attendre(2)
        let devant = service.fenetresVisibles().first
        let reussie = devant?.identifiant == cible.identifiant
        print("bascule vers « \(cible.libelle) » : \(reussie ? "réussie" : "échouée, devant : \(devant?.libelle ?? "rien")")")
        return reussie
    }
}
#endif
