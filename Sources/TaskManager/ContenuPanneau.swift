import AppKit
import Noyau
import QuartzCore

/// Ce que l'utilisateur peut faire depuis une ligne ou une vignette.
protocol ActionsPanneau: AnyObject {
    func survoler(_ cle: String)
    func aller(_ fenetre: Fenetre)
    func demanderRangement(_ fenetre: Fenetre, cle: String)
    func reduire(_ fenetre: Fenetre)
    func fermer(_ fenetre: Fenetre, cle: String, confirmee: Bool)
    func annulerFermeture()
    func reglerVerre()
    func activerApercus()
    func saisir(_ texte: String)
    func limiterAuBureau(_ oui: Bool)
}

struct EtatPanneau {
    var fenetres: [Fenetre] = []
    var saisie = ""
    var chaude: String?
    var aConfirmer: String?
    var avecApercus = false
    /// N'afficher que le bureau et l'écran du panneau.
    var iciSeulement = false

    var plusieursLieux: Bool { fenetres.contains { $0.lieu != nil } }
}

/// L'intérieur du panneau : recherche, fenêtres récentes, puis toutes les fenêtres par app.
final class ContenuPanneau: VueRetournee, NSSearchFieldDelegate {
    weak var actions: ActionsPanneau?
    let champ = NSSearchField()
    /// Choix du bureau : il reste en place quand la liste défile.
    private let corps = VueRetournee()
    private let liste = VueRetournee()
    private let lentille = Lentille()
    private let defilement = NSScrollView()
    private let pied = VueRetournee()
    /// Hauteur du contenu, sans l'espace ajouté quand il défile.
    private var hauteurContenu: CGFloat = 0
    private static let bord = CGFloat(Disposition.bord)
    private static let fondu: CGFloat = 30
    /// La liste passe un peu sous la recherche et sur les côtés : les ombres ne sont pas coupées.
    private static let debord: CGFloat = 10
    private(set) var cibles: [(cle: String, fenetre: Fenetre)] = []
    private var vues: [String: VueCible] = [:]
    /// Éléments qui suivent le panneau à l'ouverture, avec leur rang.
    private var entrants: [(vue: NSView, rang: Int)] = []
    private var filets: [Filet] = []
    /// En-têtes des groupes, avec les fenêtres qu'ils annoncent.
    private var entetes: [(vue: VueRetournee, cles: Set<String>)] = []
    private var entree: (debut: CFTimeInterval, sens: CGFloat)?

    /// Recherche affichée.
    private var saisie = ""
    private lazy var goutte = BoutonMac(frame: .zero, icone: "drop.halffull", description: "Régler le verre") {
        [weak self] in self?.actions?.reglerVerre()
    }
    private var mesures = Disposition.mesurer([], avecRecentes: false, avecBureaux: false, avecApercus: true, dans: Place(largeur: 0, hauteur: 0))
    private var utile: CGFloat { CGFloat(mesures.largeur) - 2 * Self.bord }

    override init(frame: NSRect) {
        super.init(frame: frame)
        construireRecherche()
        defilement.documentView = liste
        defilement.drawsBackground = false
        defilement.hasVerticalScroller = false
        defilement.verticalScrollElasticity = .automatic
        defilement.wantsLayer = true
        liste.addSubview(lentille)
        for vue in [defilement, champ, goutte, corps, pied] { addSubview(vue) }
    }

    required init?(coder: NSCoder) { nil }

    private func construireRecherche() {
        champ.controlSize = .extraLarge
        champ.focusRingType = .none
        champ.font = .systemFont(ofSize: 15)
        champ.placeholderAttributedString = NSAttributedString(string: "Rechercher une fenêtre", attributes: [
            .font: NSFont.systemFont(ofSize: 15), .foregroundColor: Theme.encreDouce,
        ])
        champ.delegate = self
        // Le bouton d'effacement n'est pas une frappe : il prévient par l'action.
        champ.target = self
        champ.action = #selector(effacer)
        champ.setAccessibilityLabel("Rechercher une fenêtre")
        disposerRecherche()
    }

