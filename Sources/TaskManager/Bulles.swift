import AppKit
import Noyau

/// Choix de la place d'une fenêtre, à côté du panneau.
final class BulleRangement: VueRetournee {
    static let largeur: CGFloat = 340
    let hauteur: CGFloat

    /// `suites` : lignes de texte sous les quatre places.
    init(titre: String, survol: @escaping (Rangement?) -> Void, choix: @escaping (Rangement) -> Void, suites: [(String, () -> Void)]) {
        // Les tuiles finissent à 122, chaque ligne de texte en ajoute 42.
        hauteur = 122 + CGFloat(suites.count) * 42 + CGFloat(Coins.margeBulle)
        super.init(frame: NSRect(x: 0, y: 0, width: Self.largeur, height: hauteur))
        let champ = texte("Ranger « \(titre) »", taille: 15, graisse: .semibold)
        champ.frame = NSRect(x: 18, y: 16, width: Self.largeur - 36, height: 20)
        addSubview(champ)
        for (i, place) in Rangement.allCases.enumerated() {
            addSubview(TuilePlace(place, frame: NSRect(x: 18 + CGFloat(i) * 78, y: 48, width: 70, height: 74), survol: survol, choix: choix))
        }
        for (i, suite) in suites.enumerated() {
            let b = BoutonVerre(frame: NSRect(x: 18, y: 128 + CGFloat(i) * 42, width: Self.largeur - 36, height: 36), variante: .aucune,
                                titre: suite.0, couleur: Theme.lien, description: suite.0, action: suite.1)
            b.alignment = .left
            b.lineBreakMode = .byTruncatingTail
            addSubview(b)
        }
    }

    required init?(coder: NSCoder) { nil }
}

private final class TuilePlace: VueRetournee {
    private let place: Rangement
    private let survol: (Rangement?) -> Void
    private let choix: (Rangement) -> Void
    private let image = NSImageView(frame: NSRect(x: 8, y: 6, width: 54, height: 38))
    private var chaude = false {
        didSet {
            image.contentTintColor = chaude ? .white : Theme.encre
            needsDisplay = true
        }
    }

    /// Les symboles que macOS utilise dans ses propres menus de rangement.
    private static func icone(_ place: Rangement) -> String {
        switch place {
        case .gauche: "rectangle.lefthalf.inset.filled"
        case .droite: "rectangle.righthalf.inset.filled"
        case .remplir: "rectangle.inset.filled"
        case .centrer: "rectangle.center.inset.filled"
        }
    }

