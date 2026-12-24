import AppKit
import Noyau

/// Montre une fenêtre à sa place sur le bureau, les autres s'effacent en silhouettes.
/// Une fenêtre d'un autre écran apparaît en réduction à côté du panneau, et un contour la désigne là où elle est.
/// Sans enregistrement de l'écran, un cadre désigne seulement son emplacement.
final class ApercuBureau {
    private var fenetre: Flottante?
    private var fond: (ecran: NSScreen, image: NSImage)?
    /// Souligne, sur son écran, la fenêtre montrée en réduction sur celui du panneau.
    private var contour: Flottante?
    private var tour = 0
    private(set) var visible = false

    private static var fondu: Double { Preferences.partagees.sansMouvement ? 0.12 : 0.18 }

    /// `eviter` : zone couverte par le panneau, à laisser libre.
    func montrer(_ cible: Fenetre, toutes: [Fenetre], sur ecran: NSScreen, eviter: NSRect) {
        tour += 1
        let courant = tour
        guard !cible.reduite || Apercus.autorises else { return cacher() }
        if let autre = Ecrans.principal(de: cible), autre != ecran { return montrerAilleurs(cible, de: autre, sur: ecran, eviter: eviter) }
        entourer(nil)
        guard Apercus.autorises, let identifiant = cible.identifiant else {
            afficher(VueApercu(cadre: local(cible.cadre, ecran), titre: cible.libelle, pid: cible.pid, libre: libre(ecran, eviter), lieu: cible.lieu, echelle: Preferences.partagees.echelle(sur: ecran)), ecran)
            return
        }
        Task { @MainActor in
            if self.fond?.ecran != ecran {
                guard let image = await Apercus.bureau(ecran) else { return }
                self.fond = (ecran, image)
            }
            guard let image = await Apercus.grande(identifiant), courant == self.tour, let fond = self.fond else { return }
            var cadre = self.local(cible.cadre, ecran)
            let zone = self.libre(ecran, eviter)
            let taille = ecran.frame.size
            // La fenêtre se décale juste assez pour ne pas passer sous le panneau.
            let x = PlaceApercu.ramener(cadre.minX, taille: cadre.width, ecran: taille.width)
            let aGauche = eviter.midX < ecran.frame.midX
            cadre.origin.x = PlaceApercu.abscisse(x, largeur: cadre.width, panneau: aGauche ? .gauche : .droite,
                                                  limite: aGauche ? zone.minX : zone.maxX, ecran: taille.width)
            cadre.origin.y = PlaceApercu.ramener(cadre.minY, taille: cadre.height, ecran: taille.height)
            let silhouettes = toutes.filter { $0.cle != cible.cle && !$0.reduite && !$0.autreBureau }.map { self.local($0.cadre, ecran) }
            self.afficher(VueApercu(fond: fond.image, silhouettes: silhouettes, cadre: cadre, image: image, lieu: cible.lieu, echelle: Preferences.partagees.echelle(sur: ecran)), ecran)
        }
    }

    private func montrerAilleurs(_ cible: Fenetre, de autre: NSScreen, sur ecran: NSScreen, eviter: NSRect) {
        let courant = tour, k = Preferences.partagees.echelle(sur: ecran)
        let visible = ecran.visibleFrame.offsetBy(dx: -ecran.frame.minX, dy: -ecran.frame.minY)
        let zone = libre(ecran, eviter).intersection(visible.insetBy(dx: 0, dy: 16))
        let panneau: Bord = eviter.midX < ecran.frame.midX ? .gauche : .droite
        let sansBureau = !cible.autreBureau && !cible.reduite
        Task { @MainActor in
            var image: NSImage?
            if let identifiant = cible.identifiant { image = await Apercus.grande(identifiant) }
            guard courant == self.tour, !zone.isEmpty else { return }
            // Sans image, une étiquette avec l'icône et le titre la remplace.
            let taille = image == nil ? NSSize(width: 260, height: 64) * (k / 0.7) : NSSize(width: cible.cadre.largeur, height: cible.cadre.hauteur)
            let c = PlaceApercu.ailleurs(largeur: taille.width, hauteur: taille.height, zone: Cadre(zone), panneau: panneau,
                                         milieu: eviter.midY - ecran.frame.minY, dessous: 46 * k)
            let place = NSRect(x: c.x, y: c.y, width: c.largeur, height: c.hauteur)
            self.afficher(VueApercu(ailleurs: cible, lieu: cible.lieu ?? autre.localizedName, image: image, cadre: place, echelle: k), ecran)
            self.cadre = place.offsetBy(dx: ecran.frame.minX, dy: ecran.frame.minY)
            self.entourer(sansBureau ? cible.cadre.rectAppKit : nil)
        }
    }

