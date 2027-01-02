import AppKit

extension NSColor {
    convenience init(code: String, opacite: CGFloat = 1) {
        let v = UInt32(code, radix: 16) ?? 0
        self.init(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: opacite)
    }

    static func selonMode(_ clair: NSColor, _ sombre: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? sombre : clair }
    }
}

/// Couleurs du design. Elles suivent le mode clair ou sombre toutes seules.
enum Theme {
    static let encre = NSColor.selonMode(NSColor(code: "15181E"), NSColor(code: "F3F6FA"))
    /// Texte secondaire : plus le verre est clair, plus il se renforce. Lu au moment de dessiner.
    static var encreDouce: NSColor {
        NSColor(name: nil) { apparence in
            let p = Preferences.partagees
            let part = max(0.15, (CGFloat(p.teinteAuto ? 60 : p.force) - 50) / 50)
            let sombre = apparence.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let fort = NSColor(code: sombre ? "EDF2F8" : "181D26"), doux = NSColor(code: sombre ? "C6CFDA" : "3A414C")
            return fort.blended(withFraction: part, of: doux) ?? doux
        }
    }
    static let trait = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.12, blue: 0.22, alpha: 0.14), NSColor(white: 1, alpha: 0.16))
    static let puits = NSColor.selonMode(NSColor(srgbRed: 0.08, green: 0.16, blue: 0.29, alpha: 0.09), NSColor(white: 1, alpha: 0.1))
    static let puce = NSColor.selonMode(NSColor(white: 1, alpha: 0.4), NSColor(white: 1, alpha: 0.14))
    static let danger = NSColor(code: "C4271B")
    /// Carte d'une app, posée sur le verre du panneau : juste de quoi la distinguer, sans cacher le verre.
    /// Sur un fond blanc, un voile blanc ne se verrait pas : la carte y est légèrement grise.
    static var carte: NSColor {
        .selonMode(Preferences.partagees.fondUni ? NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.04) : NSColor(white: 1, alpha: 0.24), NSColor(white: 1, alpha: 0.035))
    }
    /// Contour d'une surface sans verre.
    static let filetUni = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.18), NSColor(white: 1, alpha: 0.18))
    static let bouton = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.1), NSColor(white: 1, alpha: 0.16))

    static let capsule = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.09), NSColor(white: 1, alpha: 0.14))
    static let filetCapsule = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.14), NSColor(white: 1, alpha: 0.2))

    static var accent: NSColor {
        let p = Preferences.partagees
        return NSColor(code: p.teinteAuto || p.couleur.isEmpty ? "1668D9" : p.couleur)
    }

    /// Dessin de la sélection : un contour, dont la lumière peut varier d'un coin à l'autre, et un voile dedans.
    struct Selection {
        let voile, debut, creux, fin, ourlet: NSColor
        /// Épaisseur du contour.
        let trait: CGFloat

        static func unie(_ couleur: NSColor, trait: CGFloat, voile: NSColor = .clear) -> Selection {
            Selection(voile: voile, debut: couleur, creux: couleur, fin: couleur, ourlet: .clear, trait: trait)
        }
    }

    private static var contrasteFort: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }

    /// Un contour délimite-t-il la fenêtre choisie ? Sinon, ce sont les autres qui s'estompent.
    static var selectionEntouree: Bool { Preferences.partagees.styleSelection != .miseAuPoint || contrasteFort }

    static func selection(sombre: Bool) -> Selection {
        func blanc(_ part: CGFloat) -> NSColor { NSColor(srgbRed: 1, green: 1, blue: 1, alpha: part) }
        // « Augmenter le contraste » : un contour plein et épais, quel que soit le style.
        if contrasteFort {
            return .unie(NSColor(code: sombre ? "F3F6FA" : "15181E"), trait: 2, voile: blanc(sombre ? 0.12 : 0.5))
        }
        switch Preferences.partagees.styleSelection {
        case .miseAuPoint: return .unie(.clear, trait: 0)
        case .contour: return .unie(sombre ? blanc(0.46) : NSColor(code: "1668D9"), trait: 1)
        case .reflet:
            return sombre
                ? Selection(voile: blanc(0.06), debut: blanc(0.72), creux: blanc(0.14), fin: blanc(0.55), ourlet: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.4), trait: 1.25)
                : Selection(voile: blanc(0.34), debut: blanc(1), creux: blanc(0.45), fin: blanc(1), ourlet: NSColor(code: "102446", opacite: 0.3), trait: 1.25)
        }
    }

    static var lien: NSColor {
        let a = accent
        return .selonMode(a, a.blended(withFraction: 0.62, of: .white) ?? a)
    }
}

