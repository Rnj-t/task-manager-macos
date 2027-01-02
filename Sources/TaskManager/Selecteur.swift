import AppKit
import Carbon.HIToolbox
import Noyau

/// Grille centrale ouverte avec ⌥Tab : on garde ⌥ enfoncée, on avance avec Tab, on relâche pour choisir.
final class Selecteur: NSObject, NSWindowDelegate {
    private let service: ServiceFenetres
    private let apercus = Apercus()
    private var fenetre: Flottante?
    private var ombrage: Ombrage?
    private var contenu: ContenuSelecteur?
    private var toutes: [Fenetre] = []
    private var montrees: [Fenetre] = []
    private var saisie = ""
    private var choix = 0
    private var maintenu = false
    private var tour = 0
    /// Fenêtre dont la fermeture attend un second ⌘W.
    private var aFermer: String?
    private var relachement: Timer?
    /// Taille des vignettes, selon la place à l'écran.
    private var carte = Disposition.carte(nombre: 1, dans: Place(largeur: 0, hauteur: 0))

    private static let maximum = 10

    init(service: ServiceFenetres) { self.service = service }

    var estOuvert: Bool { fenetre != nil }
    var cadreVisible: NSRect? { fenetre?.cadreVerre }

    /// `maintenu` : ouvert au clavier, la fenêtre choisie s'ouvre quand on relâche les touches.
    func ouvrir(maintenu: Bool) {
        guard !estOuvert else { return deplacer(NSEvent.modifierFlags.contains(.shift) ? -1 : 1) }
        // Les fenêtres des autres bureaux viennent après celles que l'on a sous les yeux.
        toutes = service.fenetresVisibles() + service.fenetresAilleurs()
        self.maintenu = maintenu
        saisie = ""
        tour += 1
        let courant = tour
        let modificateurs = ActionClavier.selecteur.combinaison.modificateurs
        // Touche relâchée avant l'affichage : on va droit à la fenêtre précédente.
        if maintenu, !Self.enfonces(modificateurs, NSEvent.modifierFlags) {
            if let i = Selection.initiale(nombre: toutes.count, auClavier: true) { aller(toutes[i]) }
            return
        }
        choix = Selection.initiale(nombre: toutes.count, auClavier: true) ?? 0
        let f = Flottante()
        f.delegate = self
        f.surTouche = { [weak self] in self?.touche($0) ?? false }
        f.surModificateurs = { [weak self] d in
            guard let self, self.maintenu, !Self.enfonces(modificateurs, d) else { return }
            self.valider()
        }
        let c = ContenuSelecteur()
        c.survol = { [weak self] i in self?.annulerFermeture(); self?.choix = i; self?.contenu?.marquer(i, glisse: false) }
        c.clic = { [weak self] i in self?.choix = i; self?.valider() }
        contenu = c
        f.vitrer(c, rayon: 40, profond: true)
        fenetre = f
        filtrer()
        ombrage = Ecrans.actif.map(Ombrage.init)
        ombrage?.montrer()
        f.makeKeyAndOrderFront(nil)
        f.apparaitre()
        if maintenu {
            // Un relâchement pendant l'ouverture part vers l'app de devant, sans nous prévenir : on regarde aussi l'état du clavier.
            let verifier: () -> Void = { [weak self] in
                guard let self, self.estOuvert, self.tour == courant, !Self.enfonces(modificateurs, NSEvent.modifierFlags) else { return }
                self.valider()
            }
            verifier()
            guard estOuvert else { return }
            let minuterie = Timer(timeInterval: 0.1, repeats: true) { _ in verifier() }
            RunLoop.main.add(minuterie, forMode: .common)
            relachement = minuterie
        }

        service.completer(toutes) { [weak self] completees in
            guard let self, self.estOuvert, self.tour == courant, completees != self.toutes else { return }
            let cle = self.montrees.indices.contains(self.choix) ? self.montrees[self.choix].cle : nil
            self.toutes = completees
            self.filtrer(garder: cle)
        }
        apercus.charger(Array(toutes.prefix(Self.maximum)), points: CGFloat(carte.vignette) * Preferences.partagees.echelle(sur: Ecrans.actif)) { [weak self] identifiant in
            guard let self, let i = self.montrees.firstIndex(where: { $0.identifiant == identifiant }) else { return }
            self.contenu?.poser(self.apercus.image(de: self.montrees[i]), i)
        }
    }

    func fermer() {
        guard let f = fenetre else { return }
        relachement?.invalidate()
        relachement = nil
        aFermer = nil
        fenetre = nil
        contenu = nil
        f.delegate = nil
        f.orderOut(nil)
        ombrage?.retirer()
        ombrage = nil
        apercus.oublier()
    }

    func windowDidResignKey(_ notification: Notification) { fermer() }

