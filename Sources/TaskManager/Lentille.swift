import AppKit
import Noyau
import QuartzCore

/// La sélection : une surface bleu pâle qui glisse à plat d'un élément à l'autre, puis se soulève en arrivant.
final class Lentille: VueRetournee {
    private static let marge: CGFloat = 26
    private let ombre = Portee()
    private let corps = Surface()
    private let cadence = Cadence()
    private var x = Ressort(0), y = Ressort(0), largeur = Ressort(0), hauteur = Ressort(0), presence = Ressort(0)
    private var but: NSRect?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for vue in [ombre, corps] {
            // Pendant le mouvement, l'image est étirée au lieu d'être redessinée.
            vue.wantsLayer = true
            vue.layerContentsRedrawPolicy = .onSetNeedsDisplay
            vue.layerContentsPlacement = .scaleAxesIndependently
            addSubview(vue)
        }
        peindre()
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// `cadre` est exprimé dans la vue parente, que la lentille recouvre. Sans cadre, elle s'efface.
    func viser(_ cadre: NSRect?, rayon: CGFloat) {
        if corps.rayon != rayon {
            corps.rayon = rayon
            ombre.rayon = rayon
        }
        guard cadre != but else { return }
        let apparait = but == nil
        but = cadre
        if let cadre {
            let cibles = [cadre.minX, cadre.minY, cadre.width, cadre.height].map(Double.init)
            // Elle apparaît sur place, puis se déplace.
            if apparait {
                x.poser(cibles[0]); y.poser(cibles[1]); largeur.poser(cibles[2]); hauteur.poser(cibles[3])
            } else {
                x.cible = cibles[0]; y.cible = cibles[1]; largeur.cible = cibles[2]; hauteur.cible = cibles[3]
            }
        }
        presence.cible = cadre == nil ? 0 : 1
        if apparait {
            // Le premier dessin se fait à la bonne taille.
            peindre()
            ombre.needsDisplay = true
            corps.needsDisplay = true
        }
        guard !Preferences.partagees.sansMouvement, let ecran = window?.screen ?? NSScreen.main else {
            cadence.arreter()
            return finir()
        }
        cadence.lancer(sur: ecran) { [weak self] ecoule in self?.avancer(ecoule) ?? true }
    }

    private func avancer(_ t: Double) -> Bool {
        x.avancer(t, .selection)
        y.avancer(t, .selection)
        largeur.avancer(t, .selection)
        hauteur.avancer(t, .selection)
        presence.avancer(t, ReglageRessort(0.2, 0))
        guard [x, y, largeur, hauteur].allSatisfy({ $0.estArrive(a: 0.05) }), presence.estArrive(a: 0.004) else {
            peindre()
            return false
        }
        finir()
        return true
    }

    private func finir() {
        x.poser(x.cible)
        y.poser(y.cible)
        largeur.poser(largeur.cible)
        hauteur.poser(hauteur.cible)
        presence.poser(presence.cible)
        peindre()
        // À l'arrêt, un dessin à la taille exacte.
        ombre.needsDisplay = true
        corps.needsDisplay = true
    }

    private func peindre() {
        let visible = CGFloat(min(max(presence.valeur, 0), 1))
        let leve = visible * (1 - CGFloat(min(1, hypot(x.vitesse, y.vitesse) / 700)))
        let retrait = 0.0175 * (1 - leve)
        let cadre = NSRect(x: x.valeur, y: y.valeur, width: max(largeur.valeur, 1), height: max(hauteur.valeur, 1))
        corps.frame = cadre.insetBy(dx: cadre.width * retrait, dy: cadre.height * retrait)
        ombre.frame = corps.frame.insetBy(dx: -Self.marge, dy: -Self.marge)
        corps.alphaValue = visible
        ombre.alphaValue = visible * (0.15 + 0.85 * leve)
    }

    private final class Surface: VueRetournee {
        var rayon: CGFloat = 12 { didSet { needsDisplay = true } }

        override func draw(_ dirtyRect: NSRect) {
            let sombre = effectiveAppearance.estSombre, teintes = Theme.selection(sombre: sombre)
            NSGradient(starting: teintes.haut, ending: teintes.bas)?
                .draw(in: NSBezierPath(roundedRect: bounds, xRadius: rayon, yRadius: rayon), angle: 90)
            (sombre ? NSColor(white: 1, alpha: 0.16) : Theme.accent.withAlphaComponent(0.12)).setStroke()
            let filet = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: rayon, yRadius: rayon)
            filet.lineWidth = 0.5
            filet.stroke()
        }
    }

    private final class Portee: VueRetournee {
        var rayon: CGFloat = 12 { didSet { needsDisplay = true } }

        override func draw(_ dirtyRect: NSRect) {
            let sombre = effectiveAppearance.estSombre
            Ombre.dessiner([
                Ombre(bas: 1, flou: 2, couleur: Ombre.teinte(sombre, 0.12, 0.25)),
                Ombre(bas: 8, flou: 18, retrait: 8, couleur: Ombre.teinte(sombre, 0.4, 0.6)),
            ], autour: bounds.insetBy(dx: Lentille.marge, dy: Lentille.marge), rayon: rayon, dans: self)
        }
    }
}

