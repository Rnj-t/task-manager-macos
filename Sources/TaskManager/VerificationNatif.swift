#if ESSAIS
import AppKit
import SwiftUI

/// Planche de comparaison, dans une plaque comme celle du panneau et avec l'app en arrière-plan :
/// ce que l'app dessine, le contrôle d'AppKit, puis celui de SwiftUI à qui l'on demande l'apparence active.
@MainActor
enum VerificationNatif {
    private static let largeur: CGFloat = 860, pas: CGFloat = 66

    static func photographier() {
        guard ProcessInfo.processInfo.environment["TM_CAPTURES"] != nil, let ecran = NSScreen.screens.first else { return }
        let lignes = Self.lignes()
        let contenu = VueRetournee(frame: NSRect(x: 0, y: 0, width: largeur, height: 60 + CGFloat(lignes.count) * pas))
        for (i, titre) in ["Dessiné par l’app", "Apple, AppKit", "Apple, SwiftUI actif"].enumerated() {
            let t = texte(titre, taille: 13, graisse: .semibold)
            t.frame = NSRect(x: 150 + CGFloat(i) * 235, y: 20, width: 220, height: 18)
            contenu.addSubview(t)
        }
        for (i, ligne) in lignes.enumerated() {
            let milieu = 60 + CGFloat(i) * pas + pas / 2
            let t = texte(ligne.nom, taille: 13)
            t.frame = NSRect(x: 20, y: milieu - 9, width: 126, height: 18)
            contenu.addSubview(t)
            for (j, vue) in ligne.vues.enumerated() {
                guard let vue else { continue }
                vue.setFrameOrigin(NSPoint(x: 150 + CGFloat(j) * 235, y: (milieu - vue.frame.height / 2).rounded()))
                contenu.addSubview(vue)
            }
        }
        let f = Flottante()
        f.vitrer(contenu, rayon: 32)
        let zone = ecran.visibleFrame
        f.cadreVerre = NSRect(x: (zone.midX - largeur / 2).rounded(), y: (zone.midY - contenu.frame.height / 2).rounded(), width: largeur, height: contenu.frame.height)
        // Le panneau s'affiche toujours au-dessus d'une autre app : la planche aussi, sinon rien ne grise.
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
        NSApp.deactivate()
        _ = Verification.attendreQue { !NSApp.isActive }
        // Ouvert à la souris, le panneau n'a pas le clavier : c'est là que macOS grise ses contrôles.
        f.peutPrendreLeClavier = false
        f.orderFrontRegardless()
        Verification.attendre(1)
        // Une fois dans la fenêtre, la sélection connaît sa taille.
        contenu.subviews.compactMap { $0 as? Lentille }.forEach { $0.viser($0.bounds.insetBy(dx: 4, dy: 4), cle: "essai", rayon: 14, glisse: false) }
        Verification.attendre(0.4)
        print("planche de comparaison : app \(NSApp.isActive ? "active" : "inactive"), clavier \(f.isKeyWindow ? "oui" : "non")")
        Verification.photographier("40-comparaison-clair")
        NSApp.appearance = NSAppearance(named: .darkAqua)
        Verification.attendre(2)
        Verification.photographier("40-comparaison-sombre")
        NSApp.appearance = nil
        f.orderOut(nil)
        Verification.attendre(0.4)
    }

    private static func actif(_ vue: some View, largeur: CGFloat? = nil) -> NSView {
        let h = NSHostingView(rootView: AnyView(vue.environment(\.appearsActive, true).tint(Color(nsColor: Theme.accent))))
        let taille = h.fittingSize
        h.setFrameSize(NSSize(width: largeur ?? taille.width, height: taille.height))
        return h
    }

    private static func lignes() -> [(nom: String, vues: [NSView?])] {
        let cadre = NSRect(x: 0, y: 0, width: 210, height: 32), place = NSRect(x: 0, y: 0, width: 210, height: 50)
        let choix = SegmentsMac(["Partout", "Ce bureau"], choisi: 0, description: "Essai") { _ in }
        let lentille = Lentille(frame: place)
        var lignes: [(nom: String, vues: [NSView?])] = []
        lignes.append((nom: "Interrupteur", vues: [
            Interrupteur(true, description: "Essai") { _ in },
            InterrupteurMac(true, description: "Essai") { _ in },
            actif(Toggle("Essai", isOn: .constant(true)).toggleStyle(.switch).labelsHidden()),
        ]))
        lignes.append((nom: "Curseur", vues: [
            CurseurPanneau(frame: cadre, valeur: 60, description: "Essai") { _ in },
            CurseurMac(frame: cadre, valeur: 60, description: "Essai") { _ in },
            actif(Slider(value: .constant(0.6)).frame(width: 200), largeur: 210),
        ]))
        lignes.append((nom: "Choix", vues: [
            SegmentsVerre(["Partout", "Ce bureau"], choisi: 0, largeur: 210, description: "Essai") { _ in },
            choix,
            actif(Picker("Essai", selection: .constant(0)) { Text("Partout").tag(0); Text("Ce bureau").tag(1) }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.large).frame(width: 200), largeur: 210),
        ]))
        lignes.append((nom: "Fermer", vues: [
            BoutonVerre(frame: NSRect(x: 0, y: 0, width: 68, height: 30), variante: .danger, titre: "Fermer", couleur: .white, description: "Essai") {},
            BoutonMac(frame: NSRect(x: 0, y: 0, width: 74, height: 30), titre: "Fermer", destructif: true, description: "Essai") {},
            actif(Button("Fermer", role: .destructive) {}.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large).tint(.red)),
        ]))
        lignes.append((nom: "Sélection", vues: [lentille, rangee(place, active: true), rangee(place, active: false)]))
        lignes.append((nom: "Carte", vues: [Pastille(.carte, rayon: 18, frame: place), cadreMac(place), actif(GroupBox { Color.clear.frame(width: 190, height: 30) })]))
        return lignes
    }

    /// La sélection des listes de macOS, dont l'apparence active se demande directement.
    private static func rangee(_ cadre: NSRect, active: Bool) -> NSView {
        let r = NSTableRowView(frame: cadre)
        r.selectionHighlightStyle = .regular
        r.isSelected = true
        r.isEmphasized = active
        return r
    }
}
#endif
