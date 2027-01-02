import AppKit
import Noyau

/// Fenêtre flottante de l'app : elle ne prend pas la place de l'app active.
class Flottante: NSPanel {
    var surTouche: ((NSEvent) -> Bool)?
    var surModificateurs: ((NSEvent.ModifierFlags) -> Void)?
    var peutPrendreLeClavier = true

    /// Espace transparent autour du verre : sans lui, son ombre serait coupée au carré.
    static let marge: CGFloat = 40

    override var canBecomeKey: Bool { peutPrendreLeClavier }

    init(niveau: NSWindow.Level = .popUpMenu, style: NSWindow.StyleMask = [.borderless, .nonactivatingPanel]) {
        super.init(contentRect: .zero, styleMask: style, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = niveau
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false // le verre dessine déjà la sienne, arrondie
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, surTouche?(event) == true { return }
        if event.type == .flagsChanged { surModificateurs?(event.modifierFlags) }
        super.sendEvent(event)
    }

    private weak var verre: Verre?
    private var ombre: OmbrePlaque?

    /// Présence de l'ombre profonde, de 0 à 1. Seuls le panneau et le sélecteur en ont une.
    var profondeur: CGFloat {
        get { ombre?.alphaValue ?? 0 }
        set { ombre?.alphaValue = newValue }
    }

    var coucheOmbre: CALayer? { ombre?.layer }

    /// Agrandissement du contenu. La taille de la fenêtre se règle à part, avec `cadreVerre`.
    var echelle: CGFloat {
        get { verre?.echelle ?? 1 }
        set { verre?.echelle = newValue }
    }

    /// Pose le contenu dans une plaque de verre arrondie, avec la marge pour l'ombre.
    @discardableResult
    func vitrer(_ contenu: NSView, rayon: CGFloat, echelle: CGFloat = 1, profond: Bool = false) -> Verre {
        let verre = Verre(rayon: rayon, contenu: contenu, echelle: echelle)
        let fond = NSView()
        if profond {
            // Le verre répond au pointeur, comme celui des contrôles de macOS.
            verre.effectIsInteractive = true
            let o = OmbrePlaque(verre)
            fond.addSubview(o)
            ombre = o
        }
        fond.addSubview(verre)
        verre.translatesAutoresizingMaskIntoConstraints = false
        let debut = verre.leadingAnchor.constraint(equalTo: fond.leadingAnchor, constant: Self.marge)
        let fin = verre.trailingAnchor.constraint(equalTo: fond.trailingAnchor, constant: -Self.marge)
        cotes = (debut, fin)
        NSLayoutConstraint.activate([
            debut, fin,
            verre.topAnchor.constraint(equalTo: fond.topAnchor, constant: Self.marge),
            verre.bottomAnchor.constraint(equalTo: fond.bottomAnchor, constant: -Self.marge),
        ])
        if let ombre {
            ombre.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                ombre.leadingAnchor.constraint(equalTo: verre.leadingAnchor, constant: -Self.marge),
                ombre.trailingAnchor.constraint(equalTo: verre.trailingAnchor, constant: Self.marge),
                ombre.topAnchor.constraint(equalTo: fond.topAnchor), ombre.bottomAnchor.constraint(equalTo: fond.bottomAnchor),
            ])
        }
        contentView = fond
        self.verre = verre
        return verre
    }

    /// Affiche la fenêtre, qui grandit légèrement jusqu'à sa taille.
    func apparaitre() {
        orderFrontRegardless()
        guard !Preferences.partagees.sansMouvement, let fond = contentView else { return }
        fond.wantsLayer = true
        guard let couche = fond.layer else { return }
        let depart: CGFloat = 0.94
        // La couche grandit depuis son point d'ancrage : ce décalage garde le centre en place.
        let decalage = CATransform3DMakeTranslation(couche.bounds.width * (0.5 - couche.anchorPoint.x) * (1 - depart),
                                                    couche.bounds.height * (0.5 - couche.anchorPoint.y) * (1 - depart), 0)
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = NSValue(caTransform3D: CATransform3DScale(decalage, depart, depart, 1))
        animation.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        animation.duration = 0.16
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
        couche.add(animation, forKey: "apparition")
    }

    private var cotes: (debut: NSLayoutConstraint, fin: NSLayoutConstraint)?
    private var cadreLimite: NSRect?

    /// Bande horizontale que la fenêtre ne quitte pas : le verre glisse alors dedans et disparaît à sa limite.
    /// Le panneau ne déborde ainsi pas sur l'écran voisin, et sa fenêtre reste immobile pendant qu'il glisse.
    var limite: ClosedRange<CGFloat>? {
        didSet {
            guard limite != oldValue else { return }
            if limite == nil { cadreLimite = nil; cotes?.debut.constant = Self.marge; cotes?.fin.constant = -Self.marge }
        }
    }

    /// Cadre du verre, sans la marge.
    var cadreVerre: NSRect {
        get { cadreLimite ?? frame.insetBy(dx: Self.marge, dy: Self.marge) }
        set {
            let entier = newValue.insetBy(dx: -Self.marge, dy: -Self.marge)
            guard let limite else { return setFrame(entier, display: true) }
            cadreLimite = newValue
            cotes?.debut.constant = newValue.minX - limite.lowerBound
            cotes?.fin.constant = newValue.maxX - limite.upperBound
            setFrame(NSRect(x: limite.lowerBound, y: entier.minY, width: limite.upperBound - limite.lowerBound, height: entier.height), display: true)
        }
    }

    // macOS ramène sinon les fenêtres dans l'écran, et le panneau doit pouvoir en sortir.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Ombre large sous une plaque de verre, en plus de celle de macOS.
