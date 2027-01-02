import AppKit
import Noyau

/// Le panneau rangé au bord de l'écran. Fermé, seul son bord dépasse ; au survol, il glisse tout entier.
final class Panneau: NSObject, NSWindowDelegate, ActionsPanneau {
    private let service: ServiceFenetres
    private let prefs = Preferences.partagees
    private let apercus = Apercus()
    private let apercuBureau = ApercuBureau()
    private let glissement = GlissementSysteme()
    /// Partie du panneau qui dépasse du bord, à l'arrivée si un mouvement est en cours.
    private var pose: CGFloat = 0
    /// La fenêtre a toute la place du panneau ouvert. Au repos, elle se limite au bord.
    private var ample = false
    /// Moment où la liste a été préparée, à l'approche du pointeur.
    private var prete: Date?
    private let capteur = CapteurBord()
    private let contenu = ContenuPanneau(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
    private let fenetre = Flottante()
    private var verre: Verre?
    private let reglette = VueReglette(frame: .zero)
    private lazy var fenetreReglette: Flottante = {
        let f = Flottante(niveau: .statusBar)
        f.ignoresMouseEvents = true
        f.vitrer(reglette, rayon: CGFloat(Coins.reglette))
        return f
    }()
    /// Le trait fin a sa propre fenêtre : une plaque de verre ne descend pas sous 10 points de large.
    private lazy var fenetreTrait: Flottante = {
        let f = Flottante(niveau: .statusBar)
        f.ignoresMouseEvents = true
        f.contentView = VueTrait()
        return f
    }()
    private let zoneReglette = ZoneReglette()
    private let glissementReglette = Glissement()
    private var cibleReglette = NSRect.zero
    /// Le pointeur est sur la réglette d'icônes.
    private var pres = false
    private var suiviReglette: Timer?
    /// Vérifie de temps en temps les fenêtres, tant que la réglette d'icônes est affichée.
    private var veille: Timer?
    private var dernieres: [Fenetre] = []
    private var tourTitres = 0

    private(set) var numeros = Numeros()
    private var etat = EtatPanneau()
    private(set) var estOuvert = false
    private var enPause = false
    /// Bord choisi, ou l'autre si Stage Manager ou le Dock occupe déjà celui-là.
    private(set) var cote = Preferences.partagees.cote
    private var ecran: NSScreen? {
        didSet {
            fenetre.echelle = k
            fenetreReglette.echelle = k
        }
    }
    /// Le bord touche un autre écran : le pointeur n'y est pas arrêté, et rien ne doit déborder.
    private var contreUnEcran = false
    private var ouvertAuClavier = false
    private var bulle: Flottante?
    private var minuterieOuverture: Timer?
    private var minuterieApercu: Timer?
    private var surveillance: Timer?
    private var dehorsDepuis: Date?
    private var rafraichissement: DispatchWorkItem?
    private var places: [UInt32: Cadre] = [:]
    /// Hauteur du panneau avec toutes les fenêtres. Son haut n'en bouge pas quand une recherche raccourcit la liste.
    private var hauteurPleine: CGFloat = 0

    /// Partie visible au repos, puis quand le pointeur arrive.
    private var depassement: CGFloat { (14 * k).rounded() }
    private static let approche: CGFloat = 22
    private static let ecart: CGFloat = 12
    /// Agrandissement choisi pour l'écran du panneau. Le contenu garde les mesures du design, les fenêtres le suivent.
    private var k: CGFloat { prefs.echelle(sur: ecran) }
    private var largeur: CGFloat { CGFloat(Disposition.largeur(dans: place(ecran))) * k }
    private var mesures = Disposition.mesurer([], avecRecentes: false, avecBureaux: false, avecApercus: true, dans: Place(largeur: 0, hauteur: 0))

    var surOuverture: () -> Void = {}

    init(service: ServiceFenetres) {
        self.service = service
        super.init()
        contenu.actions = self
        verre = fenetre.vitrer(contenu, rayon: CGFloat(Coins.panneau), profond: true)
        fenetre.contentView?.wantsLayer = true
        fenetre.delegate = self
        fenetre.becomesKeyOnlyIfNeeded = true
        fenetre.surTouche = { [weak self] in self?.touche($0) ?? false }
        fenetre.setAccessibilityLabel("Fenêtres ouvertes")

        capteur.entree = { [weak self] in self?.approcher($0) }
        capteur.sortie = { [weak self] in self?.eloigner() }
        zoneReglette.entree = { [weak self] in self?.gonfler() }
        zoneReglette.clic = { [weak self] in
            guard let self, !self.estOuvert else { return }
            self.ouvrir(auClavier: false, sur: self.ecran)
        }
        capteur.ouverture = { [weak self] ecran in
            guard let self, !self.estOuvert else { return }
            self.ouvrir(auClavier: false, sur: ecran)
        }

        let bureau = NSWorkspace.shared.notificationCenter
        for nom in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
                    NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                    NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            bureau.addObserver(self, selector: #selector(bureauChange), name: nom, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(ecransChangent),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reglagesChangent), name: Preferences.changement, object: nil)
    }

    // MARK: Au repos

    /// Affiche le bord. À appeler une fois l'app lancée.
    func installer() {
        actualiserAuRepos()
    }

    func mettreEnPause(_ pause: Bool) {
        enPause = pause
        if pause {
            fermer(anime: false)
            capteur.retirer()
            fenetre.orderOut(nil)
            retirerReglette()
            veiller()
        } else {
            installer()
        }
    }

    private var ecranDeRepos: NSScreen? { Ecrans.place()?.ecran }

    /// Une app en plein écran garde tout l'écran : le bord disparaît, le survol reste possible.
    private func pleinEcran(_ ecran: NSScreen) -> Bool {
        etat.fenetres.first { !$0.masquee }.map { $0.cadre.rectAppKit.insetBy(dx: -1, dy: -1).contains(ecran.frame) } ?? false
    }

    private func poserAuRepos() {
        guard !estOuvert, !enPause else { return }
        guard let place = Ecrans.place() else { return }
        let ecran = place.ecran
        cote = place.bord
        contreUnEcran = !place.exterieur
        self.ecran = ecran
        glissement.arreter()
        ample = false
        let hauteur = hauteurVoulue(ecran)
        let plein = pleinEcran(ecran)
        capteur.installer(.init(
            bord: cote,
            mode: prefs.reglette.auSurvol || contreUnEcran ? .survol : .poussee(prefs.dureePoussee),
            largeur: prefs.reglette == .bord && !plein ? depassement + 6 : contreUnEcran ? 8 : 5,
            hauteur: hauteur + 48,
            ecran: Ecrans.choisi == nil ? nil : Ecrans.identifiant(ecran)
        ))
        placer(visible: visibleAuRepos(ecran), hauteur: hauteur, ecran)
        verre?.discret = true
        fenetre.ignoresMouseEvents = true
        if prefs.reglette == .bord, !plein { fenetre.orderFrontRegardless() } else { fenetre.orderOut(nil) }
        poserReglette(ecran, plein: plein)
        veiller()
    }

    /// Relit les fenêtres et redessine le bord. La réglette d'icônes montre aussi les fenêtres réduites, connues des seules apps.
    private func actualiserAuRepos() {
        actualiserListe()
        poserAuRepos()
        if !prefs.reglette.auSurvol { completer() }
    }

    /// macOS ne prévient pas quand une fenêtre d'une autre app bouge ou s'ouvre. Une lecture par seconde suffit,
    /// et seulement avec une réglette d'icônes à l'écran.
    private func veiller() {
        guard !prefs.reglette.auSurvol, !enPause, !estOuvert else {
            veille?.invalidate()
            veille = nil
            return
        }
        guard veille == nil else { return }
        dernieres = releve()
        let v = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, !self.estOuvert, !self.glissement.enCours else { return }
            let actuelles = self.releve()
            guard actuelles != self.dernieres else { return }
            self.dernieres = actuelles
            self.actualiserAuRepos()
        }
        v.tolerance = 0.3
        veille = v
    }

    /// Les fenêtres visibles et leur place. Un titre qui change ne compte pas.
    private func releve() -> [Fenetre] {
        service.fenetresVisibles().map { f in
            var f = f
            f.titre = nil
            return f
        }
    }

    private func visibleAuRepos(_ ecran: NSScreen) -> CGFloat {
        prefs.reglette == .bord && !pleinEcran(ecran) ? depassement : -Flottante.marge
    }

    /// En plein écran, la réglette ne se montre qu'à l'approche du pointeur.
    private func poserReglette(_ ecran: NSScreen, plein: Bool, anime: Bool = false) {
        guard !prefs.reglette.auSurvol, !plein || pres else { return retirerReglette() }
        let ici = etat.fenetres.filter { $0.lieu == nil }
        let groupes = Disposition.grouper(ici) { $0.identifiant.flatMap(self.numeros.numero(de:)) }
        let zone = ecran.visibleFrame
        let hauteur = min(16 + CGFloat(max(groupes.count, 1)) * 40, (zone.height - 48) / k)
        let gauche = cote == .gauche
        // Mesures du design, agrandies ici.
        func bande(_ ecart: CGFloat, _ l: CGFloat, _ h: CGFloat) -> NSRect {
            let (ecart, l, h) = (ecart * k, l * k, h * k)
            return NSRect(x: gauche ? ecran.frame.minX + ecart : ecran.frame.maxX - ecart - l, y: zone.midY - h / 2, width: l, height: h)
        }
        // Quand une fenêtre passe dessous, il ne reste qu'un trait fin, jusqu'à l'approche du pointeur.
        let couverte = prefs.reglette == .efface && !pres
            && ici.contains { !$0.rentree && $0.cadre.rectAppKit.intersects(bande(5, 32, hauteur)) }
        reglette.montrer(groupes, devant: ici.first { !$0.masquee }?.cle, mince: couverte)
        let cible = couverte ? bande(3, 5, 88) : bande(5, pres ? 40 : 32, hauteur)
        // Autour du trait, une petite zone suffit : plus grande, elle gênerait la fenêtre qui est dessous.
        zoneReglette.poser(couverte ? bande(0, 14, 136) : bande(0, pres ? 46 : 38, hauteur))
        if glissementReglette.enCours, cible == cibleReglette { return }
        cibleReglette = cible
        let etaitTrait = fenetreTrait.isVisible
        if couverte, etaitTrait {
            fenetreTrait.setFrame(cible, display: true)
            return fenetreTrait.orderFrontRegardless()
        }
        let etaitVisible = etaitTrait || fenetreReglette.isVisible && fenetreReglette.alphaValue == 1
        let depart = etaitTrait ? fenetreTrait.frame : fenetreReglette.cadreVerre
        fenetreReglette.alphaValue = 1
        fenetreReglette.orderFrontRegardless()
        fenetreTrait.orderOut(nil)
        let mobile = anime && etaitVisible && !prefs.sansMouvement
        // La fenêtre a d'emblée la largeur du trajet : seul le verre bouge dedans, au lieu de la redimensionner à chaque image.
        let trajet = mobile ? depart.union(cible) : cible
        fenetreReglette.limite = (trajet.minX - Flottante.marge)...(trajet.maxX + Flottante.marge)
        glissementReglette.lancer(de: 0, a: 1, reglage: mobile ? ReglageRessort(0.36, 0.12) : nil, ecran: ecran,
                                  appliquer: { [weak self] part in
            func entre(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * part }
            self?.dimensionner(NSRect(x: entre(depart.minX, cible.minX), y: entre(depart.minY, cible.minY),
                                      width: entre(depart.width, cible.width), height: entre(depart.height, cible.height)))
        }, fin: { [weak self] in
            guard let self, couverte else { return }
            self.fenetreTrait.setFrame(cible, display: true)
            self.fenetreTrait.orderFrontRegardless()
            self.fenetreReglette.orderOut(nil)
        })
    }

    private func dimensionner(_ cadre: NSRect) {
        fenetreReglette.cadreVerre = cadre
        let rayon = min(CGFloat(Coins.reglette) * k, cadre.width / 2)
        if let verre = reglette.superviewVerre, verre.cornerRadius != rayon { verre.cornerRadius = rayon }
    }

    private func retirerReglette() {
        glissementReglette.arreter()
        zoneReglette.retirer()
        fenetreTrait.orderOut(nil)
        fenetreReglette.orderOut(nil)
        oublierApproche()
    }

    private func oublierApproche() {
        suiviReglette?.invalidate()
        suiviReglette = nil
        pres = false
    }

    /// Le pointeur arrive sur la réglette d'icônes : elle grossit, ou réapparaît. Il faut encore pousser ou cliquer pour ouvrir.
    private func gonfler() {
        guard !pres, !estOuvert, !enPause, !prefs.reglette.auSurvol, let ecran else { return }
        pres = true
        poserReglette(ecran, plein: pleinEcran(ecran), anime: true)
        // La position du pointeur fait foi : la bande du bord et la réglette sont deux zones distinctes.
        suiviReglette = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self else { return }
            var zone = self.cibleReglette.insetBy(dx: -6, dy: -6)
            zone = zone.union(NSRect(x: self.cote == .gauche ? ecran.frame.minX - 2 : ecran.frame.maxX - 2, y: zone.midY, width: 4, height: 1))
            guard !zone.contains(NSEvent.mouseLocation) else { return }
            self.oublierApproche()
            if !self.estOuvert { self.poserReglette(ecran, plein: self.pleinEcran(ecran), anime: true) }
        }
    }