/// Le vrai Liquid Glass de macOS, sous un voile dont l'intensité et la couleur se règlent.
/// La teinte de macOS ne convient pas ici : même très claire, elle colore toute la plaque.
/// Avec `Preferences.fondUni`, la plaque de verre est retirée, et non recouverte : elle ne coûte alors plus rien.
final class Verre: NSView {
    let contenu: NSView
    private let voile = Voile()
    private let loupe: Loupe
    private let plateau: Plateau
    private var plaque: NSGlassEffectView?
    private var uni = false
    private let rayon: CGFloat
    /// Agrandit le contenu, qui garde partout les mesures du design.
    var echelle: CGFloat {
        didSet {
            guard echelle != oldValue else { return }
            cornerRadius = rayon * echelle
            loupe.echelle = echelle
        }
    }
    var cornerRadius: CGFloat = 0 { didSet { if cornerRadius != oldValue { arrondir() } } }
    /// Le verre répond au pointeur.
    var effectIsInteractive = false { didSet { plaque?.effectIsInteractive = effectIsInteractive } }
    var estSansVerre: Bool { plaque == nil }
    private var observateur: NSObjectProtocol?
    private var observateurAcces: NSObjectProtocol?
    /// Sans texte à lire, le verre peut être plus transparent : c'est le cas du bord au repos.
    var discret = false { didSet { if discret != oldValue { teinter() } } }

    init(rayon: CGFloat, contenu: NSView, echelle: CGFloat = 1) {
        self.contenu = contenu
        self.rayon = rayon
        self.echelle = echelle
        let loupe = Loupe(contenu, echelle: echelle)
        self.loupe = loupe
        plateau = Plateau(frame: loupe.frame)
        super.init(frame: .zero)
        cornerRadius = rayon * echelle
        // Le plateau ne redimensionne ses vues que s'il change de taille : un contenu déjà à la bonne taille n'aurait pas de voile.
        voile.frame = plateau.bounds
        plateau.addSubview(voile)
        plateau.addSubview(loupe)
        habiller()
        teinter()
        observateur = NotificationCenter.default.addObserver(forName: Preferences.changement, object: nil, queue: .main) {
            [weak self] n in
            self?.habiller()
            self?.teinter()
            // L'intensité ne change que le voile et le texte secondaire : les images et leurs ombres restent comme elles sont.
            if Preferences.intensiteSeule(n) { self?.contenu.redessinerTextes() } else { self?.contenu.redessiner() }
        }
        observateurAcces = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.teinter() }
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        if let observateur { NotificationCenter.default.removeObserver(observateur) }
        if let observateurAcces { NSWorkspace.shared.notificationCenter.removeObserver(observateurAcces) }
    }

    /// Redonner au verre le style qu'il a déjà peut le faire recalculer.
    private func adopter(_ nouveau: NSGlassEffectView.Style) { if let plaque, plaque.style != nouveau { plaque.style = nouveau } }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        for v in subviews { v.frame = bounds }
    }

    /// Pose le contenu sur une plaque de verre, ou directement sur un fond uni.
    private func habiller() {
        let voulu = Preferences.partagees.fondUni
        guard subviews.isEmpty || voulu != uni else { return }
        uni = voulu
        // Le contenu change de parent : il perdrait le clavier. Un champ de texte le reçoit par son éditeur.
        let actif = window?.firstResponder as? NSView
        let clavier = ((actif as? NSTextView)?.delegate as? NSView) ?? actif
        let aRendre = clavier.flatMap { $0.isDescendant(of: self) ? $0 : nil }
        plaque?.contentView = nil
        plaque?.removeFromSuperview()
        plaque = nil
        plateau.removeFromSuperview()
        if uni {
            plateau.translatesAutoresizingMaskIntoConstraints = true
            plateau.frame = bounds
            addSubview(plateau)
        } else {
            let p = NSGlassEffectView(frame: bounds)
            p.effectIsInteractive = effectIsInteractive
            p.contentView = plateau
            addSubview(p)
            plaque = p
        }
        arrondir()
        if let aRendre { window?.makeFirstResponder(aRendre) }
    }

    private func arrondir() {
        plaque?.cornerRadius = cornerRadius
        if uni { plateau.wantsLayer = true }
        guard let couche = plateau.layer else { return }
        couche.cornerRadius = uni ? cornerRadius : 0
        couche.cornerCurve = .continuous
        couche.masksToBounds = uni
        // Sans ce filet, le fond se perd devant une fenêtre de la même couleur.
        couche.borderWidth = uni ? 1 : 0
        effectiveAppearance.performAsCurrentDrawingAppearance { couche.borderColor = Theme.filetUni.cgColor }
    }

    /// La couleur d'une couche ne suit pas seule le passage de clair à sombre.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        arrondir()
    }

    #if ESSAIS
    /// Clarté du fond affiché, de 0 pour noir à 1 pour blanc.
    var clarte: CGFloat? { voile.layer?.backgroundColor.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }.map { $0.alphaComponent == 1 ? $0.greenComponent : -1 } }
    #endif

    private func teinter() {
        let p = Preferences.partagees
        if uni {
            voile.couleur = .selonMode(NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
            return
        }
        guard !p.teinteAuto, !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
            // Le verre ordinaire de macOS suit le choix Clair ou Teinté de Réglages Système.
            // Avec « Réduire la transparence », c'est aussi le seul qui reste lisible.
            adopter(.regular)
            voile.couleur = .clear
            return
        }
        // Mêmes proportions que le design : 60 est le réglage d'origine, 100 est presque plein.
        let n = CGFloat(p.force) / 100
        func dose(_ bas: CGFloat, _ milieu: CGFloat, _ haut: CGFloat) -> CGFloat {
            n < 0.6 ? bas + (milieu - bas) * n / 0.6 : milieu + (haut - milieu) * (n - 0.6) / 0.4
        }
        var clair = NSColor(code: "F6FAFF"), sombre = NSColor(code: "141B26")
        if !p.couleur.isEmpty {
            clair = clair.blended(withFraction: 0.26, of: NSColor(code: p.couleur)) ?? clair
            sombre = sombre.blended(withFraction: 0.32, of: NSColor(code: p.couleur)) ?? sombre
        }
        adopter(.clear)
        voile.couleur = discret
            ? .selonMode(clair.withAlphaComponent(dose(0.06, 0.32, 0.66)), sombre.withAlphaComponent(dose(0.1, 0.36, 0.66)))
            : .selonMode(clair.withAlphaComponent(dose(0.46, 0.66, 0.94)), sombre.withAlphaComponent(dose(0.56, 0.76, 0.95)))
    }
}

