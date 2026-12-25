import AppKit

/// Le nom d'un écran ou d'un bureau, dans une capsule discrète : grise dans la liste, verre sombre sur l'aperçu d'une fenêtre.
final class CapsuleLieu: VueRetournee {
    static let hauteur: CGFloat = 18

    private let icone = NSImageView()
    private let nom: NSTextField
    private let surImage: Bool
    private let k: CGFloat
    /// Largeur qui montre le nom en entier. Plus étroite, la capsule le coupe.
    let largeur: CGFloat

    init(_ lieu: String, bureau: Bool, surImage: Bool = false, echelle: CGFloat = 1) {
        self.surImage = surImage
        k = echelle
        let encre = surImage ? NSColor(code: "EDF1F6") : Theme.encre
        nom = texte(lieu, taille: (surImage ? 12 : 11) * echelle, graisse: surImage ? .medium : .semibold, couleur: encre)
        largeur = nom.largeurEntiere + (surImage ? 35 : 25) * echelle
        super.init(frame: .zero)
        icone.image = symbole(bureau ? "rectangle.on.rectangle" : "display", taille: (surImage ? 11 : 9) * echelle)
        icone.contentTintColor = encre
        addSubview(icone)
        addSubview(nom)
        // La ligne et l'aperçu disent déjà le lieu.
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let marge = (surImage ? 9 : 6) * k, cote = (surImage ? 15 : 12) * k, debut = marge + cote + (surImage ? 3 : 2) * k
        icone.frame = NSRect(x: marge, y: (bounds.height - cote) / 2, width: cote, height: cote)
        let h = ceil(nom.intrinsicContentSize.height)
        nom.frame = NSRect(x: debut, y: ((bounds.height - h) / 2).rounded(), width: max(bounds.width - debut - (surImage ? 8 : 5) * k, 0), height: h)
        needsDisplay = true
    }

    /// Le nom affiché est coupé. Pour les vérifications automatiques.
    var estCoupee: Bool { !(nom.cell?.expansionFrame(withFrame: nom.bounds, in: nom).isEmpty ?? true) }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        (surImage ? NSColor(srgbRed: 0.09, green: 0.11, blue: 0.15, alpha: 0.86) : Theme.capsule).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()
        let filet = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: r - 0.25, yRadius: r - 0.25)
        filet.lineWidth = 0.5
        (surImage ? NSColor(white: 1, alpha: 0.22) : Theme.filetCapsule).setStroke()
        filet.stroke()
    }
}