    /// Contour fin autour d'une fenêtre, sur son propre écran.
    private func entourer(_ cadre: NSRect?) {
        cadreContour = cadre
        guard let cadre else {
            if let contour { effacer(contour) }
            contour = nil
            return
        }
        let f = contour ?? Self.voile()
        contour = f
        f.setFrame(cadre.insetBy(dx: -3, dy: -3), display: true)
        let couche = f.contentView?.layer
        couche?.cornerRadius = 19
        couche?.borderWidth = 3
        couche?.borderColor = Theme.accent.cgColor
        f.alphaValue = 0
        f.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = Self.fondu; f.animator().alphaValue = 1 }
    }

    private func effacer(_ f: Flottante) {
        NSAnimationContext.runAnimationGroup({
            $0.duration = Self.fondu
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            f.animator().alphaValue = 0
        }, completionHandler: { f.orderOut(nil) })
    }

    /// Fenêtre transparente que la souris traverse.
    private static func voile() -> Flottante {
        let f = Flottante(niveau: NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue - 1))
        f.ignoresMouseEvents = true
        f.peutPrendreLeClavier = false
        let conteneur = NSView()
        conteneur.wantsLayer = true
        f.contentView = conteneur
        return f
    }

    /// Pour les vérifications automatiques : la réduction montrée, et la fenêtre entourée.
    private(set) var cadre: NSRect?
    private(set) var cadreContour: NSRect?

    /// Zone où une fenêtre serait rangée.
    func montrerZone(_ cadre: Cadre, sur ecran: NSScreen) {
        tour += 1
        entourer(nil)
        afficher(VueApercu(zone: local(cadre, ecran)), ecran)
    }

    func cacher() {
        tour += 1
        visible = false
        fond = nil
        cadre = nil
        entourer(nil)
        guard let f = fenetre else { return }
        fenetre = nil
        effacer(f)
    }

    private func local(_ cadre: Cadre, _ ecran: NSScreen) -> NSRect {
        cadre.rectAppKit.offsetBy(dx: -ecran.frame.minX, dy: -ecran.frame.minY)
    }

    private func libre(_ ecran: NSScreen, _ eviter: NSRect) -> NSRect {
        let e = eviter.offsetBy(dx: -ecran.frame.minX, dy: -ecran.frame.minY)
        let l = ecran.frame.width
        return e.midX < l / 2
            ? NSRect(x: e.maxX + 20, y: 0, width: l - e.maxX - 36, height: ecran.frame.height)
            : NSRect(x: 16, y: 0, width: e.minX - 36, height: ecran.frame.height)
    }

    private func afficher(_ vue: VueApercu, _ ecran: NSScreen) {
        let f = fenetre ?? Self.voile()
        fenetre = f
        cadre = nil
        f.setFrame(ecran.frame, display: true)
        guard let conteneur = f.contentView else { return }
        let anciennes = conteneur.subviews
        vue.frame = conteneur.bounds
        vue.alphaValue = 0
        conteneur.addSubview(vue)
        f.orderFrontRegardless()
        visible = true
        NSAnimationContext.runAnimationGroup({
            $0.duration = Self.fondu
            $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
            vue.animator().alphaValue = 1
            // Sous une image du bureau, l'ancienne vue reste pleine : sinon le vrai bureau se verrait un instant.
            if !vue.couvreTout { anciennes.forEach { $0.animator().alphaValue = 0 } }
        }, completionHandler: { anciennes.forEach { $0.removeFromSuperview() } })
    }
}

private final class VueApercu: NSView {
    private(set) var couvreTout = false

    init(fond: NSImage, silhouettes: [NSRect], cadre: NSRect, image: NSImage, lieu: String?, echelle: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        let base = CALayer()
        base.contents = fond
        base.frame = NSRect(origin: .zero, size: fond.size)
        layer?.addSublayer(base)
        for s in silhouettes {
            let c = CALayer()
            c.frame = s
            c.cornerRadius = 18
            c.backgroundColor = NSColor(white: 1, alpha: 0.13).cgColor
            c.borderColor = NSColor(white: 1, alpha: 0.4).cgColor
            c.borderWidth = 1
            layer?.addSublayer(c)
        }
        let devant = CALayer()
        devant.contents = image
        devant.frame = cadre
        devant.shadowOpacity = 0.38
        devant.shadowRadius = 35
        devant.shadowOffset = CGSize(width: 0, height: -26)
        layer?.addSublayer(devant)
        couvreTout = true
        if let lieu { indiquer(lieu, sur: cadre, k: echelle) }
    }

