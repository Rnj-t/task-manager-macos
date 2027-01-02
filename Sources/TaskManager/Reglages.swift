import AppKit
import Noyau

/// Fenêtre de verre ordinaire : déplaçable, elle passe derrière les autres comme n'importe quelle fenêtre.
class FenetreVerre: Flottante {
    /// Taille du contenu, aux mesures du design.
    private let base: NSSize

    init(contenu: NSView, rayon: CGFloat, titre: String) {
        base = contenu.frame.size
        // Dès la création : retirer `.nonactivatingPanel` ensuite ne suffit pas, un clic n'activerait pas l'app.
        super.init(niveau: .normal, style: .borderless)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        title = titre
        vitrer(contenu, rayon: rayon)
        let zone = NSScreen.main?.visibleFrame ?? .zero
        echelle = echellePossible(NSScreen.main)
        let taille = base * echelle
        cadreVerre = NSRect(x: (zone.midX - taille.width / 2).rounded(), y: (zone.midY - taille.height / 2).rounded(),
                            width: taille.width, height: taille.height)
        NotificationCenter.default.addObserver(self, selector: #selector(ajuster), name: Preferences.changement, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(ecranChange), name: NSWindow.didChangeScreenNotification, object: self)
    }

    private func echellePossible(_ ecran: NSScreen?) -> CGFloat {
        let zone = ecran?.visibleFrame ?? .zero
        return CGFloat(Taille.limiter(Double(Preferences.partagees.echelle(sur: ecran)), largeur: base.width, hauteur: base.height,
                               dans: (zone.width - 40, zone.height - 40)))
    }

    /// Glissée sur un autre écran, la fenêtre prend sa taille une fois le bouton relâché.
    @objc private func ecranChange() {
        guard isVisible else { return }
        guard NSEvent.pressedMouseButtons == 0 else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.ecranChange() }
            return
        }
        ajuster()
    }

    /// Suit la taille choisie. La fenêtre grandit autour du pointeur, pour que le réglage reste dessous.
    @objc private func ajuster() {
        guard let ecran = screen ?? NSScreen.main else { return }
        let zone = ecran.visibleFrame, nouvelle = echellePossible(ecran)
        guard nouvelle != echelle else { return }
        let avant = cadreVerre, taille = base * nouvelle
        let souris = NSEvent.mouseLocation
        let point = avant.contains(souris) ? souris : NSPoint(x: avant.midX, y: avant.midY)
        let x = point.x - (point.x - avant.minX) / avant.width * taille.width
        let y = point.y - (point.y - avant.minY) / avant.height * taille.height
        echelle = nouvelle
        cadreVerre = NSRect(x: max(zone.minX, min(x, zone.maxX - taille.width)).rounded(),
                            y: max(zone.minY, min(y, zone.maxY - taille.height)).rounded(), width: taille.width, height: taille.height)
    }

    func montrer() {
        if !isVisible { apparaitre() }
        makeKeyAndOrderFront(nil)
        // macOS peut refuser l'activation d'une app sans icône dans le Dock : la fenêtre passe quand même devant.
        orderFrontRegardless()
        NSApp.activate()
        insister()
    }

    /// Une demande est parfois ignorée, et les contrôles de macOS restent gris tant que l'app n'est pas active.
    /// On la répète donc pendant l'ouverture, puis on s'arrête pour ne pas reprendre la main à une autre app.
    private func insister(_ essai: Int = 0) {
        let delais = [0.05, 0.1, 0.15, 0.2, 0.3]
        guard essai < delais.count else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delais[essai]) { [weak self] in
            guard let self, isVisible, !NSApp.isActive else { return }
            NSApp.activate(ignoringOtherApps: true)
            makeKeyAndOrderFront(nil)
            insister(essai + 1)
        }
    }
}

/// Réglages de l'app : les cinq rubriques du design, et la taille.
final class Reglages: NSObject {
    enum Rubrique: Int, CaseIterable {
        case general, apparence, taille, raccourcis, apps, droits

        var nom: String { ["Général", "Apparence", "Taille", "Raccourcis", "Apps", "Autorisations"][rawValue] }
        var icone: String { ["slider.horizontal.3", "drop", "textformat.size", "keyboard", "square.grid.2x2", "checkmark.shield"][rawValue] }
    }

