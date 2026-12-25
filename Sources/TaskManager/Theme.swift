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
    /// Carte d'une app, posée sur le verre du panneau.
    static let carte = NSColor.selonMode(NSColor(white: 1, alpha: 0.44), NSColor(white: 1, alpha: 0.07))
    static let champ = NSColor.selonMode(NSColor(white: 1, alpha: 0.5), NSColor(white: 1, alpha: 0.11))
    static let bouton = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.1), NSColor(white: 1, alpha: 0.16))

    static let capsule = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.09), NSColor(white: 1, alpha: 0.14))
    static let filetCapsule = NSColor.selonMode(NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.14), NSColor(white: 1, alpha: 0.2))

    static var accent: NSColor {
        let p = Preferences.partagees
        return NSColor(code: p.teinteAuto || p.couleur.isEmpty ? "1668D9" : p.couleur)
    }

    /// Haut et bas de la sélection : un bleu pâle, ou la couleur choisie pour le verre.
    static func selection(sombre: Bool) -> (haut: NSColor, bas: NSColor) {
        let p = Preferences.partagees
        guard !p.teinteAuto, !p.couleur.isEmpty else {
            return sombre ? (NSColor(code: "34547F"), NSColor(code: "28446C")) : (NSColor(code: "EAF3FF"), NSColor(code: "D3E5FD"))
        }
        let a = accent
        func melange(_ base: String, _ part: CGFloat) -> NSColor { NSColor(code: base).blended(withFraction: part, of: a) ?? a }
        return sombre ? (melange("333B48", 0.4), melange("262D38", 0.4)) : (melange("FFFFFF", 0.08), melange("FFFFFF", 0.19))
    }

    static var lien: NSColor {
        let a = accent
        return .selonMode(a, a.blended(withFraction: 0.62, of: .white) ?? a)
    }
}

/// Le vrai Liquid Glass de macOS, sous un voile dont l'intensité et la couleur se règlent.
/// La teinte de macOS ne convient pas ici : même très claire, elle colore toute la plaque.
final class Verre: NSGlassEffectView {
    let contenu: NSView
    private let voile = Voile()
    private let loupe: Loupe
    private let rayon: CGFloat
    /// Agrandit le contenu, qui garde partout les mesures du design.
    var echelle: CGFloat {
        didSet {
            guard echelle != oldValue else { return }
            cornerRadius = rayon * echelle
            loupe.echelle = echelle
        }
    }
    private var observateur: NSObjectProtocol?
    private var observateurAcces: NSObjectProtocol?
    /// Sans texte à lire, le verre peut être plus transparent : c'est le cas du bord au repos.
    var discret = false { didSet { if discret != oldValue { teinter() } } }