    init(cadre: NSRect, titre: String, pid: pid_t, libre: NSRect, lieu: String?, echelle: CGFloat) {
        super.init(frame: .zero)
        entourer(cadre)
        let visible = cadre.intersection(libre)
        nommer(titre, pid, au: visible.isEmpty ? cadre : visible, k: echelle)
        if let lieu { indiquer(lieu, sur: cadre, k: echelle) }
    }

    /// Une fenêtre d'un autre écran : son image réduite, avec le nom de l'écran dessous.
    init(ailleurs f: Fenetre, lieu: String, image: NSImage?, cadre: NSRect, echelle: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        // Le bureau reste en place, un peu assombri : la réduction ne se confond pas avec une vraie fenêtre.
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.32).cgColor
        if let image {
            let ombre = CALayer(), devant = CALayer()
            for c in [ombre, devant] { c.frame = cadre; c.cornerRadius = 12; layer?.addSublayer(c) }
            ombre.shadowPath = CGPath(roundedRect: CGRect(origin: .zero, size: cadre.size), cornerWidth: 12, cornerHeight: 12, transform: nil)
            ombre.shadowOpacity = 0.45
            ombre.shadowRadius = 28
            ombre.shadowOffset = CGSize(width: 0, height: -16)
            devant.contents = image
            devant.masksToBounds = true
            devant.borderWidth = 1
            devant.borderColor = NSColor(white: 1, alpha: 0.35).cgColor
        } else {
            nommer(f.libelle, f.pid, au: cadre, k: echelle)
        }
        let phrase = f.autreBureau ? lieu : lieu.hasPrefix("Écran ") ? "Sur l’é" + lieu.dropFirst() : "Sur " + lieu
        indiquer(phrase, sur: cadre.offsetBy(dx: 0, dy: -64 * echelle), k: echelle)
    }

    /// L'icône et le titre, quand il n'y a pas d'image.
    private func nommer(_ titre: String, _ pid: pid_t, au centre: NSRect, k echelle: CGFloat) {
        let etiquette = VueRetournee(frame: NSRect(x: 0, y: 0, width: 260, height: 64))
        let icone = NSImageView(frame: NSRect(x: 16, y: 14, width: 36, height: 36))
        icone.image = NSRunningApplication(processIdentifier: pid)?.icon
        icone.imageScaling = .scaleProportionallyUpOrDown
        let champ = texte(titre, taille: 14, graisse: .semibold)
        champ.frame = NSRect(x: 64, y: 23, width: 180, height: 18)
        etiquette.addSubview(icone)
        etiquette.addSubview(champ)
        let verre = Verre(rayon: 24, contenu: etiquette, echelle: echelle)
        let taille = NSSize(width: 260, height: 64) * echelle
        verre.frame = NSRect(x: centre.midX - taille.width / 2, y: centre.midY - taille.height / 2, width: taille.width, height: taille.height)
        addSubview(verre)
    }

    init(zone: NSRect) {
        super.init(frame: .zero)
        entourer(zone)
    }

    required init?(coder: NSCoder) { nil }

    /// Bureau ou écran de la fenêtre, en bas au centre de son aperçu.
    private func indiquer(_ lieu: String, sur cadre: NSRect, k: CGFloat) {
        let champ = texte(lieu, taille: 13 * k, graisse: .semibold, couleur: .white)
        champ.alignment = .center
        let largeur = max(124 * k, ceil(champ.intrinsicContentSize.width) + 32 * k)
        let etiquette = NSView(frame: NSRect(x: (cadre.midX - largeur / 2).rounded(), y: cadre.minY + 18 * k, width: largeur, height: 34 * k))
        etiquette.wantsLayer = true
        // L'image de la fenêtre est une couche ajoutée à la main : l'étiquette doit passer devant.
        etiquette.layer?.zPosition = 10
        etiquette.addSubview(Pastille(.teinte, rayon: 17 * k, frame: etiquette.bounds))
        champ.frame = NSRect(x: 12 * k, y: 9 * k, width: largeur - 24 * k, height: 17 * k)
        etiquette.addSubview(champ)
        addSubview(etiquette)
    }

    private func entourer(_ cadre: NSRect) {
        let c = NSView(frame: cadre)
        c.wantsLayer = true
        c.layer?.cornerRadius = 18
        c.layer?.borderWidth = 3
        c.layer?.borderColor = Theme.accent.cgColor
        c.layer?.backgroundColor = Theme.accent.withAlphaComponent(0.22).cgColor
        addSubview(c)
    }
}