    private var fenetre: FenetreVerre?
    private var contenu: ContenuReglages?
    private var minuterie: Timer?
    private var observateur: NSObjectProtocol?
    private var observateurEcrans: NSObjectProtocol?
    private var observateurMaj: NSObjectProtocol?

    func ouvrir(_ rubrique: Rubrique = .general) {
        if fenetre == nil {
            let c = ContenuReglages()
            c.fermer = { [weak self] in self?.fermer() }
            let f = FenetreVerre(contenu: c, rayon: 28, titre: "Réglages de Task Manager")
            f.surTouche = { [weak self, weak c] e in
                if c?.enregistrer(e) == true { return true }
                if e.keyCode == 53 || (e.modifierFlags.contains(.command) && e.charactersIgnoringModifiers == "w") { self?.fermer(); return true }
                return false
            }
            contenu = c
            fenetre = f
            observateurEcrans = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak c] _ in c?.preferencesChangees() }
            observateur = NotificationCenter.default.addObserver(forName: Preferences.changement, object: nil, queue: .main) { [weak c] _ in
                c?.preferencesChangees()
            }
            observateurMaj = NotificationCenter.default.addObserver(forName: Updater.changement, object: nil, queue: .main) { [weak c] _ in
                c?.majChangee()
            }
            // Une autorisation donnée dans Réglages Système apparaît ici sans rien faire.
            minuterie = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak c] _ in c?.verifierDroits() }
        }
        contenu?.montrer(rubrique)
        fenetre?.montrer()
        fenetre?.makeFirstResponder(contenu?.rubriques)
    }

    func fermer() {
        minuterie?.invalidate()
        minuterie = nil
        if let observateur { NotificationCenter.default.removeObserver(observateur) }
        observateur = nil
        if let observateurEcrans { NotificationCenter.default.removeObserver(observateurEcrans) }
        observateurEcrans = nil
        if let observateurMaj { NotificationCenter.default.removeObserver(observateurMaj) }
        observateurMaj = nil
        fenetre?.orderOut(nil)
        fenetre = nil
        contenu = nil
    }

    /// Pour les vérifications automatiques.
    var cadre: NSRect? { fenetre?.cadreVerre }

    static func confirmation() -> NSAlert {
        let alerte = NSAlert()
        alerte.icon = Icone.image(64)
        alerte.messageText = "Désinstaller Task Manager ?"
        alerte.informativeText = "L'app ira à la corbeille. Ses réglages, ses autorisations et son ouverture au démarrage seront supprimés."
        alerte.addButton(withTitle: "Désinstaller").hasDestructiveAction = true
        alerte.addButton(withTitle: "Annuler").keyEquivalent = "\u{1b}"
        return alerte
    }

    static func desinstaller() {
        guard confirmation().runModal() == .alertFirstButtonReturn else { return }
        if let erreur = Desinstallation.lancer() {
            avertir("La désinstallation n'a pas démarré.", erreur)
        }
    }

    static func avertir(_ message: String, _ detail: String) {
        let alerte = NSAlert()
        alerte.messageText = message
        alerte.informativeText = detail
        alerte.runModal()
    }
}

private final class ContenuReglages: VueRetournee, NSTableViewDataSource, NSTableViewDelegate {
    var fermer: () -> Void = {}
    private var rubrique = Reglages.Rubrique.general
    private let colonne = VueRetournee()
    /// Liste latérale de macOS. Elle garde le clavier, pour rester dans la couleur du système.
    let rubriques = NSTableView()
    private let page = VueRetournee()
    private var enregistrement: ActionClavier?
    private var mot = ""
    private var droits: [Bool] = []
    private var y: CGFloat = 0
    /// La page Général a plus de lignes que les autres.
    private var hauteurLigne: CGFloat { rubrique == .general ? 51 : 58 }
    private let prefs = Preferences.partagees