    private static func enfonces(_ modificateurs: Int, _ d: NSEvent.ModifierFlags) -> Bool {
        (modificateurs & optionKey == 0 || d.contains(.option)) && (modificateurs & controlKey == 0 || d.contains(.control))
            && (modificateurs & cmdKey == 0 || d.contains(.command))
    }

    private func filtrer(garder cle: String? = nil) {
        guard let fenetre, let contenu, let ecran = Ecrans.actif else { return }
        let zone = ecran.visibleFrame
        montrees = Array(Recherche.trier(toutes, saisie: saisie) { ($0.libelle, $0.app) }.prefix(Self.maximum))
        if let cle, let i = montrees.firstIndex(where: { $0.cle == cle }) { choix = i }
        choix = min(choix, max(montrees.count - 1, 0))
        if aFermer != nil, !montrees.indices.contains(choix) || montrees[choix].cle != aFermer { aFermer = nil }
        let prevues = min(toutes.count, Self.maximum)
        // Agrandie, la grille perd des colonnes et gagne des rangées : elle s'arrête à la hauteur de l'écran.
        var k = Preferences.partagees.echelle(sur: ecran)
        carte = Disposition.carte(nombre: prevues, dans: Place(largeur: Double(zone.width / k), hauteur: Double((zone.height - 40) / k)))
        while k > 1 {
            let t = ContenuSelecteur.mesurer(prevues, carte, largeurMaximale: (zone.width - 40) / k).taille * k
            if t.width <= zone.width - 40, t.height <= zone.height - 40 { break }
            k = max(1, k - 0.05)
        }
        // La grille garde sa taille pendant la saisie.
        let taille = contenu.montrer(montrees, carte, prevues: prevues, saisie: saisie, choix: choix, apercus: apercus,
                                     largeurMaximale: (zone.width - 40) / k) * k
        contenu.demanderFermeture(aFermer != nil)
        fenetre.echelle = k
        fenetre.cadreVerre = NSRect(x: (zone.midX - taille.width / 2).rounded(), y: (zone.midY - taille.height / 2).rounded(),
                                    width: taille.width, height: taille.height)
    }

    private func deplacer(_ pas: Int) {
        guard let i = Selection.deplacer(choix, de: pas, nombre: montrees.count) else { return }
        choix = i
        contenu?.marquer(i, glisse: true)
    }

    private func valider() {
        let f = montrees.indices.contains(choix) ? montrees[choix] : nil
        fermer()
        if let f { aller(f) }
    }

    private func aller(_ f: Fenetre) {
        service.basculer(vers: f)
        Curseur.rejoindre(f)
    }

    private func surChoix(_ action: (Fenetre) -> Void) {
        guard montrees.indices.contains(choix) else { return }
        action(montrees[choix])
    }

    private func touche(_ event: NSEvent) -> Bool {
        let commande = event.modifierFlags.contains(.command) ? event.charactersIgnoringModifiers?.lowercased() : nil
        // Tout autre geste que ⌘W renonce à fermer. Échap ne fait alors que cela.
        if commande != "w", annulerFermeture(), Int(event.keyCode) == kVK_Escape { return true }
        if event.modifierFlags.contains(.command) {
            switch commande {
            case "m": surChoix { f in agir(.reduire(!f.reduite), f) }
            // Une touche gardée enfoncée ne confirme pas, et ne ferme pas les fenêtres l'une après l'autre.
            case "w": if !event.isARepeat { surChoix(fermer) }
            case "q": surChoix { f in
                NSRunningApplication(processIdentifier: f.pid)?.terminate()
                toutes.removeAll { $0.pid == f.pid }
                filtrer()
            }
            default: return false
            }
            return true
        }
        let colonnes = contenu?.colonnes ?? 5
        switch Int(event.keyCode) {
        case kVK_Escape: if saisie.isEmpty { fermer() } else { saisie = ""; filtrer() }
        case kVK_Return, kVK_ANSI_KeypadEnter: valider()
        case kVK_Tab: deplacer(event.modifierFlags.contains(.shift) ? -1 : 1)
        case kVK_RightArrow: deplacer(1)
        case kVK_LeftArrow: deplacer(-1)
        case kVK_DownArrow: if choix + colonnes < montrees.count { deplacer(colonnes) }
        case kVK_UpArrow: if choix >= colonnes { deplacer(-colonnes) }
        case kVK_Delete: if !saisie.isEmpty { saisie.removeLast(); filtrer() }
        default:
            // ⌥ enfoncée change les lettres en symboles : on lit la touche sans elle.
            guard let lettres = event.charactersIgnoringModifiers, let u = lettres.unicodeScalars.first,
                  u.value >= 32, u.value != 127, u.value < 0xF700 else { return false }
            saisie += lettres
            choix = 0
            filtrer()
        }
        return true
    }

