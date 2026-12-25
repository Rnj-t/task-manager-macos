import AppKit
import Noyau

/// Premier lancement : bienvenue, choix des apps, aperçus, puis le geste.
final class Accueil {
    private var fenetre: FenetreVerre?
    private var contenu: ContenuAccueil?
    private var minuterie: Timer?
    var surFin: () -> Void = {}

    static var dejaVu: Bool {
        get { UserDefaults.standard.bool(forKey: "accueilVu") }
        set { UserDefaults.standard.set(newValue, forKey: "accueilVu") }
    }

    /// `renouvellement` : l'app est déjà connue, seules ses autorisations sont à redonner.
    func ouvrir(etape: Int = 0, renouvellement: Bool = false) {
        if fenetre == nil {
            let c = ContenuAccueil()
            c.fin = { [weak self] in self?.fermer() }
            fenetre = FenetreVerre(contenu: c, rayon: 28, titre: "Bienvenue dans Task Manager")
            contenu = c
            minuterie = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak c] _ in c?.verifier() }
        }
        contenu?.renouvellement = renouvellement
        contenu?.aller(etape)
        fenetre?.montrer()
    }

    /// Le panneau vient de s'ouvrir : le geste est acquis.
    func panneauOuvert() { contenu?.reussir() }

    func fermer() {
        minuterie?.invalidate()
        minuterie = nil
        fenetre?.orderOut(nil)
        fenetre = nil
        contenu = nil
        Self.dejaVu = true
        surFin()
    }

    var cadre: NSRect? {
        get { fenetre?.cadreVerre }
        set { if let newValue { fenetre?.cadreVerre = newValue } }
    }
}

private final class ContenuAccueil: VueRetournee {
    var fin: () -> Void = {}
    var renouvellement = false
    private var etape = 0
    private var reussi = false
    private var etat: [Bool] = []
    private static let l: CGFloat = 620, h: CGFloat = 520

    init() { super.init(frame: NSRect(x: 0, y: 0, width: Self.l, height: Self.h)) }
    required init?(coder: NSCoder) { nil }

    func aller(_ e: Int) {
        etape = min(max(e, 0), 3)
        dessiner()
    }

    func reussir() {
        guard etape == 3, !reussi else { return }
        reussi = true
        dessiner()
    }

    private func etatActuel() -> [Bool] { Autorisations.appsOuvertes().map(\.autorisee) + [Apercus.autorises] }
    func verifier() { if etatActuel() != etat { dessiner() } }

    private func centrer(_ phrase: String, _ taille: CGFloat, _ graisse: NSFont.Weight, y: CGFloat, largeur: CGFloat, h: CGFloat, couleur: NSColor = Theme.encre) {
        let t = NSTextField(wrappingLabelWithString: phrase)
        t.font = .systemFont(ofSize: taille, weight: graisse)
        t.textColor = couleur
        t.alignment = .center
        t.isSelectable = false
        t.frame = NSRect(x: (Self.l - largeur) / 2, y: y, width: largeur, height: h)
        addSubview(t)
    }