extension NSAppearance {
    var estSombre: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

/// Une ombre, décrite comme dans le design : décalage vers le bas, flou, et retrait de la forme qui la porte.
struct Ombre {
    var bas: CGFloat
    var flou: CGFloat
    var retrait: CGFloat = 0
    var couleur: NSColor

    /// Dessine autour de `cadre`, jamais dessous : la surface peut être translucide.
    static func dessiner(_ ombres: [Ombre], autour cadre: NSRect, rayon: CGFloat, dans vue: NSView) {
        // Le flou ne suit pas l'agrandissement du contenu : il faut l'appliquer ici.
        let k = abs(vue.convert(NSSize(width: 100, height: 100), to: nil).width) / 100
        NSGraphicsContext.saveGraphicsState()
        let dehors = NSBezierPath(rect: vue.bounds)
        dehors.appendRoundedRect(cadre, xRadius: rayon, yRadius: rayon)
        dehors.windingRule = .evenOdd
        dehors.addClip()
        for o in ombres {
            NSGraphicsContext.saveGraphicsState()
            let s = NSShadow()
            s.shadowOffset = NSSize(width: 0, height: -o.bas * k)
            s.shadowBlurRadius = o.flou * k
            s.shadowColor = o.couleur
            s.set()
            NSColor.black.setFill()
            let r = max(rayon - o.retrait, 1)
            NSBezierPath(roundedRect: cadre.insetBy(dx: o.retrait, dy: o.retrait), xRadius: r, yRadius: r).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Teintée du bleu du fond en mode clair, noire en mode sombre.
    static func teinte(_ sombre: Bool, _ clair: CGFloat, _ fonce: CGFloat) -> NSColor {
        sombre ? NSColor(white: 0, alpha: fonce) : NSColor(srgbRed: 0.03, green: 0.13, blue: 0.3, alpha: clair)
    }
}

/// Étend le voile et le contenu à toute la plaque, même quand elle part d'une taille nulle.
private final class Plateau: NSView {
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        for v in subviews { v.frame = bounds }
    }
}

/// Montre son contenu agrandi. Texte et dessins sont tracés à leur taille finale, donc ils restent nets.
private final class Loupe: NSView {
    private let contenu: NSView
    var echelle: CGFloat {
        didSet {
            ajuster()
            contenu.redessiner()
        }
    }