    init(rayon: CGFloat, contenu: NSView, echelle: CGFloat = 1) {
        self.contenu = contenu
        self.rayon = rayon
        self.echelle = echelle
        loupe = Loupe(contenu, echelle: echelle)
        super.init(frame: .zero)
        cornerRadius = rayon * echelle
        let plateau = Plateau(frame: loupe.frame)
        // Le plateau ne redimensionne ses vues que s'il change de taille : un contenu déjà à la bonne taille n'aurait pas de voile.
        voile.frame = plateau.bounds
        plateau.addSubview(voile)
        plateau.addSubview(loupe)
        contentView = plateau
        teinter()
        observateur = NotificationCenter.default.addObserver(forName: Preferences.changement, object: nil, queue: .main) {
            [weak self] _ in
            self?.teinter()
            self?.contenu.redessiner()
        }
        observateurAcces = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.teinter() }
    }

    required init?(coder: NSCoder) { nil }

    deinit {
        if let observateur { NotificationCenter.default.removeObserver(observateur) }
        if let observateurAcces { NSWorkspace.shared.notificationCenter.removeObserver(observateurAcces) }
    }

    private func teinter() {
        let p = Preferences.partagees
        guard !p.teinteAuto, !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else {
            // Le verre ordinaire de macOS suit le choix Clair ou Teinté de Réglages Système.
            // Avec « Réduire la transparence », c'est aussi le seul qui reste lisible.
            style = .regular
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
        style = .clear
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

/// Surface posée sur le verre : sélection, bouton, champ. Une matière simple, car du verre
/// sur du verre se lit mal et coûte plus cher à dessiner.
final class Pastille: NSView {
    enum Variante { case teinte, clair, blanche, puits, danger, carte, champ, bouton, aucune }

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
        Self.dessiner(variante, dans: bounds, rayon: rayon, retourne: isFlipped, apparence: effectiveAppearance)
    }

    static func dessiner(_ variante: Variante, dans cadre: NSRect, rayon: CGFloat, retourne: Bool, apparence: NSAppearance) {
        guard variante != .aucune else { return }
        let sombre = apparence.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let plein = variante == .teinte || variante == .danger
        let forme = NSBezierPath(roundedRect: cadre, xRadius: rayon, yRadius: rayon)
        switch variante {
        case .teinte: Theme.accent.withAlphaComponent(0.96).setFill()
        case .danger: Theme.danger.setFill()
        case .clair: NSColor(white: 1, alpha: sombre ? 0.12 : 0.28).setFill()
        case .blanche: NSColor(white: 1, alpha: sombre ? 0.18 : 0.72).setFill()
        case .carte: Theme.carte.setFill()
        case .champ: Theme.champ.setFill()
        case .bouton: Theme.bouton.setFill()
        case .puits, .aucune: Theme.puits.setFill()
        }
        forme.fill()
        if variante == .bouton { return }
        if variante == .carte || variante == .champ {
            // Un seul filet, sans reflet : les cartes restent calmes. Le gris garde leur contour devant une fenêtre blanche.
            let filet = NSBezierPath(roundedRect: cadre.insetBy(dx: 0.5, dy: 0.5), xRadius: rayon - 0.5, yRadius: rayon - 0.5)
            (sombre ? NSColor(white: 1, alpha: 0.12) : NSColor(srgbRed: 0.06, green: 0.14, blue: 0.27, alpha: 0.07)).setStroke()
            return filet.stroke()
        }
        guard variante != .puits else { return }
        NSGraphicsContext.saveGraphicsState()
        forme.addClip()
        // Reflet en haut, puis un filet clair sur le contour.
        let demi = cadre.height * 0.55
        let haut = NSRect(x: cadre.minX, y: retourne ? cadre.minY : cadre.maxY - demi, width: cadre.width, height: demi)
        NSGradient(starting: NSColor(white: 1, alpha: sombre || plein ? 0.13 : 0.3), ending: NSColor(white: 1, alpha: 0))?
            .draw(in: haut, angle: retourne ? 90 : -90)
        NSColor(white: 1, alpha: sombre && !plein ? 0.22 : 0.5).setStroke()
        NSBezierPath(roundedRect: cadre.insetBy(dx: 0.5, dy: 0.5), xRadius: rayon - 0.5, yRadius: rayon - 0.5).stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
}

extension NSView {
    /// Redessine la vue et tout ce qu'elle contient, quand une couleur a changé.
    func redessiner() {
        needsDisplay = true
        subviews.forEach { $0.redessiner() }
    }
}

class VueRetournee: NSView {
    override var isFlipped: Bool { true }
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

/// Bouton sur pastille, avec icône ou texte.
final class BoutonVerre: NSButton {
    private let variante: Pastille.Variante
    private let rayon: CGFloat?
    private let agir: () -> Void

    /// Sans `rayon`, les côtés sont arrondis en demi-cercle.
    init(frame: NSRect, variante: Pastille.Variante, titre: String = "", icone: String? = nil, couleur: NSColor = Theme.encre,
         rayon: CGFloat? = nil, description: String, action agir: @escaping () -> Void) {
        self.variante = variante
        self.rayon = rayon
        self.agir = agir
        super.init(frame: frame)
        isBordered = false
        imagePosition = icone == nil ? .noImage : .imageOnly
        image = icone.flatMap { symbole($0, taille: 12, graisse: .semibold) }.map(Self.entourer)
        contentTintColor = couleur
        attributedTitle = NSAttributedString(string: titre, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: couleur,
        ])
        target = self
        self.action = #selector(presser)
        setAccessibilityLabel(description)
        toolTip = icone == nil ? nil : description
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        Pastille.dessiner(variante, dans: bounds, rayon: rayon ?? bounds.height / 2, retourne: isFlipped, apparence: effectiveAppearance)
        super.draw(dirtyRect)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc private func presser() { agir() }

    /// Le bouton arrondit la place de son image : sans marge, un affichage agrandi en couperait le bord.
    private static func entourer(_ icone: NSImage) -> NSImage {
        let m: CGFloat = 2
        let image = NSImage(size: NSSize(width: icone.size.width + 2 * m, height: icone.size.height + 2 * m), flipped: false) {
            icone.draw(in: $0.insetBy(dx: m, dy: m))
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// Choix entre quelques réponses, sur une piste arrondie.
final class SegmentsVerre: VueRetournee {
    private let titres: [String]
    private let agir: (Int) -> Void
    private var choisi: Int
    private var bornes: [CGFloat] = [0]

    /// Sans `largeur`, chaque réponse prend la place de son texte.
    init(_ titres: [String], choisi: Int, largeur: CGFloat? = nil, description: String, action agir: @escaping (Int) -> Void) {
        self.titres = titres
        self.choisi = choisi
        self.agir = agir
        super.init(frame: .zero)
        for titre in titres {
            let l = largeur.map { ($0 - 6) / CGFloat(titres.count) } ?? ceil((titre as NSString).size(withAttributes: [.font: Self.police]).width) + 26
            bornes.append((bornes.last ?? 0) + l)
        }
        setFrameSize(NSSize(width: (bornes.last ?? 0) + 6, height: 34))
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
        Pastille.dessiner(.puits, dans: bounds, rayon: 17, retourne: true, apparence: effectiveAppearance)
        for (i, titre) in titres.enumerated() {
            let r = NSRect(x: 3 + bornes[i], y: 3, width: bornes[i + 1] - bornes[i], height: 28)
            if i == choisi { Pastille.dessiner(.blanche, dans: r, rayon: 14, retourne: true, apparence: effectiveAppearance) }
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