    private func dessiner() {
        subviews.forEach { $0.removeFromSuperview() }
        etat = etatActuel()
        let apps = Autorisations.appsOuvertes()
        let permises = apps.filter(\.autorisee).count
        var suite = "Continuer"
        var action: () -> Void = { [weak self] in self.map { $0.aller($0.etape + 1) } }

        switch etape {
        case 0:
            suite = "Commencer"
            let icone = NSImageView(frame: NSRect(x: (Self.l - 132) / 2, y: 78, width: 132, height: 132))
            icone.image = Icone.image(132)
            addSubview(icone)
            centrer("Bienvenue dans Task Manager", 32, .bold, y: 238, largeur: 560, h: 42)
            centrer("Toutes vos fenêtres vous attendent au bord de l’écran. Deux autorisations et un geste suffisent pour commencer.",
                    16, .regular, y: 292, largeur: 430, h: 72, couleur: Theme.encreDouce)
        case 1 where permises == 0:
            suite = "Ouvrir Réglages"
            action = { Autorisations.ouvrirReglagesSysteme() }
            consignes()
        case 1:
            let reste = apps.count - permises
            centrer(reste == 0 ? "Toutes vos apps ouvertes sont autorisées" : "\(permises) \(permises > 1 ? "apps autorisées" : "app autorisée") sur \(apps.count)",
                    26, .bold, y: 60, largeur: 560, h: 34)
            centrer(reste == 0 ? "Si vous installez une nouvelle app, Task Manager vous proposera de l’ajouter."
                        : "Les fenêtres des autres apps restent dans la liste, avec la mention « à autoriser ». Les choisir ouvre leur app.",
                    15, .regular, y: 102, largeur: 460, h: 50, couleur: Theme.encreDouce)
            for (i, a) in apps.prefix(8).enumerated() {
                addSubview(CaseApp(a.app, autorisee: a.autorisee,
                                   frame: NSRect(x: 70 + CGFloat(i % 2) * 244, y: 164 + CGFloat(i / 2) * 64, width: 236, height: 56)) {
                    if !a.autorisee { Autorisations.demander(pour: a.identifiant) }
                })
            }
        case 2:
            let oui = Apercus.autorises
            suite = oui ? "Continuer" : "Sans aperçus"
            centrer("Voir vos fenêtres en aperçu", 26, .bold, y: 116, largeur: 560, h: 34)
            centrer("Pour afficher ces images, macOS exige l’autorisation d’enregistrer l’écran. Sans elle, vous verrez les icônes et les titres. Vous pourrez changer d’avis dans les réglages.",
                    15, .regular, y: 160, largeur: 440, h: 72, couleur: Theme.encreDouce)
            addSubview(Pastille(.puits, rayon: 18, frame: NSRect(x: 80, y: 250, width: 460, height: 98)))
            let chemin = texte("Réglages Système › Confidentialité et sécurité › Enregistrement de l’écran", taille: 12, couleur: Theme.encreDouce)
            chemin.frame = NSRect(x: 96, y: 264, width: 428, height: 16)
            addSubview(chemin)
            let icone = NSImageView(frame: NSRect(x: 96, y: 298, width: 32, height: 32))
            icone.image = Icone.image(32)
            addSubview(icone)
            let nom = texte("Task Manager", taille: 15, graisse: .semibold)
            nom.frame = NSRect(x: 140, y: 304, width: 200, height: 20)
            addSubview(nom)
            let inter = Interrupteur(oui, description: "Enregistrement de l’écran") { [weak self] _ in
                Apercus.demander()
                self?.dessiner()
            }
            inter.setFrameOrigin(NSPoint(x: 524 - inter.frame.width, y: 314 - inter.frame.height / 2))
            addSubview(inter)
        default:
            suite = reussi ? "Terminer" : "Plus tard"
            action = { [weak self] in self?.fin() }
            geste()
        }
        navigation(suite, action)
    }