    init(_ contenu: NSView, echelle: CGFloat) {
        self.contenu = contenu
        self.echelle = echelle
        super.init(frame: NSRect(origin: .zero, size: contenu.frame.size * echelle))
        autoresizesSubviews = false
        addSubview(contenu)
        ajuster()
    }

    required init?(coder: NSCoder) { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        ajuster()
    }

    private func ajuster() {
        guard frame.width > 0, frame.height > 0 else { return }
        setBoundsSize(frame.size * (1 / echelle))
        contenu.frame = bounds
    }
}

extension NSSize {
    static func * (taille: NSSize, k: CGFloat) -> NSSize { NSSize(width: taille.width * k, height: taille.height * k) }
}

private final class Voile: NSView {
    var couleur = NSColor.clear { didSet { needsDisplay = true } }
    override var wantsUpdateLayer: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func updateLayer() { layer?.backgroundColor = couleur.cgColor }
}

/// Surface posée sur le verre : carte, sélection, bouton. Une matière simple, car du verre
/// sur du verre se lit mal et coûte plus cher à dessiner.
final class Pastille: NSView {
    enum Variante { case teinte, blanche, puits, danger, carte, bouton, aucune }

    var variante: Variante { didSet { if variante != oldValue { needsDisplay = true } } }
    var rayon: CGFloat { didSet { needsDisplay = true } }

    init(_ variante: Variante, rayon: CGFloat, frame: NSRect = .zero) {
        self.variante = variante
        self.rayon = rayon
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        Self.dessiner(variante, dans: bounds, rayon: rayon, apparence: effectiveAppearance)
    }

    static func dessiner(_ variante: Variante, dans cadre: NSRect, rayon: CGFloat, apparence: NSAppearance) {
        guard variante != .aucune else { return }
        let sombre = apparence.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let plein = variante == .teinte || variante == .danger
        let forme = NSBezierPath(roundedRect: cadre, xRadius: rayon, yRadius: rayon)
        switch variante {
        case .teinte: Theme.accent.withAlphaComponent(0.96).setFill()
        case .danger: Theme.danger.setFill()
        case .blanche: NSColor(white: 1, alpha: sombre ? 0.18 : 0.72).setFill()
        case .carte: Theme.carte.setFill()
        case .bouton: Theme.bouton.setFill()
        case .puits, .aucune: Theme.puits.setFill()
        }
        forme.fill()
        if variante == .bouton { return }
        if variante == .carte {
            // Un seul filet, sans reflet : les cartes restent calmes. Le gris garde leur contour devant une fenêtre blanche.
            let filet = NSBezierPath(roundedRect: cadre.insetBy(dx: 0.5, dy: 0.5), xRadius: rayon - 0.5, yRadius: rayon - 0.5)
            (sombre ? NSColor(white: 1, alpha: 0.12) : NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: Preferences.partagees.fondUni ? 0.12 : 0.07)).setStroke()
            return filet.stroke()
        }
        guard variante != .puits else { return }
        // Un filet clair sur le contour, sans imiter les reflets du verre.
        NSColor(white: 1, alpha: sombre && !plein ? 0.22 : 0.5).setStroke()
        NSBezierPath(roundedRect: cadre.insetBy(dx: 0.5, dy: 0.5), xRadius: rayon - 0.5, yRadius: rayon - 0.5).stroke()
    }
}

extension NSView {
    /// Redessine la vue et tout ce qu'elle contient, quand une couleur a changé.
    func redessiner() {
        needsDisplay = true
        subviews.forEach { $0.redessiner() }
    }

    /// Redessine seulement les textes, dont la couleur suit l'intensité du verre.
    func redessinerTextes() {
        if self is NSTextField { needsDisplay = true }
        subviews.forEach { $0.redessinerTextes() }
    }
}

class VueRetournee: NSView {
    override var isFlipped: Bool { true }

    /// Vrai quand le contenu est estompé. L'opacité lue pendant un fondu ne dit pas où il va.
    private var attenuee = false

