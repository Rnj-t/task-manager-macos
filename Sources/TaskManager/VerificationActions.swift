#if ESSAIS
import AppKit
import Carbon.HIToolbox
import Noyau

/// Essais au clavier de l'app installée, depuis un second processus. Réservé aux tests automatiques :
/// ils déplacent et ferment de vraies fenêtres.
enum VerificationActions {
    private static let service = ServiceFenetres()
    private static var echecs: [String] = []

    static func lancer() -> Bool {
        guard ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true",
              let dossier = ProcessInfo.processInfo.environment["TM_ESSAIS"], let ecran = NSScreen.screens.first else { return false }
        NSApp.finishLaunching()
        let zone = Cadre(appKit: ecran.visibleFrame)
        Verification.deplacerSouris(700, 40)
        Verification.attendre(1)

        guard let cible = devant() else { print("aucune fenêtre devant"); return false }
        print("fenêtre d'essai : \(cible.libelle), largeur \(cible.cadre.largeur)")
        print("animations réduites par macOS : \(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)")
        let origine = cible.cadre
        touche(kVK_LeftArrow, fleche)
        var etapes: [Double] = []
        let finReleve = Date().addingTimeInterval(0.8)
        while Date() < finReleve {
            if let l = service.fenetresVisibles().first(where: { $0.identifiant == cible.identifiant })?.cadre.largeur, etapes.last != l { etapes.append(l) }
            Verification.attendre(0.015)
        }
        print("largeurs relevées pendant le rangement : \(etapes)")
        // Une machine chargée n'en montre que quelques étapes : une seule largeur intermédiaire suffit.
        let arrivee = Rangement.gauche.cadre(dans: zone).largeur
        controler("le rangement est animé", etapes.contains { abs($0 - origine.largeur) > 3 && abs($0 - arrivee) > 3 })
        let aGauche = Verification.attendreQue { proche(devant()?.cadre, Rangement.gauche.cadre(dans: zone)) }
        controler("ranger à gauche", aGauche)
        // Sans message à l'écran, le clic tomberait sur le bureau et écarterait toutes les fenêtres.
        // Il disparaît après six secondes : pas de capture avant le clic.
        let message = surfaces().contains { $0.width > 440 && $0.width < 600 && $0.height < 200 && $0.midY > ecran.frame.midY }
        guard aGauche, message else {
            controler("le message « Annuler » est affiché", message)
            return bilan()
        }
        // Bouton « Annuler » du message, en bas de l'écran.
        Verification.cliquer(ecran.visibleFrame.midX + 166, ecran.frame.maxY - ecran.visibleFrame.minY - 42)
        controler("annuler le rangement", proche(service.fenetresVisibles().first { $0.identifiant == cible.identifiant }?.cadre, origine))
        Verification.deplacerSouris(700, 40)
        Verification.attendre(0.5)
        touche(kVK_RightArrow, fleche)
        controler("ranger à droite", proche(devant()?.cadre, Rangement.droite.cadre(dans: zone)))
        Verification.attendre(0.5)
        Verification.photographier("15-rangee-a-droite")
        touche(kVK_Return, [.maskControl, .maskAlternate])
        controler("remplir l'écran", proche(devant()?.cadre, Rangement.remplir.cadre(dans: zone)))
        Verification.attendre(0.5)

        // ⌥Tab maintenu, puis relâché.
        let avant = service.fenetresVisibles()
        modificateur(true)
        touche(kVK_Tab, [.maskAlternate])
        Verification.attendre(1)
        Verification.photographier("16-option-tab")
        let ouvert = Verification.attendreQue { surfaces().contains { $0.width > 500 && $0.height > 200 } }
        modificateur(false)
        controler("⌥Tab ouvre le sélecteur", ouvert)
        controler("relâcher ⌥ passe à la fenêtre précédente", avant.count > 1 && devant()?.identifiant == avant[1].identifiant)
        Verification.attendre(0.5)

        ouvrirMenu()
        Verification.attendre(1.5)
        Verification.photographier("20-menu")
        touche(kVK_Escape, [])
        Verification.attendre(0.5)

        // Un appui bref : le relâchement peut arriver avant que le sélecteur ait le clavier.
        let avantBref = service.fenetresVisibles()
        modificateur(true)
        touche(kVK_Tab, [.maskAlternate])
        modificateur(false)
        controler("un ⌥Tab bref passe à la fenêtre précédente", avantBref.count > 1 && devant()?.identifiant == avantBref[1].identifiant)
        controler("un ⌥Tab bref ne laisse pas le sélecteur ouvert", !selecteurOuvert())

        // Réduire, rouvrir, fermer.
        guard let voyage = service.fenetresVisibles().first(where: { $0.libelle.hasPrefix("Voyage") }) else {
            controler("retrouver Voyage.txt", false)
            return bilan()
        }
        controler("l'app donne le même identifiant que macOS", ServiceFenetres.identifiantsPourEssai(voyage.pid).contains(voyage.identifiant))
        let reussie = agir(.reduire(true), voyage)
        controler("réduire", reussie)
        controler("la fenêtre réduite quitte l'écran", !visible(voyage))
        // L'app ne la dit réduite qu'à la fin du mouvement, et la liste n'est demandée qu'une fois.
        Verification.attendre(1.5)
        var reduite: Fenetre?
        service.completer(service.fenetresVisibles()) { reduite = $0.first { $0.reduite && $0.libelle.hasPrefix("Voyage") } }
        controler("la fenêtre réduite reste dans la liste", reduite != nil)
        controler("elle garde son identifiant", reduite?.reference == voyage.identifiant)
        if let reduite { service.basculer(vers: reduite) }
        controler("rouvrir la fenêtre réduite", devant()?.identifiant == voyage.identifiant)
        Verification.attendre(1)
        if let v = service.fenetresVisibles().first(where: { $0.identifiant == voyage.identifiant }) {
            // Une autre fenêtre de la même app, exactement au même endroit.
            let voisine = service.fenetresVisibles().first { $0.pid == v.pid && $0.identifiant != v.identifiant }
            controler("trouver une autre fenêtre de la même app", voisine != nil)
            if let voisine {
                _ = agir(.placer(v.cadre), voisine)
                controler("les deux fenêtres sont au même endroit", proche(service.fenetresVisibles().first { $0.identifiant == voisine.identifiant }?.cadre, v.cadre))
            }
            let fermee = agir(.fermer, v)
            controler("fermer", fermee)
            controler("la fenêtre fermée a disparu", !visible(voyage))
            // Plus d'une seconde après, la demande n'est plus prise pour un double clic.
            Verification.attendre(1.5)
            let encore = agir(.fermer, v)
            Verification.attendre(1)
            controler("fermer encore ne touche pas l'autre fenêtre", !encore && voisine.map(visible) == true)
        }

        masquerEtBloquer()
        panneauOuvert(dossier)

        // Une longue liste.
        let notes = (1...15).map { URL(fileURLWithPath: "\(dossier)/Note \($0).txt") }
        for n in notes { try? "note".write(to: n, atomically: true, encoding: .utf8) }
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open(notes, withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
        Verification.attendreQue { service.fenetresVisibles().filter { $0.libelle.hasPrefix("Note ") }.count == notes.count }
        Verification.attendre(1)
        print("fenêtres ouvertes : \(service.fenetresVisibles().count)")
        touche(kVK_Space, [.maskControl, .maskAlternate])
        Verification.attendre(2)
        Verification.photographier("17-longue-liste")
        controler("⌃⌥Espace ouvre le panneau", panneauOuvert(ecran))
        touche(kVK_Escape, [])
        controler("Échap referme le panneau", !panneauOuvert(ecran))

        // ⌘W dans le sélecteur, avec le réglage « Confirmer avant de fermer une fenêtre ».
        let confirmait = Preferences.partagees.confirmerFermeture
        Preferences.partagees.confirmerFermeture = true
        Verification.attendre(1)
        let nombre = service.fenetresVisibles().count
        modificateur(true)
        touche(kVK_Tab, [.maskAlternate])
        controler("⌥Tab rouvre le sélecteur", selecteurOuvert())
        touche(kVK_ANSI_W, [.maskAlternate, .maskCommand])
        Verification.attendre(1.5)
        Verification.photographier("16b-confirmer-fermeture")
        controler("un premier ⌘W ne ferme rien", service.fenetresVisibles().count == nombre && selecteurOuvert())
        touche(kVK_Escape, [.maskAlternate])
        Verification.attendre(0.5)
        controler("Échap annule sans fermer le sélecteur", selecteurOuvert())
        for _ in 0..<2 { touche(kVK_ANSI_W, [.maskAlternate, .maskCommand]); Verification.attendre(0.5) }
        controler("un second ⌘W ferme une seule fenêtre", service.fenetresVisibles().count == nombre - 1)
        touche(kVK_Escape, [.maskAlternate])
        modificateur(false)
        Preferences.partagees.confirmerFermeture = confirmait
        Verification.attendre(1)

        // Plein écran : les autres fenêtres sont alors sur un autre bureau.
        // La calculette ne sait pas passer en plein écran : une fenêtre de TextEdit d'abord.
        print("devant avant le plein écran : \(devant()?.app ?? "rien")")
        if let texte = service.fenetresVisibles().first(where: { $0.app == "TextEdit" }) { service.basculer(vers: texte) }
        controler("une fenêtre de TextEdit est devant", devant()?.app == "TextEdit")
        if let f = devant() {
            pleinEcran(f, true)
            Verification.attendreQue { service.fenetresAilleurs().count > 5 }
            // Le temps que macOS finisse de glisser vers l'autre bureau.
            Verification.attendre(2)
            let ailleurs = service.fenetresAilleurs()
            print("fenêtres sur un autre bureau : \(ailleurs.count), \(Set(ailleurs.compactMap(\.lieu)))")
            controler("les fenêtres de l'autre bureau restent listées", ailleurs.count > 5)
            Verification.photographier("18-plein-ecran")
            controler("le bord disparaît en plein écran", surfaces().allSatisfy { $0.width < 200 })
            touche(kVK_Space, [.maskControl, .maskAlternate])
            Verification.attendre(2)
            Verification.photographier("18b-panneau-en-plein-ecran")
            controler("le panneau s'ouvre en plein écran", panneauOuvert(ecran))
            // Une ligne du bas : sa fenêtre est sur l'autre bureau.
            for d in [150.0, 160, 170] { Verification.deplacerSouris(200, ecran.frame.height / 2 + d); Verification.attendre(0.05) }
            Verification.attendre(2)
            Verification.photographier("18c-apercu-autre-bureau")
            Verification.deplacerSouris(700, 40)
            touche(kVK_Escape, [])
            Verification.attendre(1)
            modificateur(true)
            touche(kVK_Tab, [.maskAlternate])
            Verification.attendre(2)
            Verification.photographier("18d-option-tab-autres-bureaux")
            controler("⌥Tab montre les fenêtres des autres bureaux", surfaces().contains { $0.width > 800 && $0.height > 400 })
            touche(kVK_Escape, [.maskAlternate])
            modificateur(false)
            Verification.attendre(1)
            if let autre = ailleurs.first(where: { $0.pid != f.pid }) {
                service.basculer(vers: autre)
                controler("rejoindre « \(autre.libelle) » sur l'autre bureau", devant()?.identifiant == autre.identifiant)
                Verification.attendre(1.5)
            }
        }

        // Stage Manager occupe le bord gauche : le panneau passe à droite.
        stageManager(true)
        Verification.attendre(3)
        for _ in 0..<2 { touche(kVK_Space, [.maskControl, .maskAlternate]); Verification.attendre(1.5) }
        Verification.photographier("19-stage-manager")
        controler("le bord passe à droite avec Stage Manager", surfaces().contains { $0.midX > ecran.frame.midX })
        stageManager(false)
        return bilan()
    }

    /// Une app masquée avec ⌘H, puis la même qui ne répond plus.
    private static func masquerEtBloquer() {
        guard let calculette = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator").first,
              let f = service.fenetresVisibles().first(where: { $0.pid == calculette.processIdentifier }) else {
            return controler("trouver la calculette", false)
        }
        let pid = f.pid
        func masquees() -> [Fenetre] { service.fenetresAilleurs().filter { $0.pid == pid } }
        calculette.hide()
        controler("⌘H retire la fenêtre de l'écran", calculette.isHidden && !visible(f))
        print("app masquée, avant sa réponse : \(masquees().map { ($0.identifiant ?? 0, $0.titre ?? "", $0.cadre) }), bureau \(String(describing: f.identifiant.flatMap(Bureaux.espace)))")
        controler("la fenêtre masquée reste dans la liste", masquees().contains { $0.identifiant == f.identifiant && $0.masquee })
        var liste: [Fenetre]?
        service.completer(service.fenetresVisibles() + service.fenetresAilleurs()) { liste = $0 }
        controler("elle y est une seule fois", liste?.filter { $0.pid == pid }.map(\.identifiant) == [f.identifiant])
        touche(kVK_Space, [.maskControl, .maskAlternate])
        Verification.attendre(2)
        Verification.photographier("16c-app-masquee")
        touche(kVK_Escape, [])
        Verification.attendre(1)
        if let masquee = masquees().first(where: { $0.identifiant == f.identifiant }) { service.basculer(vers: masquee) }
        controler("la choisir la réaffiche devant", !calculette.isHidden && devant()?.identifiant == f.identifiant)
        controler("elle n'est plus indiquée masquée", masquees().isEmpty)

        // Un panneau en pause : seuls le rangement et son message sont essayés.
        let panneau = Panneau(service: service)
        panneau.mettreEnPause(true)
        let autre = service.fenetresVisibles().first { $0.pid != pid && $0.app == "TextEdit" }
        controler("trouver une fenêtre d'une autre app", autre != nil)
        kill(pid, SIGSTOP)
        var ordre: [String] = []
        service.completer(service.fenetresVisibles()) { _ in ordre.append("lecture") }
        if let autre { service.agir(.reduire(false), sur: autre) { _ in ordre.append("action") } }
        controler("une app bloquée ne retarde pas les autres", ordre == ["action", "lecture"])
        print("  ordre des réponses : \(ordre)")
        Message.partage.cacher()
        panneau.rangerActive(.gauche)
        controler("rien n'est annoncé avant la réponse", Message.partage.phrase == nil)
        controler("un rangement qui échoue le dit", Message.partage.phrase?.hasPrefix("Rangement impossible") == true)
        Verification.photographier("16d-rangement-impossible")
        kill(pid, SIGCONT)
        Verification.attendre(2)
        Message.partage.cacher()
        panneau.rangerActive(.gauche)
        controler("un rangement réussi l'annonce", Message.partage.phrase?.hasSuffix("rangée à gauche") == true)
        Message.partage.cacher()
    }

    /// Panneau ouvert : la sélection reste sur la fenêtre choisie quand la liste change, et une nouvelle fenêtre reçoit son image.
    private static func panneauOuvert(_ dossier: String) {
        guard let ecran = NSScreen.screens.first else { return }
        // Ouvert à la souris, pointeur dedans : au clavier, il se replie dès qu'une autre app prend la main.
        Verification.deplacerSouris(200, ecran.frame.maxY - ecran.visibleFrame.midY)
        Verification.attendre(0.2)
        let panneau = Panneau(service: service)
        Lentille.redressements = 0
        panneau.ouvrir(auClavier: false)
        Verification.attendrePanneau(panneau, ouvert: true)
        if let ligne = panneau.premiereLigne {
            Verification.deplacerSouris(ligne.cadre.midX, ecran.frame.maxY - ligne.cadre.midY)
            Verification.attendre(0.3)
            panneau.survoler(ligne.cle)
        }
        controler("la sélection est sur la fenêtre choisie à l'ouverture", panneau.selectionEnPlace)
        let calculette = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator").first
        calculette?.hide()
        Verification.attendre(2)
        controler("elle y reste quand une app est masquée", panneau.selectionEnPlace)
        Verification.photographier("16e-selection-apres-masquage")
        calculette?.unhide()
        Verification.attendre(1.5)
        controler("elle y reste quand l'app revient", panneau.selectionEnPlace)
        print("  sélections redressées : \(Lentille.redressements)")
        controler("le panneau reste ouvert pendant ces changements", panneau.estOuvert)

        // Ouverte sans passer devant : macOS n'annonce aucun changement d'app.
        let arrivee = URL(fileURLWithPath: "\(dossier)/Arrivee.txt")
        try? "arrivee".write(to: arrivee, atomically: true, encoding: .utf8)
        let reglages = NSWorkspace.OpenConfiguration()
        reglages.activates = false
        NSWorkspace.shared.open([arrivee], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: reglages)
        controler("une fenêtre apparue panneau ouvert est listée", panneau.cleDuTitre("Arrivee") != nil)
        controler("elle reçoit son aperçu", panneau.cleDuTitre("Arrivee").map(panneau.aUnApercu) == true)
        controler("la sélection suit toujours la fenêtre choisie", panneau.selectionEnPlace)
        Verification.photographier("16f-fenetre-apparue")
        panneau.mettreEnPause(true)
        Verification.deplacerSouris(700, 40)
        Verification.attendre(1)

        guard let f = devant() else { return controler("une fenêtre pour l'aperçu", false) }
        let apercu = ApercuBureau()
        func montrer() { apercu.montrer(f, toutes: service.fenetresVisibles(), sur: ecran, eviter: NSRect(x: 0, y: 0, width: 400, height: 400)) }
        // La durée d'une capture varie d'un Mac à l'autre. Fermé aussitôt, l'image arrive forcément après ;
        // les autres délais tombent pendant la capture, ou juste après.
        for delai in [0, 0.02, 0.1, 0.3] {
            montrer()
            if delai > 0 { Verification.attendre(delai) }
            print("  fermé après \(delai) s : bureau capturé \(apercu.gardeLeBureau), aperçu affiché \(apercu.visible)")
            apercu.cacher()
            Verification.attendre(2)
            controler("fermé après \(delai) s, l'aperçu ne garde pas l'image du bureau", !apercu.gardeLeBureau && !apercu.visible)
        }
        montrer()
        controler("l'aperçu suivant s'affiche", apercu.visible && apercu.gardeLeBureau)
        apercu.cacher()
        controler("fermé, il oublie l'image du bureau", !apercu.gardeLeBureau)
        Verification.attendre(1)
    }

    private static func bilan() -> Bool {
        print("échecs : \(echecs)")
        return echecs.isEmpty
    }

    private static func controler(_ nom: String, _ condition: @autoclosure () -> Bool) {
        let reussi = Verification.attendreQue(condition)
        print("\(reussi ? "✓" : "✗") \(nom)")
        if !reussi { echecs.append(nom) }
    }

    private static func devant() -> Fenetre? { service.fenetresVisibles().first }
    private static func visible(_ f: Fenetre) -> Bool { service.fenetresVisibles().contains { $0.identifiant == f.identifiant } }

    private static func proche(_ a: Cadre?, _ b: Cadre) -> Bool {
        guard let a else { return false }
        let ecart = max(abs(a.x - b.x), abs(a.y - b.y), abs(a.largeur - b.largeur), abs(a.hauteur - b.hauteur))
        if ecart > 3 { print("  obtenu \(a), voulu \(b)") }
        return ecart <= 3
    }

    private static func agir(_ action: ServiceFenetres.Action, _ f: Fenetre) -> Bool {
        var resultat: Bool?
        service.agir(action, sur: f) { resultat = $0 }
        Verification.attendreQue { resultat != nil }
        return resultat == true
    }

    /// Surfaces visibles de l'app installée, marges du verre comprises.
    private static func surfaces() -> [CGRect] {
        let pids = NSRunningApplication.runningApplications(withBundleIdentifier: Identite.identifiant).map(\.processIdentifier)
            .filter { $0 != ProcessInfo.processInfo.processIdentifier }
        let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return infos.compactMap { i in
            guard let pid = i[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  let c = i[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: c)
        }
        // L'ombrage du sélecteur couvre tout l'écran : il ne compte pas.
        .filter { r in r.height > 60 && !NSScreen.screens.contains { $0.frame.size == r.size } }
    }

    private static func panneauOuvert(_ ecran: NSScreen) -> Bool {
        surfaces().contains { $0.width > 400 && $0.minX >= -Flottante.marge && $0.maxX <= ecran.frame.width + Flottante.marge }
    }

    private static func selecteurOuvert() -> Bool { surfaces().contains { $0.width > 500 && $0.height > 200 } }

    /// Clique sur l'icône de la barre des menus.
    private static func ouvrirMenu() {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: Identite.identifiant).map(\.processIdentifier)
            .first(where: { $0 != ProcessInfo.processInfo.processIdentifier }) else { return }
        var barre: CFTypeRef?, icones: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), "AXExtrasMenuBar" as CFString, &barre) == .success, let barre,
              AXUIElementCopyAttributeValue(barre as! AXUIElement, kAXChildrenAttribute as CFString, &icones) == .success,
              let icone = (icones as? [AXUIElement])?.first else { return controler("trouver l'icône du menu", false) }
        var position: CFTypeRef?
        AXUIElementCopyAttributeValue(icone, kAXPositionAttribute as CFString, &position)
        var p = CGPoint.zero
        if let position { AXValueGetValue(position as! AXValue, .cgPoint, &p) }
        Verification.cliquer(p.x + 12, p.y + 12)
    }

    /// Un vrai clavier ajoute ces deux marques aux flèches.
    private static let fleche: CGEventFlags = [.maskControl, .maskAlternate, .maskSecondaryFn, .maskNumericPad]
    private static let source = CGEventSource(stateID: .hidSystemState)

    private static func touche(_ code: Int, _ drapeaux: CGEventFlags) {
        for bas in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: bas)
            e?.flags = drapeaux
            e?.post(tap: .cghidEventTap)
            Verification.attendre(0.05)
        }
    }

    private static func modificateur(_ bas: Bool) {
        let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Option), keyDown: bas)
        e?.flags = bas ? .maskAlternate : []
        e?.post(tap: .cghidEventTap)
        Verification.attendre(0.1)
    }

    private static func pleinEcran(_ f: Fenetre, _ oui: Bool) {
        let app = AXUIElementCreateApplication(f.pid)
        var principale: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &principale) == .success, let principale else { return }
        AXUIElementSetAttributeValue(principale as! AXUIElement, "AXFullScreen" as CFString, oui ? kCFBooleanTrue : kCFBooleanFalse)
    }

    private static func stageManager(_ oui: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        p.arguments = ["write", "com.apple.WindowManager", "GloballyEnabled", "-bool", oui ? "true" : "false"]
        try? p.run()
        p.waitUntilExit()
    }
}
#endif
