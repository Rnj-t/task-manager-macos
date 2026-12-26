import AppKit
import Noyau
import QuartzCore

/// La sélection : le contour de l'élément choisi, selon le style réglé dans `Preferences.styleSelection`.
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
        let cadre = NSRect(x: x.valeur, y: y.valeur, width: max(largeur.valeur, 1), height: max(hauteur.valeur, 1))
        // Agrandie, la couche compte en points de l'écran alors que la vue garde les mesures du design.
        let k = couche.bounds.width / bounds.width
        let versLeBas = couche.contentsAreFlipped()
        sens = versLeBas
        surface.peindre(cadre, rayon: rayon, k: k, versLeBas: versLeBas, sombre: effectiveAppearance.estSombre) { r in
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

/// Le contour de la sélection et son voile. Ce sont des couches et non des dessins : elles changent de taille sans rien redessiner
/// ni étirer, et le système joue seul leurs fondus, même quand l'app est occupée.
private final class SurfaceSelection: CALayer {
    /// Le voile, à la taille de la sélection.
    let corps = CALayer()
    /// Un trait sombre d'un point, juste dehors : sans lui, le reflet se perd devant une fenêtre blanche.
    private let ourlet = CALayer()
    private let reflet = CAGradientLayer()
    /// Ne garde du reflet que le contour.
    private let anneau = CAShapeLayer()

    override init() {
        super.init()
        for couche in [corps, ourlet, reflet] { addSublayer(couche) }
        anneau.fillColor = nil
        anneau.strokeColor = NSColor.black.cgColor
        reflet.mask = anneau
        reflet.locations = [0, 0.38, 0.62, 1]
    }

    // Core Animation copie la couche pour l'afficher pendant une animation.
    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { nil }

    func peindre(_ cadre: NSRect, rayon: CGFloat, k: CGFloat, versLeBas: Bool, sombre: Bool, place: (NSRect) -> CGRect) {
        let teintes = Theme.selection(sombre: sombre), entier = place(cadre), r = min(rayon, cadre.height / 2) * k
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Les sous-couches gardent les coordonnées de la vue.
        bounds = entier
        position = CGPoint(x: entier.midX, y: entier.midY)
        corps.frame = entier
        corps.cornerRadius = r
        corps.backgroundColor = teintes.voile.cgColor
        let fin = k
        ourlet.frame = entier.insetBy(dx: -fin, dy: -fin)
        ourlet.cornerRadius = r + fin
        ourlet.borderWidth = fin
        ourlet.borderColor = teintes.ourlet.cgColor

        let trait = teintes.trait * k
        reflet.frame = entier
        reflet.colors = [teintes.debut, teintes.creux, teintes.creux, teintes.fin].map(\.cgColor)
        // La lumière vient d'en haut à gauche et revient en bas à droite, selon le même angle quelle que soit la forme.
        let angle = 145 * CGFloat.pi / 180, dx = sin(angle), dy = -cos(angle)
        let demi = (entier.width * dx + entier.height * dy) / 2
        let px = demi * dx / max(entier.width, 1), py = demi * dy / max(entier.height, 1) * (versLeBas ? 1 : -1)
        reflet.startPoint = CGPoint(x: 0.5 - px, y: 0.5 - py)
        reflet.endPoint = CGPoint(x: 0.5 + px, y: 0.5 + py)
        anneau.frame = reflet.bounds
        anneau.lineWidth = trait
        let bord = reflet.bounds.insetBy(dx: min(trait, entier.width) / 2, dy: min(trait, entier.height) / 2)
        let arrondi = min(max(r - trait / 2, 0), bord.width / 2, bord.height / 2)
        anneau.path = CGPath(roundedRect: bord, cornerWidth: arrondi, cornerHeight: arrondi, transform: nil)
        CATransaction.commit()
    }

    /// Presque immédiat : la sélection répond tout de suite à la souris.
    func allumer() { fondre(de: 0, a: 1, duree: 0.09, cle: "allumage") }

    func eteindre() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [self] in removeFromSuperlayer() }
        // Quittée pendant qu'elle s'allumait, elle repart d'où elle en est.
        let depart = presentation()?.opacity ?? opacity
        removeAnimation(forKey: "allumage")
        fondre(de: depart, a: 0, duree: 0.24, cle: "extinction")
        opacity = 0
        CATransaction.commit()
    }

    private func fondre(de debut: Float, a fin: Float, duree: Double, cle: String) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = debut
        a.toValue = fin
        a.duration = duree
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        add(a, forKey: cle)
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

    /// Sans contour pour la désigner, la fenêtre choisie se détache par une ombre plus creusée.
    var soulevee = false { didSet { if soulevee != oldValue { needsDisplay = true } } }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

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