    private func consignes() {
        centrer("Choisir les apps à gérer", 26, .bold, y: 48, largeur: 560, h: 34)
        centrer(renouvellement ? "Pour plus de sécurité, cette version vous demande de redonner ses autorisations à Task Manager, une seule fois."
                    : "macOS vous laisse décider quelles fenêtres Task Manager peut activer, réduire ou ranger.",
                15, .regular, y: 90, largeur: 460, h: 46, couleur: Theme.encreDouce)
        addSubview(Pastille(.puits, rayon: 18, frame: NSRect(x: 70, y: 150, width: 480, height: 206)))
        let chemin = texte(Autorisations.cheminReglages, taille: 12, couleur: Theme.encreDouce)
        chemin.maximumNumberOfLines = 2
        chemin.lineBreakMode = .byWordWrapping
        chemin.frame = NSRect(x: 86, y: 162, width: 448, height: 32)
        addSubview(chemin)
        let etapes: [(String, String)] = Autorisations.parApp ? [
            ("Autorisez Task Manager", "S’il n’est pas dans la liste, ajoutez-le avec le bouton +."),
            ("Cliquez sur « Choisir des apps »", "Task Manager n’a pas besoin de l’accès complet à votre Mac."),
            ("Cochez vos apps, réglées sur « À tout moment »", "Avec « Demander d’abord », macOS vous interrompt pour confirmer."),
        ] : [
            ("Autorisez Task Manager", "S’il n’est pas dans la liste, ajoutez-le avec le bouton +."),
            ("Revenez ici", "Cette fenêtre se met à jour toute seule."),
        ]
        for (i, e) in etapes.enumerated() {
            let y = 202 + CGFloat(i) * 48
            addSubview(Numero(i + 1, frame: NSRect(x: 86, y: y, width: 24, height: 24)))
            let t = texte(e.0, taille: 14.5, graisse: .semibold)
            t.frame = NSRect(x: 122, y: y, width: 412, height: 20)
            let s = texte(e.1, taille: 12.5, couleur: Theme.encreDouce)
            s.frame = NSRect(x: 122, y: y + 20, width: 412, height: 17)
            addSubview(t)
            addSubview(s)
        }
        // Repli : l'app reste utile sans cette autorisation.
        let sans = BoutonVerre(frame: NSRect(x: 190, y: 370, width: 240, height: 32), variante: .aucune, titre: "Continuer sans, pour l’instant",
                               couleur: Theme.lien, description: "Continuer sans autorisation") { [weak self] in self?.aller(2) }
        addSubview(sans)
    }

    private func geste() {
        let gauche = Preferences.partagees.cote == .gauche
        let survol = Preferences.partagees.reglette.auSurvol
        addSubview(SchemaGeste(droite: !gauche, frame: NSRect(x: 160, y: 48, width: 300, height: 176)))
        let cote = gauche ? "gauche" : "droit"
        centrer(reussi ? "C’est ça, vous y êtes" : survol ? "Approchez du bord \(cote)" : "Poussez contre le bord \(cote)", 26, .bold, y: 246, largeur: 560, h: 34)
        let touche = ActionClavier.panneau.lisible
        centrer(reussi ? "Survolez une ligne pour voir la fenêtre, cliquez pour y aller."
                    : survol ? "Amenez le pointeur sur le bord de l’écran : le panneau glisse tout entier. Au clavier, utilisez \(touche)."
                    : "Amenez le pointeur sur la réglette, puis continuez jusqu’au bord. Au clavier, utilisez \(touche).",
                15, .regular, y: 290, largeur: 430, h: 50, couleur: Theme.encreDouce)
        addSubview(BoutonVerre(frame: NSRect(x: 190, y: 350, width: 240, height: 32), variante: .aucune,
                               titre: "Utiliser plutôt le bord \(gauche ? "droit" : "gauche")", couleur: Theme.lien, description: "Changer de bord") { [weak self] in
            Preferences.partagees.cote = gauche ? .droite : .gauche
            self?.reussi = false
            self?.dessiner()
        })
    }

    private func navigation(_ suite: String, _ action: @escaping () -> Void) {
        let y = Self.h - 28 - 42
        if etape > 0 {
            addSubview(BoutonVerre(frame: NSRect(x: 56, y: y, width: 96, height: 40), variante: .clair, titre: "Retour", description: "Étape précédente") { [weak self] in
                self.map { $0.aller($0.etape - 1) }
            })
        }
        addSubview(Points(etape, frame: NSRect(x: Self.l / 2 - 35, y: y + 16, width: 70, height: 8)))
        let l: CGFloat = suite == "Ouvrir Réglages" ? 144 : 128
        addSubview(BoutonVerre(frame: NSRect(x: Self.l - 56 - l, y: y, width: l, height: 40), variante: .teinte, titre: suite, couleur: .white,
                               description: suite, action: action))
    }
}

