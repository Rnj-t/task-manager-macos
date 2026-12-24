import AppKit
import Noyau

/// Bande invisible au bord de l'écran. Elle reçoit la souris directement,
/// donc l'app n'a pas à surveiller les mouvements partout ailleurs, et n'a besoin d'aucune autorisation.
final class CapteurBord {
    /// Comment la bande réagit : au simple passage, ou à une poussée contre le bord.
    enum Mode: Equatable { case survol, poussee(Double) }

    struct Forme: Equatable {
        var bord: Bord
        var mode: Mode
        var largeur: CGFloat
        var hauteur: CGFloat
        /// Écran choisi, ou nil pour réagir sur tous ceux dont le bord est libre.
        var ecran: String?
    }

    var entree: (NSScreen) -> Void = { _ in }
    var sortie: () -> Void = {}
    var ouverture: (NSScreen) -> Void = { _ in }

    private(set) var forme: Forme?
    private var bandes: [NSPanel] = []

    deinit { retirer() }

    func retirer() {
        bandes.forEach { $0.orderOut(nil) }
        bandes = []
        forme = nil
    }

    /// `forcer` : à utiliser quand les écrans ont changé.
    func installer(_ nouvelle: Forme, forcer: Bool = false) {
        guard forcer || nouvelle != forme else { return }
        retirer()
        forme = nouvelle
        bandes = (nouvelle.ecran == nil ? Self.ecrans(nouvelle.bord) : NSScreen.screens.filter { Ecrans.identifiant($0) == nouvelle.ecran }).map { creerBande($0, nouvelle) }
    }

    /// Seuls les bords extérieurs arrêtent le pointeur.
    static func ecrans(_ bord: Bord) -> [NSScreen] {
        NSScreen.screens.filter { ecran in
            let x = bord == .gauche ? ecran.frame.minX - 1 : ecran.frame.maxX + 1
            return !NSScreen.screens.contains { autre in
                autre != ecran && autre.frame.minX <= x && x <= autre.frame.maxX
                    && autre.frame.minY < ecran.frame.maxY && ecran.frame.minY < autre.frame.maxY
            }
        }
    }

    /// Fenêtre que l'on ne voit pas, mais qui reçoit la souris.
    fileprivate static func surfaceInvisible(_ cadre: NSRect, niveau: NSWindow.Level) -> NSPanel {
        let f = NSPanel(contentRect: cadre, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        f.isReleasedWhenClosed = false
        f.level = niveau
        f.isOpaque = false
        f.hasShadow = false
        f.backgroundColor = NSColor.black.withAlphaComponent(0.01)
        f.ignoresMouseEvents = false
        f.hidesOnDeactivate = false
        f.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return f
    }

    private func creerBande(_ ecran: NSScreen, _ forme: Forme) -> NSPanel {
        let zone = Ecrans.zonePanneau(ecran)
        let hauteur = min(forme.hauteur, zone.height)
        let x = forme.bord == .gauche ? ecran.frame.minX : ecran.frame.maxX - forme.largeur
        let cadre = NSRect(x: x, y: zone.midY - hauteur / 2, width: forme.largeur, height: hauteur)
        let bande = Self.surfaceInvisible(cadre, niveau: NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1))
        let vue = VueBande(forme)
        vue.entree = { [weak self, weak ecran] in if let ecran { self?.entree(ecran) } }
        vue.sortie = { [weak self] in self?.sortie() }
        vue.ouverture = { [weak self, weak ecran] in if let ecran { self?.ouverture(ecran) } }
        bande.contentView = vue
        bande.orderFrontRegardless()
        return bande
    }
}

/// Zone sensible posée sur la réglette d'icônes : elle réagit à l'approche du pointeur et au clic.
final class ZoneReglette {
    var entree: () -> Void = {}
    var clic: () -> Void = {}
    private var fenetre: NSPanel?

    deinit { fenetre?.orderOut(nil) }

    func poser(_ cadre: NSRect) {
        let f = fenetre ?? {
            // Sous la bande du bord, qui doit continuer à recevoir la poussée.
            let f = CapteurBord.surfaceInvisible(cadre, niveau: .popUpMenu)
            let vue = VueZone()
            vue.entree = { [weak self] in self?.entree() }
            vue.clic = { [weak self] in self?.clic() }
            f.contentView = vue
            return f
        }()
        fenetre = f
        if f.frame != cadre { f.setFrame(cadre, display: true) }
        f.orderFrontRegardless()
    }

    func retirer() { fenetre?.orderOut(nil) }
}

private final class VueZone: NSView {
    var entree: () -> Void = {}
    var clic: () -> Void = {}

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { entree() }
    // Le pointeur peut déjà être là quand la zone apparaît.
    override func mouseMoved(with event: NSEvent) { entree() }
    override func mouseDown(with event: NSEvent) { clic() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class VueBande: NSView {
    var entree: () -> Void = {}
    var sortie: () -> Void = {}
    var ouverture: () -> Void = {}
    private var poussee = PousseeBord()
    private let forme: CapteurBord.Forme

    init(_ forme: CapteurBord.Forme) {
        self.forme = forme
        super.init(frame: .zero)
        if case .poussee(let duree) = forme.mode { poussee = PousseeBord(dureeMinimale: duree) }
    }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { entree() }

    override func mouseMoved(with event: NSEvent) {
        guard case .poussee = forme.mode else { return }
        if poussee.mouvement(auBord: true, deltaX: event.deltaX, bord: forme.bord, instant: event.timestamp) { ouverture() }
    }

    override func mouseExited(with event: NSEvent) {
        poussee.reinitialiser()
        sortie()
    }

    override func mouseDown(with event: NSEvent) { ouverture() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
