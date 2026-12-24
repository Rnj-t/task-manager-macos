import AppKit
import Noyau

/// Amène le pointeur sur la fenêtre que l'on vient de choisir, selon le réglage.
enum Curseur {
    static func rejoindre(_ fenetre: Fenetre) {
        let ici = Cadre(appKit: NSRect(origin: NSEvent.mouseLocation, size: .zero))
        guard let but = Preferences.partagees.suiviCurseur.destination(
            x: ici.x, y: ici.y, fenetre: fenetre.cadre, ecrans: NSScreen.screens.map { Cadre(appKit: $0.frame) }) else { return }
        CGWarpMouseCursorPosition(CGPoint(x: but.x, y: but.y))
        // Sans cela, macOS ignore la souris pendant un quart de seconde.
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}