    /// Le réglage du verre est à côté de la recherche : la liste garde toute la hauteur.
    private func disposerRecherche() {
        let h = CGFloat(Disposition.recherche)
        // Le champ de macOS a sa propre hauteur : il se centre à côté du bouton.
        let naturelle = min(champ.intrinsicContentSize.height, h)
        champ.frame = NSRect(x: Self.bord, y: Self.bord + ((h - naturelle) / 2).rounded(), width: utile - h - 10, height: naturelle)
        goutte.frame = NSRect(x: Self.bord + utile - h, y: Self.bord, width: h, height: h)
    }

    @objc private func effacer() { if champ.stringValue.isEmpty, !saisie.isEmpty { actions?.saisir("") } }

    func controlTextDidChange(_ notification: Notification) { actions?.saisir(champ.stringValue) }

    /// Mesures pour toutes les fenêtres : une recherche ne change ni la largeur ni la hauteur des lignes.
    static func mesurer(_ etat: EtatPanneau, numeros: Numeros, dans place: Place) -> MesuresPanneau {
        let (groupes, recentes) = plan(etat, numeros)
        return Disposition.mesurer(groupes, avecRecentes: !recentes.isEmpty, avecBureaux: etat.plusieursLieux,
                                   avecApercus: etat.avecApercus, dans: place)
    }

    /// Hauteur voulue, avant de dessiner.
    static func hauteur(_ etat: EtatPanneau, _ mesures: MesuresPanneau, numeros: Numeros, dans place: Place) -> CGFloat {
        let (groupes, recentes) = plan(etat, numeros)
        var m = mesures
        m.avecRecentes = m.avecRecentes && !recentes.isEmpty
        return CGFloat(Disposition.hauteurPanneau(groupes, m, avecBureaux: etat.plusieursLieux && !cherche(etat), dans: place))
    }

    private static func cherche(_ etat: EtatPanneau) -> Bool { !etat.saisie.trimmingCharacters(in: .whitespaces).isEmpty }

    private static func plan(_ etat: EtatPanneau, _ numeros: Numeros) -> ([Groupe], [Fenetre]) {
        let cherche = cherche(etat)
        let portee = etat.iciSeulement ? etat.fenetres.filter { $0.lieu == nil } : etat.fenetres
        let retenues = cherche
            ? etat.fenetres.filter { Recherche.rang(titre: $0.libelle, app: $0.app, saisie: etat.saisie) != nil }
            : portee
        let groupes = Disposition.grouper(retenues) { $0.identifiant.flatMap(numeros.numero(de:)) }
        return (groupes, cherche ? [] : Disposition.recentes(portee))
    }