    private static let gauche: CGFloat = 208
    private static let utile: CGFloat = 780 - 208 - 56

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 780, height: 540))
        colonne.frame = NSRect(x: 0, y: 0, width: Self.gauche, height: 540)
        page.frame = NSRect(x: Self.gauche + 28, y: 0, width: Self.utile, height: 540)
        addSubview(colonne)
        addSubview(page)
        addSubview(separateur(NSRect(x: Self.gauche - 1, y: 0, width: 1, height: 540)))
        construireMenu()
    }

    required init?(coder: NSCoder) { nil }

    func montrer(_ r: Reglages.Rubrique) {
        rubrique = r
        enregistrement = nil
        mot = ""
        rubriques.selectRowIndexes([r.rawValue], byExtendingSelection: false)
        dessinerPage()
    }

    func preferencesChangees() {
        // Le curseur de teinte se met à jour seul : reconstruire la page couperait le glissement.
        if rubrique != .apparence { redessinerBientot() } else {
            interAuto?.state = prefs.teinteAuto ? .on : .off
            choixFond?.selectedSegment = prefs.fondNoir ? 1 : 0
        }
    }

    private var travail: DispatchWorkItem?

    /// Laisse d'abord le contrôle touché finir son animation : la page refaite en montre un neuf.
    private func redessinerBientot() {
        travail?.cancel()
        let t = DispatchWorkItem { [weak self] in self?.dessinerPage() }
        travail = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: t)
    }

    private weak var interAuto: InterrupteurMac?
    private weak var choixFond: SegmentsMac?

    func majChangee() { if rubrique == .general { dessinerPage() } }

    func verifierDroits() {
        guard rubrique == .droits else { return }
        let actuels = Autorisations.appsOuvertes().map(\.autorisee) + [Apercus.autorises]
        if actuels != droits { dessinerPage() }
    }

    private func construireMenu() {
        for (i, type) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let b = NSWindow.standardWindowButton(type, for: [.titled, .closable, .miniaturizable, .resizable]) else { continue }
            b.setFrameOrigin(NSPoint(x: 20 + CGFloat(i) * 22, y: 27 - b.frame.height / 2))
            b.isEnabled = type == .closeButton
            if type == .closeButton {
                b.target = self
                b.action = #selector(presserFermer)
                b.setAccessibilityLabel("Fermer les réglages")
            }
            colonne.addSubview(b)
        }
        rubriques.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("rubrique")))
        rubriques.headerView = nil
        rubriques.style = .sourceList
        rubriques.backgroundColor = .clear
        rubriques.rowHeight = 38
        rubriques.intercellSpacing = NSSize(width: 0, height: 4)
        rubriques.allowsEmptySelection = false
        rubriques.focusRingType = .none
        rubriques.setAccessibilityLabel("Rubriques")
        rubriques.dataSource = self
        rubriques.delegate = self
        rubriques.frame = NSRect(x: 4, y: 52, width: Self.gauche - 9, height: CGFloat(Reglages.Rubrique.allCases.count) * 42)
        colonne.addSubview(rubriques)
        rubriques.sizeLastColumnToFit()
    }

    @objc private func presserFermer() { fermer() }

    func numberOfRows(in tableView: NSTableView) -> Int { Reglages.Rubrique.allCases.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let r = Reglages.Rubrique.allCases[row]
        // Texte et icône sont confiés à la cellule : macOS les passe en blanc sur la ligne choisie.
        let cellule = NSTableCellView(frame: NSRect(x: 0, y: 0, width: 170, height: 38))
        let image = NSImageView(frame: NSRect(x: 4, y: 10, width: 18, height: 18))
        image.image = symbole(r.icone, taille: 14)
        let nom = texte(r.nom, taille: 14, graisse: .semibold, couleur: .labelColor)
        nom.frame = NSRect(x: 32, y: 10, width: 134, height: 19)
        cellule.addSubview(image)
        cellule.addSubview(nom)
        cellule.imageView = image
        cellule.textField = nom
        return cellule
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let r = Reglages.Rubrique(rawValue: rubriques.selectedRow), r != rubrique else { return }
        montrer(r)
    }

    // MARK: Pages

    private func dessinerPage() {
        travail?.cancel()
        page.subviews.forEach { $0.removeFromSuperview() }
        let titre = texte(rubrique.nom, taille: 22, graisse: .bold)
        titre.frame = NSRect(x: 0, y: 22, width: Self.utile, height: 28)
        page.addSubview(titre)
        y = 62
        switch rubrique {
        case .general: general()
        case .apparence: apparence()
        case .taille: taille()
        case .raccourcis: raccourcis()
        case .apps: apps()
        case .droits: autorisations()
        }
    }

    private func ligne(_ titre: String, _ note: String = "", h voulue: CGFloat? = nil, icone: NSImage? = nil, controle: NSView? = nil, dans parent: NSView? = nil) {
        let parent = parent ?? page, h = voulue ?? hauteurLigne
        let x: CGFloat = icone == nil ? 0 : 44
        if let icone {
            let v = NSImageView(frame: NSRect(x: 0, y: y + (h - 32) / 2, width: 32, height: 32))
            v.image = icone
            v.imageScaling = .scaleProportionallyUpOrDown
            parent.addSubview(v)
        }
        let largeur = Self.utile - x - (controle.map { $0.frame.width + 12 } ?? 0)
        let t = texte(titre, taille: 14, graisse: .semibold)
        t.frame = NSRect(x: x, y: note.isEmpty ? y + h / 2 - 10 : y + h / 2 - 19, width: largeur, height: 19)
        parent.addSubview(t)
        if !note.isEmpty {
            let n = texte(note, taille: 12.5, couleur: Theme.encreDouce)
            n.frame = NSRect(x: x, y: y + h / 2 + 2, width: largeur, height: 17)
            n.toolTip = note
            parent.addSubview(n)
        }
        if let controle {
            controle.setFrameOrigin(NSPoint(x: Self.utile - controle.frame.width, y: y + (h - controle.frame.height) / 2))
            parent.addSubview(controle)
        }
        parent.addSubview(separateur(NSRect(x: 0, y: y + h - 1, width: Self.utile, height: 1)))
        y += h
    }

    private func pied(_ phrase: String) {
        let p = NSTextField(wrappingLabelWithString: phrase)
        p.font = .systemFont(ofSize: 13)
        p.textColor = Theme.encreDouce
        p.isSelectable = false
        p.frame = NSRect(x: 0, y: min(y + 12, 478), width: Self.utile, height: 54)
        page.addSubview(p)
    }

    private func general() {
        ligne("Ouvrir à la connexion", controle: InterrupteurMac(OuvertureAuDemarrage.active, description: "Ouvrir à la connexion") { [weak self] oui in
            if let erreur = OuvertureAuDemarrage.regler(oui) {
                Reglages.avertir("L'ouverture au démarrage n'a pas pu être modifiée.", erreur)
            }
            self?.redessinerBientot()
        })
        choixEcran()
        let reel = Ecrans.place()?.bord ?? prefs.cote
        let occupe = reel == prefs.cote ? "" : prefs.cote == .gauche && Bureaux.stageManager ? "Stage Manager occupe la gauche : le panneau est à droite"
            : "Ce côté est pris : le panneau est à \(reel == .gauche ? "gauche" : "droite")"
        ligne("Bord de l’écran", occupe, controle: SegmentsMac(["Gauche", "Droite"], choisi: prefs.cote == .gauche ? 0 : 1, description: "Bord de l’écran") {
            [prefs] in prefs.cote = $0 == 0 ? .gauche : .droite
        })
        ligne("Poussée pour ouvrir", prefs.reglette.auSurvol ? "Sans effet : le survol suffit" : "",
              controle: SegmentsMac(["Légère", "Moyenne", "Ferme"], choisi: prefs.poussee, description: "Poussée pour ouvrir") { [prefs] in prefs.poussee = $0 })
        let notes: [Reglette: String] = [
            .efface: "Un trait fin sous une fenêtre", .toujours: "Toujours au premier plan",
            .bord: "Le bord du panneau dépasse", .cachee: "Rien à l’écran, survolez le bord",
        ]
        ligne("Réglette", notes[prefs.reglette] ?? "", controle: SegmentsMac(
            ["S’efface", "Visible", "Bord", "Cachée"], choisi: Reglette.allCases.firstIndex(of: prefs.reglette) ?? 2, description: "Réglette"
        ) { [prefs] in prefs.reglette = Reglette.allCases[$0] })
        ligne("Confirmer avant de fermer une fenêtre", controle: InterrupteurMac(prefs.confirmerFermeture, description: "Confirmer avant de fermer une fenêtre") {
            [prefs] in prefs.confirmerFermeture = $0
        })
        ligne("Déplacer le curseur", "Vers la fenêtre choisie, en son centre", controle: SegmentsMac(
            ["Jamais", "Autre écran", "Toujours"], choisi: SuiviCurseur.allCases.firstIndex(of: prefs.suiviCurseur) ?? 1,
            description: "Déplacer le curseur vers la fenêtre choisie"
        ) { [prefs] in prefs.suiviCurseur = SuiviCurseur.allCases[$0] })
        miseAJour()
        let version = texte("Task Manager \(Updater.version) (\(Updater.build))", taille: 12.5, couleur: Theme.encreDouce)
        version.frame = NSRect(x: 0, y: 491, width: 200, height: 17)
        page.addSubview(version)
        page.addSubview(BoutonMac(frame: NSRect(x: Self.utile - 128, y: 482, width: 128, height: 34), titre: "Désinstaller…", destructif: true,
                                  description: "Désinstaller Task Manager") {
            Reglages.desinstaller()
        })
    }

    private func miseAJour() {
        let maj = Updater.partage
        var note = "Cherchées sur GitHub, installées quand l’app ne sert pas"
        var bouton: (titre: String, action: () -> Void)? = ("Rechercher", { maj.check() })
        switch maj.state {
        case .idle: break
        case .checking: note = "Recherche en cours…"; bouton = nil
        case .upToDate: note = "Vous avez la dernière version"
        case .ready(let version): note = "Version \(version) prête à installer"; bouton = ("Installer", { maj.install() })
        case .failed(let message): note = message
        }
        ligne("Mises à jour automatiques", note, controle: InterrupteurMac(prefs.majAuto, description: "Mises à jour automatiques") {
            [prefs] in prefs.majAuto = $0
        })
        if let bouton {
            page.addSubview(BoutonMac(frame: NSRect(x: Self.utile - 128 - 10 - 116, y: 482, width: 116, height: 34), titre: bouton.titre,
                                      description: "\(bouton.titre) la mise à jour", action: bouton.action))
        }
    }

    private func choixEcran() {
        var choix = [(identifiant: "", nom: "Automatique")] + Ecrans.noms()
        var note = "Le panneau s’ouvre là où vous touchez le bord"
        if !prefs.ecran.isEmpty {
            if Ecrans.choisi == nil {
                choix.append((prefs.ecran, prefs.nomEcran.isEmpty ? "Écran débranché" : prefs.nomEcran))
                note = "Débranché : un autre écran le remplace en attendant"
            } else {
                note = "Le panneau et le sélecteur s’affichent ici"
            }
        }
        let menu = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 210, height: 30), pullsDown: false)
        // Ajout direct : addItem(withTitle:) retirerait un nom en double.
        for c in choix { menu.menu?.addItem(NSMenuItem(title: c.nom, action: nil, keyEquivalent: "")) }
        menu.selectItem(at: choix.firstIndex { $0.identifiant == prefs.ecran } ?? 0)
        menu.setAccessibilityLabel("Écran")
        menu.target = self
        menu.action = #selector(ecranChoisi)
        ecransProposes = choix
        ligne("Écran", note, controle: menu)
    }

    private var ecransProposes: [(identifiant: String, nom: String)] = []

    @objc private func ecranChoisi(_ menu: NSPopUpButton) {
        guard ecransProposes.indices.contains(menu.indexOfSelectedItem) else { return }
        let c = ecransProposes[menu.indexOfSelectedItem]
        // Le menu doit se refermer avant que la page soit redessinée.
        DispatchQueue.main.async { [prefs] in prefs.choisirEcran(c.identifiant, nom: c.nom) }
    }

    private func apparence() {
        let t = texte("Teinte du verre", taille: 14, graisse: .semibold)
        t.frame = NSRect(x: 0, y: y + 10, width: 300, height: 19)
        page.addSubview(t)
        let controle = ControleTeinte(largeur: Self.utile)
        controle.setFrameOrigin(NSPoint(x: 0, y: y + 38))
        page.addSubview(controle)
        y += 160
        page.addSubview(separateur(NSRect(x: 0, y: y - 1, width: Self.utile, height: 1)))
        let auto = InterrupteurMac(prefs.teinteAuto, description: "Teinte d’origine") { [prefs] in prefs.teinteAuto = $0 }
        interAuto = auto
        ligne("Suivre le réglage de macOS", controle: auto)
        let fond = SegmentsMac(["Verre", "Noir uni"], choisi: prefs.fondNoir ? 1 : 0, description: "Fond") { [prefs] in prefs.fondNoir = $0 == 1 }
        choixFond = fond
        ligne("Fond", "Le noir uni retire le verre et demande moins de calculs", controle: fond)
        ligne("Sélection des fenêtres", "Dans le panneau et ⌥Tab", controle: SegmentsMac(
            ["Reflet", "Mise au point", "Contour fin"], choisi: StyleSelection.allCases.firstIndex(of: prefs.styleSelection) ?? 0,
            description: "Sélection des fenêtres"
        ) { [prefs] in prefs.styleSelection = StyleSelection.allCases[$0] })
        ligne("Animations", "Toujours sobres si macOS réduit les animations",
              controle: SegmentsMac(["Normales", "Sobres"], choisi: prefs.animationsSobres ? 1 : 0, description: "Animations") { [prefs] in
            prefs.animationsSobres = $0 == 1
        })
    }

    private func taille() {
        ligne("Même taille sur tous les écrans", controle: InterrupteurMac(!prefs.tailleParEcran, description: "Même taille sur tous les écrans") {
            [prefs] in prefs.tailleParEcran = !$0
        })
        func choix(_ titre: String, _ note: String, _ valeur: Int, _ action: @escaping (Int) -> Void) {
            ligne(titre, note, controle: SegmentsMac(
                Taille.choix.map { "\($0) %" }, choisi: Taille.choix.firstIndex(of: valeur) ?? 0, description: "Taille, \(titre)"
            ) { action(Taille.choix[$0]) })
        }
        if prefs.tailleParEcran {
            for (ecran, e) in zip(NSScreen.screens, Ecrans.noms()) {
                choix(e.nom, "\(Int(ecran.frame.width)) × \(Int(ecran.frame.height))", prefs.taille(sur: ecran)) {
                    [prefs] in prefs.choisirTaille($0, sur: e.identifiant)
                }
            }
        } else {
            choix("Tous les écrans", "", prefs.taille) { [prefs] in prefs.taille = $0 }
        }
        pied("La taille change le panneau, le sélecteur et les fenêtres de Task Manager. Le menu de la barre des menus garde celle de macOS.")
    }

    private func raccourcis() {
        for a in ActionClavier.allCases {
            let actif = enregistrement == a
            let b = BoutonMac(frame: NSRect(x: 0, y: 0, width: 132, height: 32), titre: actif ? "Tapez…" : a.lisible, principal: actif, description: "\(a.nom), \(a.lisible). Modifier") { [weak self] in
                self?.enregistrement = a
                self?.mot = ""
                self?.dessinerPage()
            }
            ligne(a.nom, h: 54, controle: b)
        }
        pied(!mot.isEmpty ? mot : enregistrement != nil ? "Tapez la nouvelle combinaison, ou Échap pour annuler." : "Cliquez sur un raccourci pour le changer.")
    }

    /// Enregistre une combinaison : au moins une touche de commande, et aucune déjà prise.
    func enregistrer(_ e: NSEvent) -> Bool {
        guard let action = enregistrement else { return false }
        defer { dessinerPage() }
        guard e.keyCode != 53 else { enregistrement = nil; mot = ""; return true }
        var c = Combinaison(evenement: e)
        guard !c.symbolesModificateurs.replacingOccurrences(of: "⇧", with: "").isEmpty else {
            mot = "Ajoutez ⌃, ⌥ ou ⌘ à la combinaison."
            return true
        }
        let chiffre = Raccourcis.chiffres.contains(c.touche)
        if action == .aller {
            guard chiffre else { mot = "Terminez par un chiffre : il désigne la fenêtre."; return true }
            c.touche = Raccourcis.chiffres[0]
        }
        let prise = ActionClavier.allCases.first { autre in
            guard autre != action else { return false }
            let a = autre.combinaison
            if autre == .aller { return chiffre && a.modificateurs == c.modificateurs }
            if action == .aller { return a.modificateurs == c.modificateurs && Raccourcis.chiffres.contains(a.touche) }
            return a == c
        }
        if let prise {
            mot = "\(c.lisible) sert déjà à « \(prise.nom) »."
            return true
        }
        enregistrement = nil
        mot = ""
        action.combinaison = c
        return true
    }

    private func apps() {
        let liste = VueRetournee()
        let debut = y
        y = 0
        for (app, identifiant, _) in Autorisations.appsOuvertes() {
            ligne(app.localizedName ?? identifiant, icone: app.icon, controle: InterrupteurMac(
                !prefs.appsIgnorees.contains(identifiant), description: app.localizedName ?? identifiant
            ) { [prefs] oui in
                var i = prefs.appsIgnorees
                if oui { i.remove(identifiant) } else { i.insert(identifiant) }
                prefs.appsIgnorees = i
            }, dans: liste)
        }
        poserListe(liste, debut: debut, maximum: 400)
        pied("Une app désactivée disparaît de la réglette, du panneau et du sélecteur.")
    }

    private func poserListe(_ liste: VueRetournee, debut: CGFloat, maximum: CGFloat) {
        liste.frame = NSRect(x: 0, y: 0, width: Self.utile, height: y)
        let d = NSScrollView(frame: NSRect(x: 0, y: debut, width: Self.utile, height: min(y, maximum)))
        d.drawsBackground = false
        d.documentView = liste
        d.hasVerticalScroller = y > maximum
        d.autohidesScrollers = true
        page.addSubview(d)
        y = debut + d.frame.height
    }

    private func autorisations() {
        let liste = Autorisations.appsOuvertes()
        droits = liste.map(\.autorisee) + [Apercus.autorises]
        let manque = liste.filter { !$0.autorisee }
        let bilan = manque.isEmpty ? "Toutes les apps ouvertes" : "\(liste.count - manque.count) apps sur \(liste.count) autorisées"
        ligne(Autorisations.parApp ? "Ignorer les protections du système et des apps" : "Accessibilité", "Pour activer, réduire et ranger. " + bilan, h: 66,
              controle: manque.isEmpty ? Autorisee() : lien("Ouvrir…") { Autorisations.ouvrirReglagesSysteme() })
        if !manque.isEmpty {
            let vue = VueRetournee()
            let debut = y
            y = 0
            for (app, identifiant, _) in manque {
                ligne(app.localizedName ?? identifiant, "Visible, mais Task Manager ne peut pas agir dessus", h: 62, icone: app.icon,
                      controle: lien("Autoriser…") { Autorisations.demander(pour: identifiant) }, dans: vue)
            }
            poserListe(vue, debut: debut, maximum: 248)
        }
        let capture = Apercus.autorises
        ligne("Enregistrement de l’écran", capture ? "Pour afficher les aperçus" : "Aperçus désactivés, icônes et titres seulement", h: 66,
              controle: capture ? Autorisee() : lien("Autoriser…") { Apercus.demander() })
        pied(Autorisations.parApp
            ? "Avec « Choisir des apps », l’accès complet au Mac est inutile. Si une app reste à autoriser après votre choix, fermez-la puis rouvrez-la. Sans autorisation, choisir une fenêtre ouvre quand même son app."
            : "Ces accès se donnent dans Réglages Système › Confidentialité et sécurité.")
    }

    private func lien(_ titre: String, _ action: @escaping () -> Void) -> NSView {
        BoutonMac(frame: NSRect(x: 0, y: 0, width: 108, height: 32), titre: titre, description: titre, action: action)
    }
}

private final class Autorisee: VueRetournee {
    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 92, height: 20))
        let coche = NSImageView(frame: NSRect(x: 0, y: 2, width: 16, height: 16))
        coche.image = symbole("checkmark", taille: 13, graisse: .semibold)
        coche.contentTintColor = Theme.encre
        let mot = texte("Autorisée", taille: 14, graisse: .semibold)
        mot.frame = NSRect(x: 22, y: 0, width: 72, height: 19)
        addSubview(coche)
        addSubview(mot)
    }

    required init?(coder: NSCoder) { nil }
}