/// Image d'une fenêtre, cadrée comme une photo : elle remplit la vignette, le haut reste visible.
/// Elle porte une ombre, et parfois l'icône de l'app dans un coin.
final class Vignette: NSView {
    /// Place de l'ombre et de l'icône autour de l'image.
    private static let marge: CGFloat = 16

    var image: NSImage? { didSet { needsDisplay = true } }
    var icone: NSImage?
    var rayon: CGFloat = 8
    /// Côté de l'icône posée sur le coin, et ce qui en dépasse à droite et en bas.
    var pastille: (cote: CGFloat, droite: CGFloat, bas: CGFloat)?
    var estompee = false

    var cadre: NSRect {
        get { frame.insetBy(dx: Self.marge, dy: Self.marge) }
        set {
            frame = newValue.insetBy(dx: -Self.marge, dy: -Self.marge)
            needsDisplay = true
        }
    }

    /// L'élément choisi s'approche un peu, et son ombre se creuse.
    var soulevee = false {
        didSet {
            guard soulevee != oldValue else { return }
            needsDisplay = true
            zoomer(soulevee ? 1.045 : 1)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func zoomer(_ k: CGFloat) {
        guard !Preferences.partagees.sansMouvement, let couche = layer else { return }
        // La couche grandit depuis son point d'ancrage : ce décalage garde le centre en place.
        let dx = couche.bounds.width * (0.5 - couche.anchorPoint.x) * (1 - k), dy = couche.bounds.height * (0.5 - couche.anchorPoint.y) * (1 - k)
        let animation = CASpringAnimation(perceptualDuration: ReglageRessort.vif.duree, bounce: CGFloat(ReglageRessort.vif.rebond))
        animation.keyPath = "transform"
        animation.fromValue = NSValue(caTransform3D: couche.presentation()?.transform ?? CATransform3DIdentity)
        animation.toValue = NSValue(caTransform3D: CATransform3DScale(CATransform3DMakeTranslation(dx, dy, 0), k, k, 1))
        animation.duration = animation.settlingDuration
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = k == 1
        couche.add(animation, forKey: "zoom")
    }

    override func draw(_ dirtyRect: NSRect) {
        let c = bounds.insetBy(dx: Self.marge, dy: Self.marge), sombre = effectiveAppearance.estSombre
        let part: CGFloat = estompee ? 0.55 : 1
        Ombre.dessiner(soulevee
            ? [Ombre(bas: 2, flou: 4, couleur: Ombre.teinte(sombre, 0.16 * part, 0.4)),
               Ombre(bas: 7, flou: 14, retrait: 4, couleur: Ombre.teinte(sombre, 0.42 * part, 0.7))]
            : [Ombre(bas: 1, flou: 2, couleur: Ombre.teinte(sombre, 0.14 * part, 0.35)),
               Ombre(bas: 4, flou: 9, retrait: 3, couleur: Ombre.teinte(sombre, 0.26 * part, 0.5))],
            autour: c, rayon: rayon, dans: self)
        let forme = NSBezierPath(roundedRect: c, xRadius: rayon, yRadius: rayon)
        NSGraphicsContext.saveGraphicsState()
        forme.addClip()
        let avecImage = image.map { $0.size.width > 0 && $0.size.height > 0 } ?? false
        if avecImage, let image {
            let k = max(c.width / image.size.width, c.height / image.size.height)
            let taille = NSSize(width: image.size.width * k, height: image.size.height * k)
            NSGraphicsContext.current?.imageInterpolation = .high
            image.draw(in: NSRect(x: c.minX, y: c.maxY - taille.height, width: taille.width, height: taille.height),
                       from: .zero, operation: .sourceOver, fraction: part)
        } else {
            Theme.puits.setFill()
            forme.fill()
            let cote = min(c.height * 0.55, 56)
            icone?.draw(in: NSRect(x: c.midX - cote / 2, y: c.midY - cote / 2, width: cote, height: cote),
                        from: .zero, operation: .sourceOver, fraction: part)
        }
        NSGraphicsContext.restoreGraphicsState()
        Theme.trait.setStroke()
        NSBezierPath(roundedRect: c.insetBy(dx: 0.5, dy: 0.5), xRadius: rayon - 0.5, yRadius: rayon - 0.5).stroke()
        if avecImage, let p = pastille {
            icone?.draw(in: NSRect(x: c.maxX + p.droite - p.cote, y: c.minY - p.bas, width: p.cote, height: p.cote))
        }
    }
}