    func montrer(_ etat: EtatPanneau, _ mesures: MesuresPanneau, numeros: Numeros, apercus: Apercus) {
        #if ESSAIS
        Self.reconstructions += 1
        #endif
        self.mesures = mesures
        saisie = etat.saisie
        disposerRecherche()
        let (groupes, dernieres) = Self.plan(etat, numeros)
        let recentes = mesures.avecRecentes ? dernieres : []
        var m = mesures
        m.avecRecentes = !recentes.isEmpty
        let plan = Disposition.planifier(groupes, m)
        corps.subviews.forEach { $0.removeFromSuperview() }
        // La sélection reste en place : la retirer et la remettre lui ferait perdre son sens vertical.
        for vue in liste.subviews where vue !== lentille { vue.removeFromSuperview() }
        cibles = []
        vues = [:]
        entrants = []
        filets = []
        entetes = []

        let avecBureaux = etat.plusieursLieux && !Self.cherche(etat)
        if avecBureaux {
            corps.addSubview(SegmentsVerre(["Partout", "Ce bureau"], choisi: etat.iciSeulement ? 1 : 0, largeur: utile, description: "Fenêtres à montrer") {
                [weak self] in self?.actions?.limiterAuBureau($0 == 1)
            })
        }
        corps.frame = NSRect(x: Self.bord, y: CGFloat(Disposition.entete), width: utile, height: avecBureaux ? CGFloat(Disposition.bureaux) : 0)

        // D'abord les cartes, puis la sélection, puis ce qui se lit.
        let x = Self.debord
        var y = Self.debord + CGFloat(m.recentes)
        for (i, carte) in plan.cartes.enumerated() {
            let fond = Pastille(.carte, rayon: CGFloat(Coins.carte), frame: NSRect(x: x, y: y + CGFloat(carte.y), width: utile, height: CGFloat(carte.hauteur)))
            poser(fond, rang: i + 1, sousLaSelection: true)
        }
        // Les filets commencent sous le titre, pas sous la vignette.
        let retrait = LigneFenetre.debutTitre(hauteur: CGFloat(m.hauteurLigne), avecApercu: etat.avecApercus)
        for (i, (groupe, carte)) in zip(groupes, plan.cartes).enumerated() {
            for (j, haut) in carte.filets.enumerated() {
                let gauche = x + CGFloat(m.marge) + retrait
                let cadre = NSRect(x: gauche, y: y + CGFloat(haut), width: x + utile - CGFloat(m.marge) - 12 - gauche, height: 1)
                let filet = Filet(frame: cadre, entre: groupe.fenetres[j].cle, et: groupe.fenetres[j + 1].cle)
                poser(filet, rang: i + 1, sousLaSelection: true)
                filets.append(filet)
            }
        }

        if !recentes.isEmpty {
            poserTitre("Récentes", y: Self.debord)
            let largeur = (utile - 32) / 3
            for (i, f) in recentes.enumerated() {
                let carte = CarteRecente(cle: "r:" + f.cle, fenetre: f, actions: actions, image: apercus.image(de: f))
                carte.frame = NSRect(x: x + CGFloat(i) * (largeur + 16), y: Self.debord + 28, width: largeur, height: CGFloat(m.carteRecente))
                carte.disposer()
                ajouter(carte, rang: 0)
            }
            poserTitre(etat.iciSeulement ? "Sur ce bureau" : "Toutes les fenêtres", y: y - 28)
        }

        let devant = etat.fenetres.first?.cle
        let marge = CGFloat(m.marge)
        for (i, (groupe, carte)) in zip(groupes, plan.cartes).enumerated() {
            let icone = NSRunningApplication(processIdentifier: groupe.pid)?.icon
            if carte.avecEntete {
                let entete = VueRetournee(frame: NSRect(x: x + marge + 8, y: y + CGFloat(carte.y) + marge + 1, width: utile - 2 * marge - 20, height: 26))
                let image = NSImageView(frame: NSRect(x: -1, y: 2, width: 22, height: 22))
                image.image = icone
                image.imageScaling = .scaleProportionallyUpOrDown
                let nom = texte(groupe.fenetres[0].app, taille: 13, graisse: .semibold)
                nom.frame = NSRect(x: 28, y: 4, width: entete.bounds.width - 28, height: 17)
                entete.addSubview(image)
                entete.addSubview(nom)
                poser(entete, rang: i + 1)
                entetes.append((entete, Set(groupe.fenetres.map(\.cle))))
            }
            for (f, haut) in zip(groupe.fenetres, carte.lignes) {
                let ligne = LigneFenetre(
                    cle: f.cle, fenetre: f, actions: actions, image: apercus.image(de: f), icone: icone, avecApercu: etat.avecApercus,
                    active: f.cle == devant, numero: f.identifiant.flatMap(numeros.numero(de:)), autorisee: autorisee(f),
                    seule: !carte.avecEntete, deuxLignes: m.titreSurDeuxLignes
                )
                ligne.frame = NSRect(x: x + marge, y: y + CGFloat(haut), width: utile - 2 * marge, height: CGFloat(m.hauteurLigne))
                ligne.disposer()
                ajouter(ligne, rang: i + 1)
            }
        }
        if groupes.isEmpty {
            let vide = texte(etat.saisie.isEmpty ? "Aucune fenêtre ouverte sur ce bureau." : "Aucune fenêtre ne correspond.",
                             couleur: Theme.encreDouce)
            vide.frame = NSRect(x: x + 4, y: y + 12, width: 340, height: 18)
            liste.addSubview(vide)
        }
        y += CGFloat(plan.hauteur)
        hauteurContenu = y
        liste.frame = NSRect(x: 0, y: 0, width: utile + 2 * Self.debord, height: hauteurContenu)
        lentille.frame = liste.bounds
        construirePied(etat)
        needsLayout = true
        layoutSubtreeIfNeeded()
        marquer(chaude: etat.chaude, aConfirmer: etat.aConfirmer, defiler: false, anime: false)
        animerEntree()
    }