    init(_ place: Rangement, frame: NSRect, survol: @escaping (Rangement?) -> Void, choix: @escaping (Rangement) -> Void) {
        self.place = place
        self.survol = survol
        self.choix = choix
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(place.nom)
        image.image = symbole(Self.icone(place), taille: 30, graisse: .regular)
        image.contentTintColor = Theme.encre
        addSubview(image)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        if chaude { Pastille.dessiner(.teinte, dans: bounds, rayon: CGFloat(Coins.tuile), apparence: effectiveAppearance) }
        let couleur = chaude ? NSColor.white : Theme.encre
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        NSAttributedString(string: place.nom, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: couleur, .paragraphStyle: style,
        ]).draw(in: NSRect(x: 0, y: 48, width: bounds.width, height: 16))
    }

    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseEntered(with event: NSEvent) { chaude = true; survol(place) }
    override func mouseExited(with event: NSEvent) { chaude = false; survol(nil) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { choix(place) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { choix(place); return true }
}

/// Réglage de la teinte. Sert dans le panneau et dans les réglages.
final class ControleTeinte: VueRetournee {
    private let montrer: (Int) -> Void
    private var pastilles: [PastilleCouleur] = []
    private var observateur: NSObjectProtocol?

    private static var force: Int { Preferences.partagees.teinteAuto ? 60 : Preferences.partagees.force }

    /// `largeur` : place disponible. `panneau` : le curseur garde sa couleur quand l'app n'est pas active.
    init(largeur: CGFloat, panneau: Bool = false) {
        let cadre = NSRect(x: 0, y: 0, width: largeur, height: 32), description = "Intensité de la teinte"
        let regler: (Int) -> Void = { valeur in
            let p = Preferences.partagees
            if p.teinteAuto { p.teinteAuto = false }
            p.force = valeur
        }
        let curseur: NSView
        if panneau {
            let c = CurseurPanneau(frame: cadre, valeur: Self.force, description: description, action: regler)
            montrer = { [weak c] in c?.montrer($0) }
            curseur = c
        } else {
            let c = CurseurMac(frame: cadre, valeur: Self.force, description: description, action: regler)
            montrer = { [weak c] in c?.montrer($0) }
            curseur = c
        }
        super.init(frame: NSRect(x: 0, y: 0, width: largeur, height: 102))
        addSubview(curseur)
        let clair = texte("Clair", taille: 12, couleur: Theme.encreDouce)
        clair.frame = NSRect(x: 0, y: 34, width: 100, height: 16)
        let teinte = texte("Teinté", taille: 12, couleur: Theme.encreDouce)
        teinte.alignment = .right
        teinte.frame = NSRect(x: largeur - 100, y: 34, width: 100, height: 16)
        addSubview(clair)
        addSubview(teinte)
        let couleurs = Preferences.teintes
        let ecart = (min(largeur, 320) - 36) / CGFloat(couleurs.count - 1)
        for (i, c) in couleurs.enumerated() {
            let p = PastilleCouleur(code: c.code, nom: c.nom, frame: NSRect(x: CGFloat(i) * ecart - 5, y: 61, width: 46, height: 46))
            pastilles.append(p)
            addSubview(p)
        }
        observateur = NotificationCenter.default.addObserver(forName: Preferences.changement, object: nil, queue: .main) { [weak self] _ in
            self?.montrer(Self.force)
            self?.pastilles.forEach { $0.needsDisplay = true }
            self?.estomper()
        }
        estomper()
    }

    /// Sur un fond noir, la teinte n'a pas d'effet : le réglage s'estompe et ne répond plus.
    private func estomper() { alphaValue = Preferences.partagees.fondNoir ? 0.35 : 1 }
    override func hitTest(_ point: NSPoint) -> NSView? { Preferences.partagees.fondNoir ? nil : super.hitTest(point) }

    required init?(coder: NSCoder) { nil }
    deinit { if let observateur { NotificationCenter.default.removeObserver(observateur) } }
}

/// Curseur du panneau, dessiné par l'app à l'image de celui de macOS, qui se grise dès que l'app n'est pas active.
final class CurseurPanneau: VueRetournee {
    private static let largeurBouton: CGFloat = 24
    private let agir: (Int) -> Void
    private var valeur: Int

    init(frame: NSRect, valeur: Int, description: String, action agir: @escaping (Int) -> Void) {
        self.valeur = valeur
        self.agir = agir
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel(description)
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bouton, xRadius: 9, yRadius: 9).fill() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityValue() -> Any? { valeur }

    func montrer(_ nouvelle: Int) {
        guard nouvelle != valeur else { return }
        valeur = nouvelle
        needsDisplay = true
    }

    private var bouton: NSRect {
        NSRect(x: (bounds.width - Self.largeurBouton) * CGFloat(valeur) / 100, y: 7, width: Self.largeurBouton, height: 18)
    }

    override func draw(_ dirtyRect: NSRect) {
        let piste = NSRect(x: 0, y: 13, width: bounds.width, height: 6)
        Theme.puits.setFill()
        NSBezierPath(roundedRect: piste, xRadius: 3, yRadius: 3).fill()
        Theme.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 13, width: bouton.midX, height: 6), xRadius: 3, yRadius: 3).fill()
        NSGraphicsContext.saveGraphicsState()
        let ombre = NSShadow()
        ombre.shadowColor = NSColor(white: 0, alpha: 0.3)
        ombre.shadowBlurRadius = 3
        ombre.shadowOffset = NSSize(width: 0, height: -1)
        ombre.set()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: bouton, xRadius: 9, yRadius: 9).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func regler(_ nouvelle: Int) {
        montrer(min(max(nouvelle, 0), 100))
        agir(valeur)
    }

    private func suivre(_ event: NSEvent) {
        let l = Self.largeurBouton, x = convert(event.locationInWindow, from: nil).x
        regler(Int(((x - l / 2) / (bounds.width - l) * 100).rounded()))
    }

    override func mouseDown(with event: NSEvent) { suivre(event) }
    override func mouseDragged(with event: NSEvent) { suivre(event) }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 125: regler(valeur - 5)
        case 124, 126: regler(valeur + 5)
        default: super.keyDown(with: event)
        }
    }

    override func accessibilityPerformIncrement() -> Bool { regler(valeur + 5); return true }
    override func accessibilityPerformDecrement() -> Bool { regler(valeur - 5); return true }
}

private final class PastilleCouleur: VueRetournee {
    private let code: String

    init(code: String, nom: String, frame: NSRect) {
        self.code = code
        super.init(frame: frame)
        toolTip = nom
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(nom)
    }

    required init?(coder: NSCoder) { nil }

    private var choisie: Bool {
        let p = Preferences.partagees
        return (p.teinteAuto ? "" : p.couleur) == code
    }