    private func approcher(_ ecran: NSScreen) {
        guard !estOuvert, !enPause else { return }
        if !prefs.reglette.auSurvol, ecran == self.ecran { gonfler() }
        guard prefs.reglette.auSurvol || contreUnEcran else { return }
        minuterieOuverture?.invalidate()
        if prefs.reglette == .bord, ecran == self.ecran, !pleinEcran(ecran) {
            glisser(vers: Self.approche * k, .approche)
            // La liste se prépare pendant ce premier mouvement : l'ouverture n'aura plus qu'à glisser.
            preparer()
        }
        // Plus long contre un autre écran, pour laisser passer le pointeur.
        minuterieOuverture = Timer.scheduledTimer(withTimeInterval: contreUnEcran ? 0.25 : 0.11, repeats: false) { [weak self] _ in
            self?.ouvrir(auClavier: false, sur: ecran)
        }
    }

    private func eloigner() {
        minuterieOuverture?.invalidate()
        guard !estOuvert, let ecran, prefs.reglette == .bord, !pleinEcran(ecran) else { return }
        glisser(vers: depassement, ReglageRessort(0.25, 0)) { [weak self] in
            guard let self else { return }
            self.ample = false
            self.placer(visible: self.depassement, ecran)
        }
    }

    @objc private func bureauChange() {
        rafraichissement?.cancel()
        // Une app met un instant à montrer ou retirer ses fenêtres.
        let travail = DispatchWorkItem { [weak self] in
            guard let self, !self.enPause else { return }
            if self.estOuvert { self.recharger() } else { self.actualiserAuRepos() }
        }
        rafraichissement = travail
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: travail)
    }

    @objc private func ecransChangent() {
        guard !enPause else { return }
        fermer(anime: false)
        capteur.retirer()
        retirerReglette()
        actualiserAuRepos()
    }

    @objc private func reglagesChangent(_ notification: Notification) {
        // Le verre change sa teinte seul : ni la liste ni la réglette ne sont à refaire.
        if Preferences.intensiteSeule(notification) { return }
        if fenetre.echelle != k {
            // Le panneau se replie : sa place et celle de ses bulles dépendent de sa taille.
            fermer(anime: false)
            retirerReglette()
            fenetre.echelle = k
            fenetreReglette.echelle = k
        }
        guard !enPause else { return }
        if estOuvert { afficher() } else { actualiserAuRepos() }
    }

    // MARK: Géométrie

    /// Place laissée au panneau sur cet écran, aux mesures du design.
    private func place(_ ecran: NSScreen?) -> Place {
        let zone = ecran.map(Ecrans.zonePanneau)?.size ?? .zero
        return Place(largeur: Double(zone.width / k), hauteur: Double((zone.height - 24) / k))
    }

    private func hauteurVoulue(_ ecran: NSScreen) -> CGFloat {
        let place = place(ecran)
        etat.avecApercus = Apercus.autorises
        var tout = etat
        tout.saisie = ""
        tout.iciSeulement = false
        mesures = ContenuPanneau.mesurer(tout, numeros: numeros, dans: place)
        hauteurPleine = ContenuPanneau.hauteur(tout, mesures, numeros: numeros, dans: place) * k
        // Sur des points entiers, les bords du verre restent nets.
        hauteurPleine = hauteurPleine.rounded(.up)
        return (ContenuPanneau.hauteur(etat, mesures, numeros: numeros, dans: place) * k).rounded(.up)
    }

    /// `visible` : nombre de points du panneau qui dépassent du bord. Au-delà de sa largeur, il s'en écarte.
    private func placer(visible: CGFloat, hauteur: CGFloat? = nil, _ ecran: NSScreen) {
        let h = hauteur ?? fenetre.cadreVerre.height
        pose = visible
        let x = cote == .gauche ? ecran.frame.minX + visible - largeur : ecran.frame.maxX - visible
        let large = (ample ? largeur + Self.ecart : max(visible, depassement)) + Flottante.marge
        fenetre.limite = cote == .gauche ? ecran.frame.minX...(ecran.frame.minX + large) : (ecran.frame.maxX - large)...ecran.frame.maxX
        fenetre.cadreVerre = NSRect(x: x, y: (Ecrans.zonePanneau(ecran).midY + max(hauteurPleine, h) / 2).rounded() - h, width: largeur, height: h)
        contenu.alphaValue = presence(visible)
        fenetre.profondeur = relief(visible)
    }

    /// Le contenu et l'ombre profonde se montrent à mesure que le panneau sort.
    private func sortie(_ visible: CGFloat) -> CGFloat { (visible - depassement) / (largeur + Self.ecart - depassement) }
    private func presence(_ visible: CGFloat) -> CGFloat { min(max((sortie(visible) - 0.25) / 0.5, 0), 1) }
    private func relief(_ visible: CGFloat) -> CGFloat { min(max(sortie(visible) / 0.6, 0), 1) }

    /// Tout ce qui est en attente est dessiné et envoyé à l'écran.
    private func montrerMaintenant() {
        fenetre.layoutIfNeeded()
        fenetre.displayIfNeeded()
        CATransaction.flush()
        contenu.verifierSelection()
    }

    private func glisser(vers visible: CGFloat, _ reglage: ReglageRessort, fin: @escaping () -> Void = {}) {
        guard let ecran else { return }
        let avant = glissement.etat?.valeur ?? Double(pose)
        guard !prefs.sansMouvement, fenetre.isVisible, abs(CGFloat(avant) - visible) > 0.5 else {
            glissement.arreter()
            ample = true
            placer(visible: visible, ecran)
            return fin()
        }
        if !ample {
            ample = true
            placer(visible: pose, ecran)
        }
        montrerMaintenant()
        // Relue après ce travail : un mouvement en cours a continué entre-temps.
        let depart = glissement.etat ?? (valeur: Double(pose), vitesse: 0)
        // Les vues vont à l'arrivée, puis leur affichage part de la position actuelle.
        placer(visible: visible, ecran)
        fenetre.layoutIfNeeded()
        fenetre.displayIfNeeded()
        let sens: CGFloat = cote == .gauche ? 1 : -1
        glissement.lancer(Trajet(de: depart.valeur, a: Double(visible), vitesse: depart.vitesse, reglage), [
            .init(couche: fenetre.contentView?.layer, cle: "transform.translation.x") { ($0 - visible) * sens },
            .init(couche: contenu.layer, cle: "opacity") { [unowned self] in self.presence($0) },
            .init(couche: fenetre.coucheOmbre, cle: "opacity") { [unowned self] in self.relief($0) },
        ], fin: fin)
    }

    // MARK: Ouvrir et fermer

    func ouvrir(auClavier: Bool, sur demande: NSScreen? = nil) {
        guard !estOuvert, !enPause, let cible = demande ?? ecranDuPointeur() ?? NSScreen.main else { return }
        minuterieOuverture?.invalidate()
        glissementReglette.arreter()
        zoneReglette.retirer()
        fenetreTrait.orderOut(nil)
        oublierApproche()
        surOuverture()
        let nouvelEcran = cible != ecran || !fenetre.isVisible
        if nouvelEcran {
            glissement.arreter()
            // Avant de lire les fenêtres : leur écran est noté par rapport à celui-ci.
            ecran = cible
        }
        if nouvelEcran || prete.map({ Date().timeIntervalSince($0) > 0.6 }) ?? true { preparer(auRepos: nouvelEcran) }
        prete = nil
        estOuvert = true
        veiller()
        ouvertAuClavier = auClavier
        dehorsDepuis = nil
        contenu.entrer(sens: cote == .gauche ? -1 : 1)
        verre?.discret = false
        fenetre.ignoresMouseEvents = false
        fenetre.orderFrontRegardless()
        if auClavier {
            fenetre.makeKey()
            fenetre.makeFirstResponder(contenu.champ)
            choisir(contenu.cibles.first?.cle, apercu: false)
        }
        if !prefs.reglette.auSurvol {
            NSAnimationContext.runAnimationGroup { $0.duration = 0.12; fenetreReglette.animator().alphaValue = 0 }
        }
        glisser(vers: largeur + Self.ecart, .ouverture)
        surveiller()
        completer()
        chargerApercus()
    }

    /// Demande les images qui manquent : à l'ouverture, puis quand une fenêtre apparaît.
    private func chargerApercus() {
        apercus.charger(etat.fenetres, points: 184 * k) { [weak self] identifiant in
            guard let self, let f = self.etat.fenetres.first(where: { $0.identifiant == identifiant }) else { return }
            self.contenu.poser(self.apercus.image(de: f), sur: identifiant)
        }
    }

    /// Relit les fenêtres et construit la liste, avant que le panneau sorte.
    private func preparer(auRepos: Bool = false) {
        actualiserListe()
        etat.saisie = ""
        etat.iciSeulement = false
        etat.chaude = nil
        contenu.champ.stringValue = ""
        contenu.oublierAutorisations()
        if auRepos, let ecran {
            ample = false
            placer(visible: visibleAuRepos(ecran), hauteur: hauteurVoulue(ecran), ecran)
        }
        afficher()
        if fenetre.isVisible { montrerMaintenant() }
        prete = Date()
    }

    func fermer(anime: Bool = true) {
        guard estOuvert else { return }
        estOuvert = false
        surveillance?.invalidate()
        surveillance = nil
        minuterieApercu?.invalidate()
        fermerBulle()
        apercuBureau.cacher()
        apercus.oublier()
        etat.chaude = nil
        etat.aConfirmer = nil
        etat.saisie = ""
        fenetre.ignoresMouseEvents = true
        if fenetre.isKeyWindow { fenetre.resignKey(); fenetre.orderFrontRegardless() }
        guard anime, let ecran else { return poserAuRepos() }
        glisser(vers: visibleAuRepos(ecran), .repli) { [weak self] in self?.poserAuRepos() }
    }

    func basculer() { if estOuvert { fermer() } else { ouvrir(auClavier: true) } }

    private func ecranDuPointeur() -> NSScreen? {
        if Ecrans.choisi != nil { return ecranDeRepos }
        let possibles = CapteurBord.ecrans(cote)
        return possibles.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? ecranDeRepos
    }

    /// Le panneau se replie quand le pointeur s'éloigne. Cette vérification n'existe que panneau ouvert.
    private func surveiller() {
        surveillance?.invalidate()
        var dejaEntre = !ouvertAuClavier
        var dernierDedans: NSPoint?
        var connues = Set(service.fenetresVisibles().compactMap(\.identifiant)), releves = 0
        surveillance = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, let ecran = self.ecran else { return }
            // Une app déjà active n'annonce pas ses nouvelles fenêtres : un relevé par seconde les trouve.
            releves += 1
            if releves % 10 == 0, self.bulle == nil {
                let actuelles = Set(self.service.fenetresVisibles().compactMap(\.identifiant))
                if actuelles != connues {
                    connues = actuelles
                    self.recharger()
                }
            }
            let souris = NSEvent.mouseLocation
            var zone = self.fenetre.cadreVerre.insetBy(dx: -16, dy: -24)
            zone = zone.union(NSRect(x: self.cote == .gauche ? ecran.frame.minX - 2 : ecran.frame.maxX - 2, y: zone.midY, width: 4, height: 1))
            let dedans = zone.contains(souris) || (self.bulle?.cadreVerre.insetBy(dx: -28, dy: -28).contains(souris) ?? false)
            // La liste raccourcit pendant une recherche : un pointeur resté immobile n'a pas quitté le panneau.
            if dedans || souris == dernierDedans {
                dejaEntre = true
                dernierDedans = souris
                self.dehorsDepuis = nil
            } else if dejaEntre {
                let depuis = self.dehorsDepuis ?? Date()
                self.dehorsDepuis = depuis
                if Date().timeIntervalSince(depuis) >= 0.4 { self.fermer() }
            }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Une bulle de réglage prend le clavier sans que l'on quitte le panneau.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.estOuvert, self.bulle?.isKeyWindow != true, !self.fenetre.isKeyWindow else { return }
            self.fermer()
        }
    }

    // MARK: Contenu

    private func actualiserListe() {
        prete = nil
        let visibles = service.fenetresVisibles().map(situer) + service.fenetresAilleurs().map { $0.autreBureau ? $0 : situer($0) }
        let reduites = etat.fenetres.filter(\.reduite)
        // Une fenêtre masquée garde le numéro qu'elle avait. Sinon elle en reçoit un quand elle revient à l'écran.
        numeros.mettreAJour(visibles: visibles.filter { !$0.masquee }.compactMap(\.identifiant), existantes: service.identifiantsExistants())
        // Les titres déjà connus évitent un clignotement en attendant la réponse des apps.
        let connus = Dictionary(etat.fenetres.compactMap { f in f.identifiant.map { ($0, f.titre) } }, uniquingKeysWith: { a, _ in a })
        etat.fenetres = visibles.map { f in
            var f = f
            if (f.titre ?? "").isEmpty, let id = f.identifiant, let titre = connus[id] { f.titre = titre }
            return f
        } + reduites
    }

    /// Précise l'écran d'une fenêtre visible ailleurs que sur celui du panneau.
    private func situer(_ f: Fenetre) -> Fenetre {
        guard NSScreen.screens.count > 1, let ici = ecran ?? ecranDeRepos else { return f }
        guard let autre = Ecrans.principal(de: f), autre != ici else { return f }
        var f = f
        f.lieu = NSScreen.screens.count > 2 ? autre.localizedName : autre == NSScreen.screens.first ? "Écran principal" : "Écran externe"
        return f
    }

    func limiterAuBureau(_ oui: Bool) {
        etat.iciSeulement = oui
        etat.chaude = nil
        afficher()
    }

    private func completer() {
        let base = etat.fenetres.filter { !$0.reduite }
        tourTitres += 1
        let courant = tourTitres
        service.completer(base) { [weak self] completees in
            guard let self, courant == self.tourTitres, self.estOuvert || !self.prefs.reglette.auSurvol,
                  completees != self.etat.fenetres else { return }
            self.etat.fenetres = completees
            if self.estOuvert {
                self.afficher()
                self.chargerApercus()
            } else if !self.glissement.enCours { self.poserAuRepos() }
        }
    }

    private func recharger() {
        actualiserListe()
        afficher()
        completer()
        chargerApercus()
    }

    private func afficher() {
        guard let ecran else { return }
        let hauteur = hauteurVoulue(ecran)
        if abs(hauteur - fenetre.cadreVerre.height) > 0.5 { placer(visible: pose, hauteur: hauteur, ecran) }
        contenu.setFrameSize(NSSize(width: largeur, height: hauteur) * (1 / k))
        contenu.montrer(etat, mesures, numeros: numeros, apercus: apercus)
    }

    // MARK: Survol et choix

    private func choisir(_ cle: String?, apercu: Bool = true, defiler: Bool = false) {
        etat.chaude = cle
        etat.aConfirmer = nil
        fermerBulle()
        contenu.marquer(chaude: cle, aConfirmer: nil, defiler: defiler)
        minuterieApercu?.invalidate()
        guard apercu, let cle else { return }
        // La ligne réagit tout de suite ; l'aperçu attend la première fois, puis suit de près.
        minuterieApercu = Timer.scheduledTimer(withTimeInterval: apercuBureau.visible ? 0.08 : 0.35, repeats: false) { [weak self] _ in
            guard let self, self.estOuvert, self.etat.chaude == cle, let ecran = self.ecran,
                  let f = self.contenu.cibles.first(where: { $0.cle == cle })?.fenetre else { return }
            self.apercuBureau.montrer(f, toutes: self.etat.fenetres, sur: ecran, eviter: self.fenetre.cadreVerre)
        }
    }

    func survoler(_ cle: String) { if cle != etat.chaude { choisir(cle) } }

    func aller(_ fenetre: Fenetre) {
        fermer()
        service.basculer(vers: fenetre)
        Curseur.rejoindre(fenetre)
        // Sans autorisation, l'app passe devant mais pas forcément la bonne fenêtre.
        if !service.peutAgir(sur: fenetre), etat.fenetres.filter({ $0.pid == fenetre.pid }).count > 1 { proposerAutorisation(fenetre) }
    }

    func aller(auNumero numero: Int) {
        if !estOuvert { actualiserListe() }
        guard let f = etat.fenetres.first(where: { $0.identifiant.flatMap(numeros.numero(de:)) == numero }) else { return NSSound.beep() }
        aller(f)
    }

    func saisir(_ texte: String) {
        etat.saisie = texte
        etat.chaude = nil
        afficher()
        let meilleure = Recherche.trier(contenu.cibles, saisie: texte) { ($0.fenetre.libelle, $0.fenetre.app) }.first
        choisir(texte.isEmpty ? nil : meilleure?.cle, defiler: true)
    }

    private func touche(_ event: NSEvent) -> Bool {
        let cles = contenu.cibles.map(\.cle)
        func deplacer(_ pas: Int) {
            let actuelle = etat.chaude.flatMap { cles.firstIndex(of: $0) }
            if let i = Selection.deplacer(actuelle, de: pas, nombre: cles.count) { choisir(cles[i], defiler: true) }
        }
        switch event.keyCode {
        case 53: // Échap
            if etat.aConfirmer != nil { annulerFermeture() } else if bulle != nil { fermerBulle() } else { fermer() }
        case 36, 76: // Entrée
            if let f = contenu.cibles.first(where: { $0.cle == etat.chaude })?.fenetre { aller(f) }
        case 125: deplacer(1)
        case 126: deplacer(-1)
        default: return false
        }
        return true
    }

    // MARK: Actions sur une fenêtre

    private func proposerAutorisation(_ f: Fenetre) {
        guard let identifiant = NSRunningApplication(processIdentifier: f.pid)?.bundleIdentifier else { return }
        Message.partage.montrer("Autorisez \(f.app) pour gérer ses fenêtres", bouton: "Autoriser", sur: ecran) {
            Autorisations.demander(pour: identifiant)
        }
    }

    private func agir(_ action: ServiceFenetres.Action, sur f: Fenetre, reussite: @escaping () -> Void = {}) {
        guard service.peutAgir(sur: f) else { return proposerAutorisation(f) }
        service.agir(action, sur: f) { [weak self] reussi in
            guard let self else { return }
            if reussi { reussite() } else { NSSound.beep() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if self.estOuvert { self.recharger() } }
        }
    }

    func reduire(_ fenetre: Fenetre) {
        // Le bouton propose alors de la rétablir : son app revient à l'écran.
        if fenetre.masquee { return aller(fenetre) }
        apercuBureau.cacher()
        agir(.reduire(!fenetre.reduite), sur: fenetre)
    }

    func fermer(_ fenetre: Fenetre, cle: String, confirmee: Bool) {
        guard service.peutAgir(sur: fenetre) else { return proposerAutorisation(fenetre) }
        if prefs.confirmerFermeture, !confirmee {
            fermerBulle()
            etat.aConfirmer = cle
            contenu.marquer(chaude: etat.chaude, aConfirmer: cle, defiler: false)
            return
        }
        etat.aConfirmer = nil
        etat.chaude = nil
        apercuBureau.cacher()
        agir(.fermer, sur: fenetre)
    }

    func annulerFermeture() {
        etat.aConfirmer = nil
        contenu.marquer(chaude: etat.chaude, aConfirmer: nil, defiler: false)
    }

    // MARK: Bulles

    private func ouvrirBulle(_ vue: NSView, rayon: Double, y: (NSRect) -> CGFloat, clavier: Bool) {
        fermerBulle()
        let c = fenetre.cadreVerre
        let taille = vue.frame.size * k
        let x = cote == .gauche ? c.maxX + 12 : c.minX - 12 - taille.width
        let zone = (ecran ?? NSScreen.main)?.visibleFrame ?? c
        let b = Flottante()
        b.peutPrendreLeClavier = clavier
        b.becomesKeyOnlyIfNeeded = true
        b.vitrer(vue, rayon: CGFloat(rayon), echelle: k)
        let bas = min(max(y(c), zone.minY + 8), zone.maxY - taille.height - 8)
        b.cadreVerre = NSRect(x: x, y: bas, width: taille.width, height: taille.height)
        b.apparaitre()
        bulle = b
    }

    private func fermerBulle() {
        bulle?.orderOut(nil)
        bulle = nil
    }

    func reglerVerre() {
        if (bulle?.contentView?.subviews.first as? Verre)?.contenu is BulleVerre { return fermerBulle() }
        minuterieApercu?.invalidate()
        apercuBureau.cacher()
        let vue = BulleVerre()
        // Face au bouton, en haut du panneau.
        ouvrirBulle(vue, rayon: Coins.bulleTeinte, y: { [k] in $0.maxY - vue.frame.height * k }, clavier: true)
    }

    func activerApercus() {
        fermer()
        Apercus.demander()
    }

    private func zoneUtile(_ f: Fenetre) -> (NSScreen, Cadre)? {
        guard let e = Ecrans.principal(de: f) ?? NSScreen.screens.first else { return nil }
        return (e, Cadre(appKit: e.visibleFrame))
    }

    func demanderRangement(_ f: Fenetre, cle: String) {
        guard service.peutAgir(sur: f) else { return proposerAutorisation(f) }
        guard let (ecranCible, zone) = zoneUtile(f), let ligne = contenu.cadre(de: cle) else { return }
        minuterieApercu?.invalidate()
        apercuBureau.cacher()
        var suites: [(String, () -> Void)] = []
        if let autre = etat.fenetres.first(where: { $0.cle != f.cle && !$0.rentree && service.peutAgir(sur: $0) }) {
            suites.append(("Côte à côte avec « \(autre.libelle) »", { [weak self] in
                self?.ranger([(autre, Rangement.droite.cadre(dans: zone)), (f, Rangement.gauche.cadre(dans: zone))], "Deux fenêtres côte à côte")
            }))
        }
        if let id = f.identifiant, let avant = places[id] {
            suites.append(("Remettre à sa place", { [weak self] in
                self?.ranger([(f, avant)], "« \(f.libelle) » remise à sa place", retenir: false)
            }))
        }
        let vue = BulleRangement(titre: f.libelle, survol: { [weak self] place in
            if let place { self?.apercuBureau.montrerZone(place.cadre(dans: zone), sur: ecranCible) } else { self?.apercuBureau.cacher() }
        }, choix: { [weak self] place in
            self?.ranger([(f, place.cadre(dans: zone))], "« \(f.libelle) » \(place.resultat)")
        }, suites: suites)
        let milieu = (ligne.midY + vue.frame.height / 2) * k
        ouvrirBulle(vue, rayon: Coins.bulleRangement, y: { $0.maxY - milieu }, clavier: false)
    }

    /// Range la fenêtre active, depuis un raccourci clavier.
    func rangerActive(_ place: Rangement) {
        if !estOuvert { actualiserListe() }
        guard let f = etat.fenetres.first(where: { !$0.rentree }), let (_, zone) = zoneUtile(f) else { return NSSound.beep() }
        guard service.peutAgir(sur: f) else { return proposerAutorisation(f) }
        ranger([(f, place.cadre(dans: zone))], "« \(f.libelle) » \(place.resultat)")
    }

    /// Le message attend la réponse des apps : il n'annonce que ce qui a vraiment été fait.
    private func ranger(_ demandes: [(Fenetre, Cadre)], _ phrase: String, retenir: Bool = true) {
        fermer()
        var rangees: [(Fenetre, Cadre)] = []
        var attendues = demandes.count
        for (f, cadre) in demandes {
            service.agir(.placer(cadre), sur: f) { [weak self] reussi in
                guard let self else { return }
                attendues -= 1
                if reussi {
                    rangees.append((f, cadre))
                    if let id = f.identifiant {
                        if !retenir { self.places[id] = nil } else if self.places[id] == nil { self.places[id] = f.cadre }
                    }
                }
                if attendues == 0 { self.annoncer(rangees, sur: demandes, phrase, retenir: retenir) }
            }
        }
        if let derniere = demandes.last?.0 { service.basculer(vers: derniere) }
    }

    private func annoncer(_ rangees: [(Fenetre, Cadre)], sur demandes: [(Fenetre, Cadre)], _ phrase: String, retenir: Bool) {
        guard !rangees.isEmpty else {
            NSSound.beep()
            let quoi = demandes.count == 1 ? "« \(demandes[0].0.libelle) »" : "les deux fenêtres"
            return Message.partage.montrer("Rangement impossible : \(quoi)", bouton: "Réessayer", sur: ecran) { [weak self] in
                self?.ranger(demandes, phrase, retenir: retenir)
            }
        }
        let texte = rangees.count == demandes.count ? phrase : "Seule « \(rangees[0].0.libelle) » a été rangée"
        Message.partage.montrer(texte, bouton: "Annuler", sur: ecran) { [weak self] in
            for (f, cadre) in rangees {
                var deplacee = f
                deplacee.cadre = cadre
                self?.agir(.placer(f.cadre), sur: deplacee)
                if retenir, let id = f.identifiant { self?.places[id] = nil }
            }
        }
    }

    // MARK: Vérifications automatiques

    var cadreVisible: NSRect { fenetre.cadreVerre }
    var cadreApercu: NSRect? { apercuBureau.cadre }
    var cadreContour: NSRect? { apercuBureau.cadreContour }
    var enMouvement: Bool { glissement.enCours }
    var cadreFenetre: NSRect { fenetre.frame }
    var cadreReglette: NSRect { fenetreTrait.isVisible ? fenetreTrait.frame : fenetreReglette.cadreVerre }
    var pointsCreux: Int { reglette.pointsCreux }
    #if ESSAIS
    var clarte: CGFloat? { verre?.clarte }
    var sansVerre: Bool { verre?.estSansVerre == true }
    var plaqueReglette: NSWindow { fenetreReglette }
    #endif
    func survolerPourEssai(_ rang: Int) {
        if contenu.cibles.indices.contains(rang) { choisir(contenu.cibles[rang].cle) }
    }
    func deplacerPourEssai(_ pas: Int) {
        let cles = contenu.cibles.map(\.cle)
        if let i = Selection.deplacer(etat.chaude.flatMap { cles.firstIndex(of: $0) }, de: pas, nombre: cles.count) { choisir(cles[i], defiler: true) }
    }
    func rangerPourEssai(_ rang: Int) {
        guard contenu.cibles.indices.contains(rang) else { return }
        choisir(contenu.cibles[rang].cle, apercu: false)
        demanderRangement(contenu.cibles[rang].fenetre, cle: contenu.cibles[rang].cle)
    }
    var choisie: String? { etat.chaude }
    var saisie: String { etat.saisie }
    /// La sélection affichée recouvre-t-elle l'élément choisi ?
    var selectionEnPlace: Bool {
        guard !contenu.selectionEnMouvement, let c = etat.chaude.flatMap(contenu.cadre(de:)) else { return false }
        return contenu.selection.insetBy(dx: -1, dy: -1).contains(c)
    }
    func aUnApercu(_ cle: String) -> Bool { contenu.aUnApercu(cle) }
    /// Opacité de la ligne choisie, et la plus forte parmi les autres.
    var opacites: (choisie: CGFloat, autres: CGFloat)? {
        guard let chaude = etat.chaude, let choisie = contenu.opacite(de: chaude) else { return nil }
        return (choisie, contenu.cibles.filter { $0.cle != chaude }.compactMap { contenu.opacite(de: $0.cle) }.max() ?? 0)
    }
    var recentesVisibles: Bool { contenu.cibles.contains { $0.cle.hasPrefix("r:") } }
    func cleDuTitre(_ debut: String) -> String? {
        contenu.cibles.first { !$0.cle.hasPrefix("r:") && $0.fenetre.libelle.hasPrefix(debut) }?.cle
    }
    /// Première ligne sous les récentes et sa place à l'écran.
    var premiereLigne: (cle: String, cadre: NSRect)? {
        guard let cle = contenu.cibles.first(where: { !$0.cle.hasPrefix("r:") })?.cle, let ligne = contenu.cadre(de: cle) else { return nil }
        return (cle, fenetre.convertToScreen(contenu.convert(ligne, to: nil)))
    }
    func allerPourEssai(_ cle: String) {
        if let f = contenu.cibles.first(where: { $0.cle == cle })?.fenetre { aller(f) }
    }
    func approcherPourEssai() { if let ecran { approcher(ecran) } }
}