    private func poserTitre(_ mot: String, y: CGFloat) {
        let titre = texte(mot, taille: 13, graisse: .semibold, couleur: Theme.encreDouce)
        titre.frame = NSRect(x: Self.debord + 4, y: y, width: 250, height: 18)
        liste.addSubview(titre)
    }

    /// Les cartes suivent le panneau l'une après l'autre. `sens` : -1 depuis la gauche, 1 depuis la droite.
    func entrer(sens: CGFloat) {
        entree = (CACurrentMediaTime(), sens)
        animerEntree()
    }

    /// La liste peut être refaite pendant l'ouverture : le mouvement reprend alors où il en était.
    private func animerEntree() {
        guard let entree, !Preferences.partagees.sansMouvement, CACurrentMediaTime() - entree.debut < 0.9 else { return }
        for (vue, rang) in entrants {
            vue.wantsLayer = true
            guard let couche = vue.layer else { continue }
            func ressort(_ cle: String, _ depart: CGFloat, _ arrivee: CGFloat) {
                let a = CASpringAnimation(perceptualDuration: ReglageRessort.carte.duree, bounce: CGFloat(ReglageRessort.carte.rebond))
                a.keyPath = cle
                a.fromValue = depart
                a.toValue = arrivee
                a.duration = a.settlingDuration
                a.beginTime = couche.convertTime(entree.debut, from: nil) + 0.035 + Double(min(rang, 8)) * 0.028
                a.fillMode = .backwards
                couche.add(a, forKey: "entree-" + cle)
            }
            ressort("transform.translation.x", entree.sens * 26, 0)
            ressort("opacity", 0, 1)
        }
    }

    private var autorisations: [Int32: Bool] = [:]

    private func autorisee(_ f: Fenetre) -> Bool {
        if let connue = autorisations[f.pid] { return connue }
        let reponse = NSRunningApplication(processIdentifier: f.pid)?.bundleIdentifier.map(Autorisations.peutControler) ?? false
        autorisations[f.pid] = reponse
        return reponse
    }

    func oublierAutorisations() { autorisations = [:] }

    private func poser(_ vue: NSView, rang: Int, sousLaSelection: Bool = false) {
        if sousLaSelection { liste.addSubview(vue, positioned: .below, relativeTo: lentille) } else { liste.addSubview(vue) }
        entrants.append((vue, rang))
    }

    private func ajouter(_ vue: VueCible, rang: Int) {
        poser(vue, rang: rang)
        cibles.append((vue.cle, vue.fenetre))
        vues[vue.cle] = vue
    }

    override func layout() {
        super.layout()
        let haut = corps.frame.maxY - Self.debord
        let bas = CGFloat(mesures.pied)
        defilement.frame = NSRect(x: Self.bord - Self.debord, y: haut, width: utile + 2 * Self.debord, height: max(bounds.height - haut - bas, 0))
        pied.frame = NSRect(x: Self.bord, y: bounds.height - bas, width: utile, height: bas)
        estomper()
    }