    private func fermer(_ f: Fenetre) {
        if Preferences.partagees.confirmerFermeture, service.peutAgir(sur: f), aFermer != f.cle {
            aFermer = f.cle
            contenu?.demanderFermeture(true)
            if let fenetre {
                NSAccessibility.post(element: fenetre, notification: .announcementRequested,
                                     userInfo: [.announcement: "Fermer « \(f.libelle) » ? Commande W pour confirmer, Échap pour annuler."])
            }
            return
        }
        annulerFermeture()
        agir(.fermer, f)
    }

    /// Répond true si une fermeture attendait.
    @discardableResult
    private func annulerFermeture() -> Bool {
        guard aFermer != nil else { return false }
        aFermer = nil
        contenu?.demanderFermeture(false)
        return true
    }

    private func agir(_ action: ServiceFenetres.Action, _ f: Fenetre) {
        guard service.peutAgir(sur: f) else {
            fermer()
            guard let identifiant = NSRunningApplication(processIdentifier: f.pid)?.bundleIdentifier else { return }
            return Message.partage.montrer("Autorisez \(f.app) pour gérer ses fenêtres", bouton: "Autoriser") {
                Autorisations.demander(pour: identifiant)
            }
        }
        service.agir(action, sur: f) { [weak self] reussi in
            guard let self, reussi else { return NSSound.beep() }
            if case .fermer = action { self.toutes.removeAll { $0.cle == f.cle } }
            if case .reduire(let oui) = action, let i = self.toutes.firstIndex(where: { $0.cle == f.cle }) { self.toutes[i].reduite = oui }
            self.filtrer()
        }
    }
}

private final class ContenuSelecteur: VueRetournee {
    var survol: (Int) -> Void = { _ in }
    var clic: (Int) -> Void = { _ in }
    private(set) var colonnes = 5
    private var cartes: [CarteSelecteur] = []
    private let lentille = Lentille()
    private let pied = texte("")

    static func mesurer(_ prevues: Int, _ carte: MesuresCarte, largeurMaximale: CGFloat) -> (colonnes: Int, taille: NSSize) {
        let g = Disposition.grille(nombre: prevues, carte: carte, largeurMaximale: Double(largeurMaximale))
        return (g.colonnes, NSSize(width: g.largeur, height: g.hauteur))
    }

    func montrer(_ fenetres: [Fenetre], _ mesures: MesuresCarte, prevues: Int, saisie: String, choix: Int, apercus: Apercus,
                 largeurMaximale: CGFloat) -> NSSize {
        subviews.forEach { $0.removeFromSuperview() }
        let taille: NSSize
        (colonnes, taille) = Self.mesurer(prevues, mesures, largeurMaximale: largeurMaximale)
        let largeur = taille.width
        setFrameSize(taille)

        // Rien à cliquer : on tape directement, le mot s'affiche en haut.
        let champ = NSSearchField()
        champ.controlSize = .extraLarge
        champ.font = .systemFont(ofSize: 15)
        champ.placeholderAttributedString = NSAttributedString(string: "Tapez pour filtrer", attributes: [
            .font: NSFont.systemFont(ofSize: 15), .foregroundColor: Theme.encreDouce,
        ])
        champ.stringValue = saisie
        // Il montre la saisie sans la recevoir : le sélecteur lit le clavier lui-même. Échap efface.
        champ.isEditable = false
        champ.isSelectable = false
        champ.refusesFirstResponder = true
        (champ.cell as? NSSearchFieldCell)?.cancelButtonCell = nil
        let hauteur = champ.intrinsicContentSize.height, place = min(largeur - 80, 320)
        champ.frame = NSRect(x: ((largeur - place) / 2).rounded(), y: (39 - hauteur / 2).rounded(), width: place, height: hauteur)
        addSubview(champ)
        lentille.frame = bounds
        addSubview(lentille)

        let l = CGFloat(mesures.largeur), h = CGFloat(mesures.hauteur)
        cartes = fenetres.enumerated().map { i, f in
            let rang = i / colonnes
            let dansRang = min(fenetres.count - rang * colonnes, colonnes)
            let pasX = l + CGFloat(Disposition.ecartColonnes), pasY = h + CGFloat(Disposition.ecartRangees)
            let debut = (largeur - (CGFloat(dansRang) * pasX - CGFloat(Disposition.ecartColonnes))) / 2
            let carte = CarteSelecteur(f, mesures, image: apercus.image(de: f),
                                       frame: NSRect(x: debut + CGFloat(i % colonnes) * pasX, y: CGFloat(Disposition.hautGrille) + CGFloat(rang) * pasY, width: l, height: h))
            carte.survol = { [weak self] in self?.survol(i) }
            carte.clic = { [weak self] in self?.clic(i) }
            addSubview(carte)
            return carte
        }
        if fenetres.isEmpty {
            let vide = texte("Aucune fenêtre ne correspond.", couleur: Theme.encreDouce)
            vide.alignment = .center
            vide.frame = NSRect(x: 20, y: 128, width: largeur - 40, height: 18)
            addSubview(vide)
        }
        pied.frame = NSRect(x: 20, y: taille.height - 39, width: largeur - 40, height: 16)
        addSubview(pied)
        marquer(choix, glisse: false, anime: false)
        return taille
    }

