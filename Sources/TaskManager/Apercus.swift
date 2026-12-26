import AppKit
import Noyau
import ScreenCaptureKit

/// Images des fenêtres, prises seulement quand une liste est ouverte puis oubliées à sa fermeture.
final class Apercus {
    private var images: [UInt32: NSImage] = [:]
    private var tour = 0
    /// Fenêtres dont l'image est déjà demandée.
    private var attendues: Set<UInt32> = []

    static var autorises: Bool { CGPreflightScreenCaptureAccess() }

    /// Affiche la demande de macOS, une seule fois. Ensuite, le choix se fait dans Réglages Système.
    static func demander() {
        if !CGRequestScreenCaptureAccess(),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    func image(de fenetre: Fenetre) -> NSImage? { fenetre.identifiant.flatMap { images[$0] } }

    func oublier() {
        tour += 1
        images = [:]
        attendues = []
    }

    /// Prend une petite image de chaque fenêtre qui n'en a pas encore, l'une après l'autre. `nouvelle` est appelée sur le fil principal.
    func charger(_ fenetres: [Fenetre], points: CGFloat, nouvelle: @escaping (UInt32) -> Void) {
        guard Self.autorises else { return }
        let voulues = fenetres.compactMap(\.identifiant).filter { images[$0] == nil }
        guard !attendues.isSuperset(of: voulues) else { return }
        tour += 1
        let courant = tour
        attendues = Set(voulues)
        Task { @MainActor in
            // Une image manquée pourra être redemandée.
            defer { if courant == self.tour { self.attendues = [] } }
            guard let contenu = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
            for identifiant in voulues {
                guard courant == self.tour else { return }
                guard let source = contenu.windows.first(where: { $0.windowID == identifiant }),
                      let image = await Self.prendre(source, largeur: points * 2) else { continue }
                guard courant == self.tour else { return }
                self.images[identifiant] = image
                nouvelle(identifiant)
            }
        }
    }

    /// Image nette d'une seule fenêtre, pour la montrer à sa place sur le bureau.
    @MainActor static func grande(_ identifiant: UInt32) async -> NSImage? {
        guard autorises,
              let contenu = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false),
              let source = contenu.windows.first(where: { $0.windowID == identifiant }) else { return nil }
        return await prendre(source, largeur: source.frame.width * 2)
    }

    /// Le bureau sans aucune fenêtre : fond d'écran, Dock et barre des menus.
    @MainActor static func bureau(_ ecran: NSScreen) async -> NSImage? {
        guard autorises,
              let numero = ecran.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let contenu = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let affichage = contenu.displays.first(where: { $0.displayID == numero }) else { return nil }
        let moi = ProcessInfo.processInfo.processIdentifier
        let cachees = contenu.windows.filter { f in
            f.owningApplication?.processID == moi || (f.windowLayer == 0 && f.owningApplication?.bundleIdentifier != "com.apple.dock")
        }
        let reglages = SCStreamConfiguration()
        // Pleine résolution : le Dock reste net. L'image est oubliée dès que l'aperçu disparaît.
        reglages.width = Int(ecran.frame.width * ecran.backingScaleFactor)
        reglages.height = Int(ecran.frame.height * ecran.backingScaleFactor)
        reglages.showsCursor = false
        let filtre = SCContentFilter(display: affichage, excludingWindows: cachees)
        guard let cg = try? await SCScreenshotManager.captureImage(contentFilter: filtre, configuration: reglages) else { return nil }
        return NSImage(cgImage: cg, size: ecran.frame.size)
    }

    @MainActor private static func prendre(_ source: SCWindow, largeur: CGFloat) async -> NSImage? {
        guard source.frame.width > 0, source.frame.height > 0 else { return nil }
        let echelle = min(largeur / source.frame.width, 2)
        let reglages = SCStreamConfiguration()
        reglages.width = max(Int(source.frame.width * echelle), 1)
        reglages.height = max(Int(source.frame.height * echelle), 1)
        reglages.showsCursor = false
        reglages.scalesToFit = true
        reglages.ignoreShadowsSingleWindow = true
        let filtre = SCContentFilter(desktopIndependentWindow: source)
        guard let cg = try? await SCScreenshotManager.captureImage(contentFilter: filtre, configuration: reglages) else { return nil }
        return NSImage(cgImage: cg, size: source.frame.size)
    }
}