    /// Estompe ce que contient la vue, et non la vue elle-même : l'entrée des cartes anime déjà son opacité.
    /// À appeler dans un groupe d'animation, qui donne la durée.
    func attenuer(_ oui: Bool, anime: Bool) {
        guard oui != attenuee else { return }
        attenuee = oui
        for vue in subviews {
            if anime { vue.animator().alphaValue = oui ? 0.5 : 1 } else { vue.alphaValue = oui ? 0.5 : 1 }
        }
    }
}

func texte(_ valeur: String, taille: CGFloat = 13, graisse: NSFont.Weight = .regular, couleur: NSColor = Theme.encre) -> NSTextField {
    let champ = NSTextField(labelWithString: valeur)
    champ.font = .systemFont(ofSize: taille, weight: graisse)
    champ.textColor = couleur
    champ.lineBreakMode = .byTruncatingTail
    champ.cell?.truncatesLastVisibleLine = true
    return champ
}

extension NSTextField {
    /// Largeur qui montre tout le texte. `intrinsicContentSize` oublie les marges de la cellule, et le champ coupe la fin.
    var largeurEntiere: CGFloat { ceil(attributedStringValue.size().width) + 6 }
}

func symbole(_ nom: String, taille: CGFloat, graisse: NSFont.Weight = .medium) -> NSImage? {
    NSImage(systemSymbolName: nom, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: taille, weight: graisse))
}

/// Bouton dessiné, là où celui de macOS ne convient pas : lien, ou couleur à garder quand l'app n'est pas active.
final class BoutonVerre: NSButton {
    private let variante: Pastille.Variante
    private let rayon: CGFloat?
    private let agir: () -> Void

    /// Sans `rayon`, les côtés sont arrondis en demi-cercle.
    init(frame: NSRect, variante: Pastille.Variante, titre: String, couleur: NSColor = Theme.encre,
         rayon: CGFloat? = nil, description: String, action agir: @escaping () -> Void) {
        self.variante = variante
        self.rayon = rayon
        self.agir = agir
        super.init(frame: frame)
        isBordered = false
        imagePosition = .noImage
        attributedTitle = NSAttributedString(string: titre, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: couleur,
        ])
        target = self
        self.action = #selector(presser)
        setAccessibilityLabel(description)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        Pastille.dessiner(variante, dans: bounds, rayon: rayon ?? bounds.height / 2, apparence: effectiveAppearance)
        super.draw(dirtyRect)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc private func presser() { agir() }
}

/// Choix du panneau, dessiné par l'app : celui de macOS se grise dès que l'app n'est pas active, ce qui est toujours le cas du panneau.
final class SegmentsVerre: VueRetournee {
    private let titres: [String]
    private let agir: (Int) -> Void
    private var choisi: Int
    private var bornes: [CGFloat] = [0]

    init(_ titres: [String], choisi: Int, largeur: CGFloat, description: String, action agir: @escaping (Int) -> Void) {
        self.titres = titres
        self.choisi = choisi
        self.agir = agir
        super.init(frame: .zero)
        for i in titres.indices { bornes.append((largeur - 6) / CGFloat(titres.count) * CGFloat(i + 1)) }
        setFrameSize(NSSize(width: largeur, height: 34))
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel(description)
    }

    required init?(coder: NSCoder) { nil }

    private static let police = NSFont.systemFont(ofSize: 13, weight: .semibold)

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityValue() -> Any? { titres.indices.contains(choisi) ? titres[choisi] : nil }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 17, yRadius: 17).fill() }

    override func draw(_ dirtyRect: NSRect) {
        Pastille.dessiner(.puits, dans: bounds, rayon: 17, apparence: effectiveAppearance)
        for (i, titre) in titres.enumerated() {
            let r = NSRect(x: 3 + bornes[i], y: 3, width: bornes[i + 1] - bornes[i], height: 28)
            if i == choisi { Pastille.dessiner(.blanche, dans: r, rayon: 14, apparence: effectiveAppearance) }
            let t = NSAttributedString(string: titre, attributes: [.font: Self.police, .foregroundColor: Theme.encre])
            let taille = t.size()
            t.draw(at: NSPoint(x: r.midX - taille.width / 2, y: r.midY - taille.height / 2))
        }
    }

    private func choisir(_ i: Int) {
        guard titres.indices.contains(i), i != choisi else { return }
        choisi = i
        needsDisplay = true
        agir(i)
    }

    override func mouseDown(with event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x - 3
        if let i = titres.indices.first(where: { x < bornes[$0 + 1] }) { choisir(i) }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: choisir(choisi - 1)
        case 124: choisir(choisi + 1)
        default: super.keyDown(with: event)
        }
    }
}