    /// Le bas de la grille rappelle les touches, ou demande de confirmer la fermeture.
    func demanderFermeture(_ oui: Bool) {
        let touches = oui ? [("⌘W", "Confirmer la fermeture"), ("⎋", "Annuler")]
            : [("↩", "Ouvrir"), ("⌘M", "Réduire"), ("⌘W", "Fermer"), ("⌘Q", "Quitter l’app")]
        let aide = NSMutableAttributedString()
        for (touche, mot) in touches {
            if aide.length > 0 { aide.append(NSAttributedString(string: "        ")) }
            aide.append(NSAttributedString(string: touche, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]))
            aide.append(NSAttributedString(string: " " + mot, attributes: [.font: NSFont.systemFont(ofSize: 12)]))
        }
        aide.addAttribute(.foregroundColor, value: oui ? Theme.encre : Theme.encreDouce, range: NSRange(location: 0, length: aide.length))
        let centre = NSMutableParagraphStyle()
        centre.alignment = .center
        aide.addAttribute(.paragraphStyle, value: centre, range: NSRange(location: 0, length: aide.length))
        pied.attributedStringValue = aide
        pied.alignment = .center
    }

    func marquer(_ choix: Int, glisse: Bool, anime: Bool = true) {
        let estompe = !Theme.selectionEntouree && cartes.indices.contains(choix), anime = anime && !Preferences.partagees.sansMouvement
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.2
            for (i, c) in cartes.enumerated() {
                c.choisie = i == choix
                c.attenuer(estompe && i != choix, anime: anime)
            }
        }
        lentille.viser(cartes.indices.contains(choix) ? cartes[choix].frame : nil, cle: cartes.indices.contains(choix) ? cartes[choix].cle : nil, rayon: CGFloat(Coins.carteSelecteur), glisse: glisse)
    }

    func poser(_ image: NSImage?, _ i: Int) { if cartes.indices.contains(i) { cartes[i].vignette.image = image } }
}

private final class CarteSelecteur: VueRetournee {
    let cle: String
    var survol: () -> Void = {}
    var clic: () -> Void = {}
    let vignette = Vignette()
    var choisie = false { didSet { vignette.soulevee = choisie && !Theme.selectionEntouree } }

    init(_ f: Fenetre, _ mesures: MesuresCarte, image: NSImage?, frame: NSRect) {
        cle = f.cle
        super.init(frame: frame)
        let l = CGFloat(mesures.vignette), h = CGFloat(mesures.hauteurVignette)
        vignette.cadre = NSRect(x: CGFloat(Coins.margeCarteSelecteur), y: CGFloat(Coins.margeCarteSelecteur), width: l, height: h)
        vignette.rayon = CGFloat(Coins.vignette)
        vignette.icone = NSRunningApplication(processIdentifier: f.pid)?.icon
        vignette.pastille = (38, 6, 8)
        vignette.image = image
        vignette.estompee = f.rentree
        let titre = texte(f.libelle, taille: 14, graisse: .semibold)
        titre.frame = NSRect(x: 12, y: 8 + h + 12, width: l - 8, height: 18)
        let app = texte(f.app, taille: 12, couleur: Theme.encreDouce)
        app.frame = NSRect(x: 12, y: 8 + h + 31, width: l - 8, height: 16)
        for v in [vignette, titre, app] as [NSView] { addSubview(v) }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Aller à \(f.libelle), \(f.app)" + (f.lieu.map { ", " + $0 } ?? ""))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override func mouseMoved(with event: NSEvent) { if !choisie { survol() } }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { clic() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { clic(); return true }
}

/// Assombrit le bureau derrière le sélecteur. Les clics la traversent, ce qui referme le sélecteur.
private final class Ombrage: NSPanel {
    init(_ ecran: NSScreen) {
        super.init(contentRect: ecran.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue - 1)
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .selonMode(NSColor(srgbRed: 0.03, green: 0.09, blue: 0.19, alpha: 0.18), NSColor(white: 0, alpha: 0.34))
        setFrame(ecran.frame, display: false)
    }

    func montrer() {
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.16; animator().alphaValue = 1 }
    }

    func retirer() {
        // La fenêtre reste en mémoire jusqu'à la fin du fondu.
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; animator().alphaValue = 0 }, completionHandler: { self.orderOut(nil) })
    }
}