/// Ce qui reste de la réglette quand une fenêtre passe dessous.
private final class VueTrait: NSView {
    override func draw(_ dirtyRect: NSRect) {
        Theme.accent.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.width / 2, yRadius: bounds.width / 2).fill()
    }
}

/// Icônes des apps ouvertes, un point par fenêtre.
final class VueReglette: VueRetournee {
    private var groupes: [Groupe] = []
    /// Gardées ici : la réglette se redessine à chaque image quand elle grossit.
    private var icones: [pid_t: NSImage] = [:]
    private var devant: String?
    private var mince = false

    var superviewVerre: Verre? {
        var vue = superview
        while let v = vue { if let verre = v as? Verre { return verre }; vue = v.superview }
        return nil
    }

    func montrer(_ groupes: [Groupe], devant: String?, mince: Bool) {
        self.groupes = groupes
        icones = [:]
        for g in groupes { icones[g.pid] = NSRunningApplication(processIdentifier: g.pid)?.icon }
        self.devant = devant
        self.mince = mince
        needsDisplay = true
    }

    var pointsCreux: Int { groupes.reduce(0) { $0 + $1.fenetres.prefix(4).filter(\.rentree).count } }

    override func draw(_ dirtyRect: NSRect) {
        // Pendant l'animation, la réglette passe par toutes les largeurs entre le trait et les icônes.
        if mince, bounds.width < 12 {
            Theme.accent.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: bounds.width / 2, yRadius: bounds.width / 2).fill()
            return
        }
        let hauteur = 16 + CGFloat(groupes.count) * 40
        let centrage = NSAffineTransform()
        centrage.translateX(by: (bounds.width - 32) / 2, yBy: min(0, (bounds.height - hauteur) / 2))
        centrage.concat()
        for (i, g) in groupes.enumerated() {
            let y = 8 + CGFloat(i) * 40
            let actif = g.fenetres.contains { $0.cle == devant }
            if actif {
                // Du blanc sur un fond blanc ne se verrait pas.
                let surBlanc = Preferences.partagees.fondUni && !effectiveAppearance.estSombre
                Pastille.dessiner(surBlanc ? .puits : .blanche, dans: NSRect(x: CGFloat(Coins.margeReglette), y: y, width: 32 - 2 * CGFloat(Coins.margeReglette), height: 40), rayon: CGFloat(Coins.appActive), apparence: effectiveAppearance)
            }
            icones[g.pid]?
                .draw(in: NSRect(x: 6, y: y + 6, width: 20, height: 20), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            let points = g.fenetres.prefix(4).map { $0.cle == devant ? CGFloat(8) : 4 }
            var x = 16 - (points.reduce(0, +) + CGFloat(points.count - 1) * 2.5) / 2
            for (f, l) in zip(g.fenetres, points) {
                let point = NSRect(x: x, y: y + 30, width: l, height: 4)
                if f.rentree {
                    Theme.encre.setStroke()
                    NSBezierPath(ovalIn: point.insetBy(dx: 0.5, dy: 0.5)).stroke()
                } else {
                    (f.cle == devant ? Theme.lien : Theme.encre).setFill()
                    NSBezierPath(roundedRect: point, xRadius: 2, yRadius: 2).fill()
                }
                x += l + 2.5
            }
        }
    }
}