    override func accessibilityValue() -> Any? { choisie }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let rond = bounds.insetBy(dx: 5, dy: 5)
        if choisie {
            let anneau = NSBezierPath(ovalIn: rond.insetBy(dx: -3.25, dy: -3.25))
            anneau.lineWidth = 2.5
            Theme.accent.setStroke()
            anneau.stroke()
        }
        let forme = NSBezierPath(ovalIn: rond)
        (code.isEmpty ? NSColor(white: 1, alpha: 0.72) : NSColor(code: code)).setFill()
        forme.fill()
        NSGraphicsContext.saveGraphicsState()
        forme.addClip()
        NSGradient(starting: NSColor(white: 1, alpha: 0.35), ending: NSColor(white: 1, alpha: 0))?
            .draw(in: NSRect(x: rond.minX, y: rond.minY, width: rond.width, height: rond.height * 0.6), angle: 90)
        NSGraphicsContext.restoreGraphicsState()
        Theme.trait.setStroke()
        NSBezierPath(ovalIn: rond.insetBy(dx: 0.5, dy: 0.5)).stroke()
    }

    override func mouseDown(with event: NSEvent) { choisir() }
    override func accessibilityPerformPress() -> Bool { choisir(); return true }

    private func choisir() {
        let p = Preferences.partagees
        if p.teinteAuto { p.teinteAuto = false }
        p.couleur = code
    }
}

/// Interrupteur du panneau, dessiné par l'app : celui de macOS perd sa couleur dès que l'app n'est pas active, ce qui est toujours le cas du panneau.
final class Interrupteur: NSControl {
    private let agir: (Bool) -> Void
    var state: NSControl.StateValue { didSet { if state != oldValue { needsDisplay = true } } }

    init(_ allume: Bool, description: String, action agir: @escaping (Bool) -> Void) {
        self.agir = agir
        state = allume ? .on : .off
        super.init(frame: NSRect(x: 0, y: 0, width: 46, height: 26))
        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
        setAccessibilityLabel(description)
        focusRingType = .exterior
    }

    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize { NSSize(width: 46, height: 26) }
    override var acceptsFirstResponder: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: CGFloat(Coins.interrupteur), yRadius: CGFloat(Coins.interrupteur)).fill() }

    override func draw(_ dirtyRect: NSRect) {
        (state == .on ? Theme.accent : Theme.puits).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: CGFloat(Coins.interrupteur), yRadius: CGFloat(Coins.interrupteur)).fill()
        NSGraphicsContext.saveGraphicsState()
        let ombre = NSShadow()
        ombre.shadowColor = NSColor(white: 0, alpha: 0.3)
        ombre.shadowBlurRadius = 2
        ombre.shadowOffset = NSSize(width: 0, height: -1)
        ombre.set()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(x: state == .on ? 19 : 3, y: 3, width: 24, height: 20), xRadius: 10, yRadius: 10).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { changer() }
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 { changer() } else { super.keyDown(with: event) }
    }
    override func accessibilityValue() -> Any? { state == .on }
    override func accessibilityPerformPress() -> Bool { changer(); return true }

    private func changer() {
        state = state == .on ? .off : .on
        agir(state == .on)
    }
}

/// Teinte du verre, ouverte depuis la goutte du panneau.
final class BulleVerre: VueRetournee {
    /// Le dernier interrupteur finit à 251 : la marge du bas est celle des côtés.
    static let taille = NSSize(width: 316, height: 251 + CGFloat(Coins.margeBulle))

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.taille))
        let titre = texte("Teinte du verre", taille: 15, graisse: .semibold)
        titre.frame = NSRect(x: 18, y: 18, width: 250, height: 20)
        addSubview(titre)
        let controle = ControleTeinte(largeur: 280, panneau: true)
        controle.setFrameOrigin(NSPoint(x: 18, y: 50))
        addSubview(controle)
        let suivre = texte("Suivre le réglage de macOS")
        suivre.frame = NSRect(x: 18, y: 190, width: 200, height: 17)
        addSubview(suivre)
        let inter = Interrupteur(Preferences.partagees.teinteAuto, description: "Suivre le réglage de macOS") {
            Preferences.partagees.teinteAuto = $0
        }
        inter.setFrameOrigin(NSPoint(x: Self.taille.width - 18 - inter.frame.width, y: 198 - inter.frame.height / 2))
        addSubview(inter)
        let fond = texte("Fond noir, sans verre")
        fond.frame = NSRect(x: 18, y: 230, width: 200, height: 17)
        addSubview(fond)
        let noir = Interrupteur(Preferences.partagees.fondNoir, description: "Fond noir, sans verre") { Preferences.partagees.fondNoir = $0 }
        noir.setFrameOrigin(NSPoint(x: Self.taille.width - 18 - noir.frame.width, y: 238 - noir.frame.height / 2))
        addSubview(noir)
        observateur = NotificationCenter.default.addObserver(forName: Preferences.changement, object: nil, queue: .main) { [weak inter, weak noir] _ in
            inter?.state = Preferences.partagees.teinteAuto ? .on : .off
            noir?.state = Preferences.partagees.fondNoir ? .on : .off
        }
    }

    private var observateur: NSObjectProtocol?
    required init?(coder: NSCoder) { nil }
    deinit { if let observateur { NotificationCenter.default.removeObserver(observateur) } }
}
