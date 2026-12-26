import AppKit

// Les contrôles de macOS, avec leur verre et leurs animations. L'app n'en dessine ni la forme ni les couleurs :
// ils suivent ainsi les réglages de contraste et de transparence, et les prochaines versions du système.

/// Bouton de macOS, rond pour une icône et en capsule pour un texte.
final class BoutonMac: NSButton {
    private let agir: () -> Void
    private let discret: Bool
    private var zoneSurvol: NSTrackingArea?

    /// `principal` : le bouton conseillé, dans la couleur de l'app. `discret` : une simple icône, dont le rond n'apparaît que sous le pointeur.
    init(frame: NSRect, titre: String = "", icone: String? = nil, principal: Bool = false, destructif: Bool = false, discret: Bool = false,
         description: String, action agir: @escaping () -> Void) {
        self.agir = agir
        self.discret = discret
        super.init(frame: frame)
        title = titre
        font = .systemFont(ofSize: 13, weight: .semibold)
        image = icone.flatMap { symbole($0, taille: 12, graisse: .semibold) }
        imagePosition = icone == nil ? .noImage : .imageOnly
        // Ce style prend la hauteur demandée, les autres ont la leur.
        bezelStyle = .flexiblePush
        borderShape = icone == nil ? .capsule : .circle
        if principal {
            bezelColor = Theme.accent
            tintProminence = .primary
        }
        if destructif {
            // Comme dans les alertes de macOS : texte rouge sur fond rouge pâle.
            hasDestructiveAction = true
            bezelColor = .systemRed
            tintProminence = .secondary
        }
        target = self
        action = #selector(presser)
        setAccessibilityLabel(description)
        toolTip = icone == nil ? nil : description
        if discret {
            isBordered = false
            contentTintColor = Theme.encre
        }
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard discret else { return }
        // Seulement la sienne : le bouton de macOS peut avoir les siennes.
        if let zoneSurvol { removeTrackingArea(zoneSurvol) }
        let zone = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(zone)
        zoneSurvol = zone
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if discret { isBordered = true }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if discret { isBordered = false }
    }

    // Caché sous le pointeur, il ne reçoit pas la sortie de la souris.
    override func viewDidHide() {
        super.viewDidHide()
        if discret { isBordered = false }
    }

    @objc private func presser() { agir() }
}

/// Interrupteur de macOS, pour les fenêtres ordinaires. Dans le panneau, voir `Interrupteur`.
final class InterrupteurMac: NSSwitch {
    private let agir: (Bool) -> Void

    init(_ allume: Bool, description: String, action agir: @escaping (Bool) -> Void) {
        self.agir = agir
        super.init(frame: .zero)
        state = allume ? .on : .off
        setFrameSize(intrinsicContentSize)
        target = self
        action = #selector(changer)
        setAccessibilityLabel(description)
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc private func changer() { agir(state == .on) }
}

/// Choix entre quelques réponses, pour les fenêtres ordinaires. Dans le panneau, voir `SegmentsVerre`.
final class SegmentsMac: NSSegmentedControl {
    private let agir: (Int) -> Void

    init(_ titres: [String], choisi: Int, description: String, action agir: @escaping (Int) -> Void) {
        self.agir = agir
        super.init(frame: .zero)
        let police = NSFont.systemFont(ofSize: 13, weight: .semibold)
        segmentCount = titres.count
        trackingMode = .selectOne
        controlSize = .large
        borderShape = .capsule
        font = police
        var total: CGFloat = 6
        for (i, titre) in titres.enumerated() {
            setLabel(titre, forSegment: i)
            total += ceil((titre as NSString).size(withAttributes: [.font: police]).width) + 26
        }
        // Les réponses se partagent la largeur du contrôle. Avec une largeur fixée pour chacune, macOS ajoute sa place
        // entre elles et le dessin dépasse du cadre.
        segmentDistribution = .fillProportionally
        selectedSegment = choisi
        setFrameSize(NSSize(width: max(total, intrinsicContentSize.width), height: intrinsicContentSize.height))
        target = self
        action = #selector(choisir)
        setAccessibilityLabel(description)
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc private func choisir() { agir(selectedSegment) }
}

/// Curseur de macOS, de 0 à 100, pour les fenêtres ordinaires. Dans le panneau, voir `CurseurPanneau`.
final class CurseurMac: NSSlider {
    private let agir: (Int) -> Void

    init(frame: NSRect, valeur: Int, description: String, action agir: @escaping (Int) -> Void) {
        self.agir = agir
        super.init(frame: frame)
        minValue = 0
        maxValue = 100
        isContinuous = true
        target = self
        action = #selector(glisser)
        setAccessibilityLabel(description)
        montrer(valeur)
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func montrer(_ valeur: Int) {
        trackFillColor = Theme.accent
        if Int(doubleValue.rounded()) != valeur { doubleValue = Double(valeur) }
    }

    @objc private func glisser() { agir(Int(doubleValue.rounded())) }
}

/// Trait de séparation de macOS, horizontal ou vertical selon son cadre.
func separateur(_ frame: NSRect) -> NSBox {
    let b = NSBox(frame: frame)
    b.boxType = .separator
    return b
}

/// Cadre de macOS qui réunit quelques éléments, posés par-dessus.
func cadreMac(_ frame: NSRect) -> NSBox {
    let b = NSBox(frame: frame)
    b.boxType = .primary
    b.titlePosition = .noTitle
    return b
}