private final class OmbrePlaque: NSView {
    private weak var verre: Verre?

    init(_ verre: Verre) {
        self.verre = verre
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        // Ces grands flous sont longs à calculer : seulement quand la taille change.
        let change = newSize != frame.size
        super.setFrameSize(newSize)
        if change { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let m = Flottante.marge, sombre = effectiveAppearance.estSombre
        let cadre = bounds.insetBy(dx: m, dy: m)
        guard let verre, cadre.width > 0, cadre.height > 0 else { return }
        Ombre.dessiner([
            Ombre(bas: 3, flou: 10, retrait: 2, couleur: Ombre.teinte(sombre, 0.12, 0.3)),
            Ombre(bas: 14, flou: 30, retrait: 10, couleur: Ombre.teinte(sombre, 0.4, 0.6)),
        ], autour: cadre, rayon: verre.cornerRadius, dans: self)
    }
}

extension Cadre {
    /// macOS compte les fenêtres depuis le haut du premier écran, AppKit depuis le bas.
    private static var hauteurReference: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    var rectAppKit: NSRect { NSRect(x: x, y: Self.hauteurReference - y - hauteur, width: largeur, height: hauteur) }

    init(appKit r: NSRect) {
        self.init(x: r.minX, y: Self.hauteurReference - r.maxY, largeur: r.width, hauteur: r.height)
    }
}

/// Petit message en bas de l'écran, avec une action. Disparaît après six secondes.
final class Message {
    static let partage = Message()
    private var fenetre: Flottante?
    private var minuterie: Timer?
    /// Message affiché en ce moment.
    private(set) var phrase: String?

    func montrer(_ phrase: String, bouton: String, sur ecran: NSScreen? = nil, action: @escaping () -> Void) {
        cacher()
        guard let ecran = ecran ?? Ecrans.actif else { return }
        let zone = ecran.visibleFrame
        let contenu = VueRetournee(frame: NSRect(x: 0, y: 0, width: 440, height: 52))
        let champ = texte(phrase, taille: 14, graisse: .medium)
        champ.frame = NSRect(x: 20, y: 17, width: 306, height: 18)
        contenu.addSubview(champ)
        contenu.addSubview(BoutonMac(frame: NSRect(x: 340, y: 8, width: 92, height: 36), titre: bouton, principal: true, description: bouton) { [weak self] in
            self?.cacher()
            action()
        })
        let f = Flottante()
        f.peutPrendreLeClavier = false
        f.vitrer(contenu, rayon: CGFloat(Coins.message), echelle: Preferences.partagees.echelle(sur: ecran))
        let taille = NSSize(width: 440, height: 52) * f.echelle
        f.cadreVerre = NSRect(x: zone.midX - taille.width / 2, y: zone.minY + 16, width: taille.width, height: taille.height)
        f.orderFrontRegardless()
        NSAccessibility.post(element: f, notification: .announcementRequested, userInfo: [.announcement: phrase])
        fenetre = f
        self.phrase = phrase
        minuterie = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { [weak self] _ in self?.cacher() }
    }

    func cacher() {
        minuterie?.invalidate()
        minuterie = nil
        fenetre?.orderOut(nil)
        fenetre = nil
        phrase = nil
    }
}