    /// Une liste trop longue s'estompe en bas, pour montrer qu'elle continue, et en haut, sous la recherche.
    private func estomper() {
        let defile = hauteurContenu > defilement.bounds.height + 0.5
        liste.setFrameSize(NSSize(width: utile + 2 * Self.debord, height: hauteurContenu + (defile ? Self.bord : 0)))
        guard defile, let couche = defilement.layer, defilement.bounds.height > Self.fondu else {
            defilement.layer?.mask = nil
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let masque = couche.mask as? CAGradientLayer ?? CAGradientLayer()
        masque.frame = couche.bounds
        masque.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        let h = defilement.bounds.height
        masque.locations = [0, Self.debord / h, 1 - Self.fondu / h, 1].map { NSNumber(value: Double($0)) }
        // Selon les vues parentes, le haut de la couche est en 0 ou en 1.
        let hautEnZero = couche.contentsAreFlipped()
        masque.startPoint = CGPoint(x: 0.5, y: hautEnZero ? 0 : 1)
        masque.endPoint = CGPoint(x: 0.5, y: hautEnZero ? 1 : 0)
        couche.mask = masque
        CATransaction.commit()
    }

    /// Sans aperçus, une ligne en bas propose de les activer.
    private func construirePied(_ etat: EtatPanneau) {
        pied.subviews.forEach { $0.removeFromSuperview() }
        guard !etat.avecApercus else { return }
        let debut = (utile - 212) / 2
        let champ = texte("Aperçus désactivés", taille: 12, couleur: Theme.encreDouce)
        champ.frame = NSRect(x: debut, y: 12, width: 116, height: 16)
        pied.addSubview(champ)
        pied.addSubview(BoutonVerre(frame: NSRect(x: debut + 116, y: 6, width: 96, height: 28), variante: .aucune, titre: "Les activer…",
                                    couleur: Theme.lien, description: "Activer les aperçus") { [weak self] in
            self?.actions?.activerApercus()
        })
    }

    // MARK: Mises à jour légères

    /// `defiler` : le choix vient du clavier. La liste le garde visible, et la sélection glisse jusqu'à lui.
    /// `anime` : faux quand la liste vient d'être refaite, pour reprendre l'état d'avant sans clignoter.
    func marquer(chaude: String?, aConfirmer: String?, defiler: Bool, anime: Bool = true) {
        for (cle, vue) in vues { vue.marquer(chaude: cle == chaude, aConfirmer: cle == aConfirmer) }
        let vue = chaude.flatMap { vues[$0] }
        let entouree = Theme.selectionEntouree, anime = anime && !Preferences.partagees.sansMouvement
        // Rien ne s'estompe tant qu'aucune fenêtre n'est désignée.
        let estompe = !entouree && vue != nil
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.2
            for (cle, v) in vues { v.attenuer(estompe && cle != chaude, anime: anime) }
            for e in entetes { e.vue.attenuer(estompe && !e.cles.contains(chaude ?? ""), anime: anime) }
            for f in filets { f.marquer(chaude: entouree ? chaude : nil, estompe: estompe, anime: anime) }
        }
        // Autour d'une vignette récente, la sélection déborde un peu.
        let recente = vue is CarteRecente, debord = CGFloat(Coins.debordRecente)
        var cadre = vue?.frame
        if recente, let c = cadre {
            cadre = NSRect(x: c.minX - debord, y: c.minY - debord, width: c.width + 2 * debord, height: c.height + 2 * debord - 1)
        }
        let rayon = recente ? Coins.selectionRecente : Coins.dans(Coins.carte, marge: mesures.marge)
        lentille.viser(cadre, cle: chaude, rayon: CGFloat(rayon), glisse: defiler)
        guard defiler, let vue else { return }
        // La ligne choisie reste entre les deux fondus.
        liste.scrollToVisible(defilement.layer?.mask == nil ? vue.frame : vue.frame.insetBy(dx: 0, dy: -Self.fondu))
    }

    func poser(_ image: NSImage?, sur identifiant: UInt32) {
        for vue in vues.values where vue.fenetre.identifiant == identifiant { vue.poser(image) }
    }

    /// À appeler une fois les vues à l'écran.
    func verifierSelection() { lentille.verifierSens() }

    // Pour les vérifications automatiques.
    #if ESSAIS
    static var reconstructions = 0
    #endif
    func aUnApercu(_ cle: String) -> Bool { vues[cle]?.vignette.image != nil }
    /// Opacité des éléments d'une ligne.
    func opacite(de cle: String) -> CGFloat? { vues[cle]?.subviews.first?.alphaValue }
    var selection: NSRect { lentille.convert(lentille.cadreAffiche, to: self) }
    var selectionEnMouvement: Bool { lentille.enMouvement }