private final class Numero: VueRetournee {
    private let n: Int
    init(_ n: Int, frame: NSRect) { self.n = n; super.init(frame: frame) }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        Theme.accent.setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let t = NSAttributedString(string: String(n), attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.white])
        t.draw(at: NSPoint(x: bounds.midX - t.size().width / 2, y: bounds.midY - t.size().height / 2))
    }
}

private final class Points: VueRetournee {
    private let etape: Int
    init(_ etape: Int, frame: NSRect) {
        self.etape = etape
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("Étape \(etape + 1) sur 4")
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        var x: CGFloat = 0
        for i in 0..<4 {
            let l: CGFloat = i == etape ? 22 : 8
            (i == etape ? Theme.accent : Theme.encreDouce).setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: 0, width: l, height: 8), xRadius: 4, yRadius: 4).fill()
            x += l + 8
        }
    }
}

private final class SchemaGeste: VueRetournee {
    private let droite: Bool
    init(droite: Bool, frame: NSRect) { self.droite = droite; super.init(frame: frame) }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        if droite {
            let t = NSAffineTransform()
            t.translateX(by: bounds.width, yBy: 0)
            t.scaleX(by: -1, yBy: 1)
            t.concat()
        }
        func plaque(_ r: NSRect, _ rayon: CGFloat) {
            let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), xRadius: rayon, yRadius: rayon)
            Theme.puits.setFill(); p.fill()
            Theme.trait.setStroke(); p.lineWidth = 1.5; p.stroke()
        }
        plaque(bounds, 20)
        plaque(NSRect(x: 118, y: 34, width: 146, height: 108), 12)
        Theme.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: 5, y: 38, width: 14, height: 100), xRadius: 7, yRadius: 7).fill()
        Theme.encre.set()
        let f = NSBezierPath()
        f.lineWidth = 2.4
        f.lineCapStyle = .round
        f.lineJoinStyle = .round
        f.move(to: NSPoint(x: 90, y: 88)); f.line(to: NSPoint(x: 32, y: 88))
        f.move(to: NSPoint(x: 42, y: 77)); f.line(to: NSPoint(x: 31, y: 88)); f.line(to: NSPoint(x: 42, y: 99))
        f.stroke()
        let c = NSBezierPath()
        c.move(to: NSPoint(x: 100, y: 76)); c.line(to: NSPoint(x: 104, y: 100)); c.line(to: NSPoint(x: 110, y: 92)); c.line(to: NSPoint(x: 120, y: 91))
        c.close()
        c.fill()
    }
}

private final class CaseApp: VueRetournee {
    private let agir: () -> Void
    init(_ app: NSRunningApplication, autorisee: Bool, frame: NSRect, action agir: @escaping () -> Void) {
        self.agir = agir
        super.init(frame: frame)
        addSubview(Pastille(.puits, rayon: 18, frame: bounds))
        let icone = NSImageView(frame: NSRect(x: 12, y: 12, width: 32, height: 32))
        icone.image = app.icon
        icone.imageScaling = .scaleProportionallyUpOrDown
        let nom = texte(app.localizedName ?? "App", taille: 14.5, graisse: .semibold)
        nom.frame = NSRect(x: 55, y: 10, width: 140, height: 19)
        let etat = texte(autorisee ? "Autorisée" : "À autoriser", taille: 12.5, couleur: autorisee ? Theme.encreDouce : Theme.lien)
        etat.frame = NSRect(x: 55, y: 29, width: 140, height: 16)
        let signe = NSImageView(frame: NSRect(x: bounds.width - 32, y: 19, width: 18, height: 18))
        signe.image = symbole(autorisee ? "checkmark" : "plus", taille: 13, graisse: .semibold)
        signe.contentTintColor = autorisee ? Theme.encre : Theme.lien
        for v in [icone, nom, etat, signe] as [NSView] { addSubview(v) }
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(app.localizedName ?? "App"), \(autorisee ? "autorisée" : "à autoriser")")
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { agir() }
    override func accessibilityPerformPress() -> Bool { agir(); return true }
}
