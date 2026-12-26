import AppKit
import Noyau
import QuartzCore

/// La sélection : une surface bleu pâle sous l'élément choisi.
/// À la souris, elle s'allume sur place et l'ancienne s'éteint derrière : rien ne court après le pointeur.
/// Au clavier, où l'on avance d'un pas à la fois, elle glisse jusqu'au suivant.
final class Lentille: VueRetournee {
    private var surface = SurfaceSelection()
    private let cadence = Cadence()
    private var x = Ressort(0), y = Ressort(0), largeur = Ressort(0), hauteur = Ressort(0)
    private var but: NSRect?
    private var cle: String?
    private var rayon: CGFloat = 12
    /// Sens vertical des couches au dernier dessin.
    private var sens: Bool?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        surface.isHidden = true
        layer?.addSublayer(surface)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        peindre()
    }

    override func layout() {
        super.layout()
        verifierSens()
    }

    /// macOS ne fixe le sens vertical d'une couche qu'une fois ses vues en place. Dessinée avant, la sélection serait à l'envers.
    func verifierSens() {
        guard but != nil, let sens, let couche = layer, couche.contentsAreFlipped() != sens else { return }
        peindre()
        #if ESSAIS
        Self.redressements += 1
        #endif
    }

    #if ESSAIS
    static var redressements = 0
    #endif

    /// `cadre` est exprimé dans la vue parente, que la lentille recouvre. Sans cadre, elle s'éteint.
    /// `glisse` : au clavier, elle va d'un élément à l'autre au lieu de s'allumer sur place.
    func viser(_ cadre: NSRect?, cle: String?, rayon: CGFloat, glisse: Bool) {
        let ancienne = self.cle, avant = but
        self.cle = cle
        but = cadre
        guard let cadre else {
            if avant != nil { eteindre() }
            return cadence.arreter()
        }
        self.rayon = rayon
        DispatchQueue.main.async { [weak self] in self?.verifierSens() }
        // La liste vient peut-être d'être refaite, ou la teinte de changer.
        if cle == ancienne, cadre == avant { return peindre() }
        let anime = !Preferences.partagees.sansMouvement
        if glisse, anime, avant != nil, cle != ancienne, let ecran = window?.screen ?? NSScreen.main {
            x.cible = cadre.minX; y.cible = cadre.minY; largeur.cible = cadre.width; hauteur.cible = cadre.height
            return cadence.lancer(sur: ecran) { [weak self] ecoule in self?.avancer(ecoule) ?? true }
        }
        cadence.arreter()
        // Le même élément, déplacé dans la liste : la sélection le suit, sans effet.
        let nouveau = cle != ancienne || avant == nil
        if nouveau, avant != nil { eteindre() }
        x.poser(cadre.minX); y.poser(cadre.minY); largeur.poser(cadre.width); hauteur.poser(cadre.height)
        surface.isHidden = false
        peindre()
        if nouveau, anime { surface.allumer() }
    }

    /// Laisse l'ancienne surface s'éteindre où elle est, et en prépare une autre.
    private func eteindre() {
        let ancienne = surface
        surface = SurfaceSelection()
        surface.isHidden = true
        layer?.addSublayer(surface)
        guard !Preferences.partagees.sansMouvement else { return ancienne.removeFromSuperlayer() }
        ancienne.eteindre()
    }

    private func avancer(_ t: Double) -> Bool {
        x.avancer(t, .selection)
        y.avancer(t, .selection)
        largeur.avancer(t, .selection)
        hauteur.avancer(t, .selection)
        let arrivee = [x, y, largeur, hauteur].allSatisfy { $0.estArrive(a: 0.05) }
        if arrivee {
            x.poser(x.cible)
            y.poser(y.cible)
            largeur.poser(largeur.cible)
            hauteur.poser(hauteur.cible)
        }
        peindre()
        return arrivee
    }

    private func peindre() {
        guard let couche = layer, bounds.width > 0, but != nil else { return }
        // Posée à plat pendant qu'elle glisse, elle se soulève en arrivant.
        let leve = 1 - CGFloat(min(1, hypot(x.vitesse, y.vitesse) / 700))
        let retrait = 0.0175 * (1 - leve)
        var cadre = NSRect(x: x.valeur, y: y.valeur, width: max(largeur.valeur, 1), height: max(hauteur.valeur, 1))
        cadre = cadre.insetBy(dx: cadre.width * retrait, dy: cadre.height * retrait)
        // Agrandie, la couche compte en points de l'écran alors que la vue garde les mesures du design.
        let k = couche.bounds.width / bounds.width
        let versLeBas = couche.contentsAreFlipped()
        sens = versLeBas
        surface.peindre(cadre, rayon: rayon, leve: leve, k: k, versLeBas: versLeBas, sombre: effectiveAppearance.estSombre) { r in
            CGRect(x: r.minX * k, y: (versLeBas ? r.minY : self.bounds.height - r.maxY) * k, width: r.width * k, height: r.height * k)
        }
    }

    /// Place affichée, dans la vue parente. Pour les vérifications automatiques.
    var cadreAffiche: NSRect {
        guard let couche = layer, couche.bounds.width > 0, !surface.isHidden else { return .zero }
        let k = bounds.width / couche.bounds.width, c = surface.corps.frame
        return NSRect(x: c.minX * k, y: couche.contentsAreFlipped() ? c.minY * k : bounds.height - c.maxY * k, width: c.width * k, height: c.height * k)
    }
    var enMouvement: Bool { cadence.enCours }
}