    /// Position d'une ligne, pour placer une bulle à côté.
    func cadre(de cle: String) -> NSRect? { vues[cle].map { $0.convert($0.bounds, to: self) } }
}

/// Trait discret entre deux fenêtres de la même app. Il s'efface contre la sélection, qui délimite déjà la ligne.
private final class Filet: NSView {
    private let voisines: [String]
    /// Le trait s'efface à part : l'entrée des cartes anime déjà l'opacité de la vue entière.
    private let trait: NSView

    init(frame: NSRect, entre dessus: String, et dessous: String) {
        voisines = [dessus, dessous]
        trait = separateur(NSRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        addSubview(trait)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// L'opacité où va le fondu : celle du trait est intermédiaire tant qu'il dure.
    private var visee: CGFloat = 1

    /// `chaude` : la fenêtre entourée, s'il y en a une. À appeler dans un groupe d'animation, qui donne la durée.
    func marquer(chaude: String?, estompe: Bool, anime: Bool) {
        let contreLaSelection = chaude.map { voisines.contains($0) } ?? false
        let opacite: CGFloat = contreLaSelection ? 0 : estompe ? 0.5 : 1
        guard opacite != visee else { return }
        visee = opacite
        if anime { trait.animator().alphaValue = opacite } else { trait.alphaValue = opacite }
    }
}

/// Une fenêtre qu'on peut survoler et choisir.
class VueCible: VueRetournee {
    let cle: String
    let fenetre: Fenetre
    weak var actions: ActionsPanneau?
    let vignette = Vignette()
    private(set) var chaude = false

    init(cle: String, fenetre: Fenetre, actions: ActionsPanneau?) {
        self.cle = cle
        self.fenetre = fenetre
        self.actions = actions
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Aller à \(fenetre.libelle), \(fenetre.app)" + (fenetre.lieu.map { ", " + $0 } ?? ""))
    }

    required init?(coder: NSCoder) { nil }

    func marquer(chaude: Bool, aConfirmer: Bool) {
        self.chaude = chaude
        vignette.soulevee = chaude && !Theme.selectionEntouree
    }
    func poser(_ image: NSImage?) { vignette.image = image }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    // Un déplacement réel : la liste qui glisse sous un pointeur immobile ne doit rien choisir.
    override func mouseMoved(with event: NSEvent) { if !chaude { actions?.survoler(cle) } }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { actions?.aller(fenetre) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { actions?.aller(fenetre); return true }
}

final class CarteRecente: VueCible {
    private let titre: NSTextField

    init(cle: String, fenetre: Fenetre, actions: ActionsPanneau?, image: NSImage?) {
        titre = texte(fenetre.libelle, taille: 13, graisse: .medium)
        super.init(cle: cle, fenetre: fenetre, actions: actions)
        vignette.rayon = CGFloat(Coins.vignette)
        vignette.icone = NSRunningApplication(processIdentifier: fenetre.pid)?.icon
        vignette.pastille = (27, 5, 6)
        vignette.image = image
        for vue in [vignette, titre] as [NSView] { addSubview(vue) }
    }

    required init?(coder: NSCoder) { nil }

    func disposer() {
        vignette.cadre = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - 28)
        titre.frame = NSRect(x: 0, y: bounds.height - 18, width: bounds.width, height: 18)
    }
}

final class LigneFenetre: VueCible {
    /// Le titre et le détail. Au survol, ils ne bougent pas : ils s'estompent sous les boutons.
    private let textes = VueRetournee()
    private let titre: NSTextField
    private let detail: NSTextField
    /// Sans en-tête de groupe, l'app est nommée sous le titre, avec sa petite icône.
    private let petiteIcone: NSImageView?
    /// L'écran ou le bureau, quand la fenêtre n'est pas sous les yeux. Au survol, elle prend la place du nom de l'app.
    private let capsule: CapsuleLieu?
    private let numero: NSTextField
    private let avecApercu: Bool
    private let deuxLignes: Bool
    private var boutons: [NSView] = []
    private var confirmation: [NSView] = []

    init(cle: String, fenetre: Fenetre, actions: ActionsPanneau?, image: NSImage?, icone: NSImage?, avecApercu: Bool, active: Bool,
         numero valeur: Int?, autorisee: Bool, seule: Bool, deuxLignes: Bool) {
        self.avecApercu = avecApercu
        self.deuxLignes = deuxLignes
        titre = texte(fenetre.libelle, taille: 14, graisse: .medium)
        let etat = !autorisee ? "à autoriser" : fenetre.reduite ? "réduite" : fenetre.masquee ? "masquée" : fenetre.lieu == nil && active ? "active" : nil
        capsule = etat == nil ? fenetre.lieuCourt.map { CapsuleLieu($0, bureau: fenetre.autreBureau) } : nil
        let mot = seule ? [fenetre.app, etat].compactMap { $0 }.joined(separator: ", ") : etat.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? ""
        detail = texte(mot, taille: 12, couleur: Theme.encreDouce)
        petiteIcone = seule ? NSImageView() : nil
        petiteIcone?.image = icone
        petiteIcone?.imageScaling = .scaleProportionallyUpOrDown
        numero = texte(valeur.flatMap { $0 < 10 ? String($0) : nil } ?? "", taille: 13, graisse: .medium, couleur: Theme.encreDouce)
        numero.alignment = .center
        super.init(cle: cle, fenetre: fenetre, actions: actions)
        vignette.icone = icone
        vignette.image = image
        vignette.estompee = fenetre.rentree
        if deuxLignes {
            titre.maximumNumberOfLines = 2
            titre.lineBreakMode = .byWordWrapping
            titre.cell?.wraps = true
        }
        textes.wantsLayer = true
        for vue in [titre, detail] { textes.addSubview(vue) }
        if let petiteIcone { textes.addSubview(petiteIcone) }
        for vue in [textes, numero] as [NSView] { addSubview(vue) }
        if avecApercu { addSubview(vignette) }
        if let capsule { addSubview(capsule) }
    }

    required init?(coder: NSCoder) { nil }

    private static func largeurVignette(_ hauteur: CGFloat) -> CGFloat { (hauteur * 1.55).rounded() }

    static func debutTitre(hauteur: CGFloat, avecApercu: Bool) -> CGFloat { avecApercu ? 8 + largeurVignette(hauteur - 16) + 14 : 10 }

    func disposer() {
        let h = bounds.height - 16
        vignette.rayon = 6
        vignette.cadre = NSRect(x: 8, y: 8, width: Self.largeurVignette(h), height: h)
        numero.frame = NSRect(x: bounds.width - 30, y: (bounds.height - 17) / 2, width: 18, height: 17)
        disposerTextes()
        marquer(chaude: false, aConfirmer: false)
    }

    override func marquer(chaude: Bool, aConfirmer: Bool) {
        super.marquer(chaude: chaude, aConfirmer: aConfirmer)
        numero.isHidden = chaude
        if chaude, !aConfirmer, boutons.isEmpty { creerBoutons() }
        if chaude, aConfirmer, confirmation.isEmpty { creerConfirmation() }
        boutons.forEach { $0.isHidden = !chaude || aConfirmer }
        confirmation.forEach { $0.isHidden = !chaude || !aConfirmer }

        let fin = chaude ? bounds.width - (aConfirmer ? 156 : 126) : nil
        estomper(jusqua: fin)
        placerCapsule(jusqua: fin)
    }

    /// Les textes disparaissent avant `x`, là où commencent les boutons.
    private func estomper(jusqua x: CGFloat?) {
        guard let couche = textes.layer, let x, textes.frame.width > 0 else {
            textes.layer?.mask = nil
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let masque = CAGradientLayer()
        masque.frame = couche.bounds
        masque.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
        let fin = min(max((x - 6 - textes.frame.minX) / textes.frame.width, 0.05), 1)
        masque.startPoint = CGPoint(x: max(fin - 26 / textes.frame.width, 0), y: 0.5)
        masque.endPoint = CGPoint(x: fin, y: 0.5)
        couche.mask = masque
        CATransaction.commit()
    }

    /// Sous le titre, après le nom de l'app. Elle reste entière : au survol, le nom lui laisse la place, et l'icône suffit.
    private func placerCapsule(jusqua x: CGFloat?) {
        guard let capsule else { return }
        // Sans icône, elle s'aligne sur les lettres du titre, que leur champ décale de 2 points.
        let retrait: CGFloat = petiteIcone == nil ? 2 : 22, place = (x.map { $0 - 6 } ?? textes.frame.maxX) - textes.frame.minX - retrait
        let voulue = min(capsule.largeur, max(place, 0))
        let nom = detail.stringValue.isEmpty ? 0 : min(detail.largeurEntiere, max(place - voulue - 4, 0))
        detail.isHidden = x != nil
        detail.frame.size.width = nom
        capsule.frame = NSRect(x: textes.frame.minX + retrait + (x != nil || nom == 0 ? 0 : nom + 4), y: titre.frame.maxY + 1, width: voulue, height: CapsuleLieu.hauteur)
    }

    private func disposerTextes() {
        let gauche = Self.debutTitre(hauteur: bounds.height, avecApercu: avecApercu)
        let largeur = max(bounds.width - gauche - 42, 20)
        textes.frame = NSRect(x: gauche, y: 0, width: largeur, height: bounds.height)
        let voulue = deuxLignes ? titre.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: largeur, height: 1000)).height ?? 18 : 18
        let hauteurTitre = min(max(ceil(voulue), 18), 36)
        let hauteurDetail: CGFloat = capsule != nil ? 1 + CapsuleLieu.hauteur : detail.stringValue.isEmpty ? 0 : 17
        let y = ((bounds.height - hauteurTitre - hauteurDetail) / 2).rounded()
        titre.frame = NSRect(x: 0, y: y, width: largeur, height: hauteurTitre)
        let retrait: CGFloat = petiteIcone == nil ? 0 : 22
        let ligne = y + hauteurTitre + (capsule == nil ? 0 : 1)
        petiteIcone?.frame = NSRect(x: 0, y: ligne, width: 17, height: 17)
        detail.frame = NSRect(x: retrait, y: ligne + 1, width: max(largeur - retrait, 10), height: 16)
    }

    private func creerBoutons() {
        let y = (bounds.height - 30) / 2
        let f = fenetre
        func bouton(_ x: CGFloat, _ icone: String, _ description: String, _ action: @escaping () -> Void) {
            let b = BoutonMac(frame: NSRect(x: bounds.width - x, y: y, width: 30, height: 30), icone: icone, discret: true, description: description, action: action)
            boutons.append(b)
            addSubview(b)
        }
        bouton(126, "rectangle.split.2x1", "Ranger la fenêtre") { [weak self] in
            guard let self else { return }
            self.actions?.demanderRangement(f, cle: self.cle)
        }
        bouton(90, f.rentree ? "plus" : "minus", f.rentree ? "Rétablir la fenêtre" : "Réduire la fenêtre") { [weak self] in
            self?.actions?.reduire(f)
        }
        // Fermer reste à l'écart : un clic à côté de Réduire ne doit pas coûter une fenêtre.
        bouton(42, "xmark", "Fermer la fenêtre") { [weak self] in
            guard let self else { return }
            self.actions?.fermer(f, cle: self.cle, confirmee: false)
        }
    }

    private func creerConfirmation() {
        let y = (bounds.height - 30) / 2
        let f = fenetre
        // « Annuler » prend la place du bouton de fermeture : un double clic ne ferme rien.
        let fermer = BoutonVerre(frame: NSRect(x: bounds.width - 156, y: y, width: 68, height: 30), variante: .danger, titre: "Fermer",
                                 couleur: .white, description: "Confirmer la fermeture") { [weak self] in
            guard let self else { return }
            self.actions?.fermer(f, cle: self.cle, confirmee: true)
        }
        let annuler = BoutonMac(frame: NSRect(x: bounds.width - 84, y: y, width: 74, height: 30), titre: "Annuler",
                                description: "Annuler la fermeture") { [weak self] in
            self?.actions?.annulerFermeture()
        }
        confirmation = [fermer, annuler]
        confirmation.forEach(addSubview)
    }
}