/// La surface de la sélection et ses ombres. Ce sont des couches et non des dessins : elles changent de taille sans rien redessiner
/// ni étirer, et le système joue seul leurs fondus, même quand l'app est occupée.
private final class SurfaceSelection: CALayer {
    let corps = CAGradientLayer()
    private let ombres = [CALayer(), CALayer()]

    override init() {
        super.init()
        for couche in ombres + [corps] { addSublayer(couche) }
        for ombre in ombres {
            ombre.shadowOpacity = 1
            // Le décalage est dans la forme : son sens ne dépend pas des couches parentes.
            ombre.shadowOffset = .zero
        }
    }

    // Core Animation copie la couche pour l'afficher pendant une animation.
    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { nil }

    func peindre(_ cadre: NSRect, rayon: CGFloat, leve: CGFloat, k: CGFloat, versLeBas: Bool, sombre: Bool, place: (NSRect) -> CGRect) {
        let teintes = Theme.selection(sombre: sombre), entier = place(cadre)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Les sous-couches gardent les coordonnées de la vue, et l'ensemble grandit depuis son centre.
        bounds = entier
        position = CGPoint(x: entier.midX, y: entier.midY)
        corps.frame = entier
        corps.cornerRadius = min(rayon, cadre.height / 2) * k
        corps.colors = [teintes.haut.cgColor, teintes.bas.cgColor]
        corps.startPoint = CGPoint(x: 0.5, y: versLeBas ? 0 : 1)
        corps.endPoint = CGPoint(x: 0.5, y: versLeBas ? 1 : 0)
        corps.borderWidth = 0.5 * k
        corps.borderColor = (sombre ? NSColor(white: 1, alpha: 0.16) : Theme.accent.withAlphaComponent(0.12)).cgColor
        let portees = [
            Ombre(bas: 1, flou: 2, couleur: Ombre.teinte(sombre, 0.12, 0.25)),
            Ombre(bas: 8, flou: 18, retrait: 8, couleur: Ombre.teinte(sombre, 0.4, 0.6)),
        ]
        for (ombre, o) in zip(ombres, portees) {
            let forme = place(cadre.insetBy(dx: min(o.retrait, cadre.width / 2), dy: min(o.retrait, cadre.height / 2)).offsetBy(dx: 0, dy: o.bas))
            let r = min(max(rayon - o.retrait, 1) * k, forme.width / 2, forme.height / 2)
            ombre.shadowPath = CGPath(roundedRect: forme, cornerWidth: r, cornerHeight: r, transform: nil)
            ombre.shadowRadius = o.flou * k / 2
            ombre.shadowColor = o.couleur.cgColor
            ombre.opacity = Float(0.15 + 0.85 * leve)
        }
        CATransaction.commit()
    }

    /// Pleine dès la première image, elle finit seulement de se poser.
    func allumer() {
        let a = CASpringAnimation(perceptualDuration: ReglageRessort.allumage.duree, bounce: CGFloat(ReglageRessort.allumage.rebond))
        a.keyPath = "transform.scale"
        a.fromValue = 0.97
        a.toValue = 1
        a.duration = a.settlingDuration
        add(a, forKey: "allumage")
    }

    func eteindre() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [self] in removeFromSuperlayer() }
        for (cle, fin) in [("opacity", 0.0), ("transform.scale", 0.97)] {
            let a = CABasicAnimation(keyPath: cle)
            a.fromValue = 1
            a.toValue = fin
            a.duration = 0.14
            a.timingFunction = CAMediaTimingFunction(name: .easeOut)
            add(a, forKey: "extinction-" + cle)
        }
        opacity = 0
        CATransaction.commit()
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
