import AppKit

/// L'icône du design, dessinée par le code pour les fenêtres de l'app.
/// Le Finder prend la sienne dans Ressources/Assets.car, fait à partir de Ressources/Icone.icon.
enum Icone {
    enum Style {
        case clair, sombre, teinte

        /// Style d'icônes choisi dans Réglages Système › Apparence.
        static var actuel: Style {
            let choix = UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme") ?? ""
            if choix.hasPrefix("Tinted") || choix.hasPrefix("Clear") { return .teinte }
            if choix.hasSuffix("Dark") { return .sombre }
            guard choix.hasSuffix("Automatic") else { return .clair }
            return NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .sombre : .clair
        }

        /// Dégradé, puis couleur de la page et de ses traits.
        var couleurs: (degrade: [(NSColor, CGFloat)], page: NSColor, trait: NSColor) {
            func c(_ code: String) -> NSColor { NSColor(code: code) }
            return switch self {
            case .clair: ([(c("58A6FA"), 0), (c("1668D9"), 0.52), (c("0D479E"), 1)], .white, c("1668D9"))
            case .sombre: ([(c("2B4A78"), 0), (c("13294A"), 0.55), (c("0A172C"), 1)], c("D8E6FA"), c("1D4D91"))
            case .teinte: ([(c("868E9B"), 0), (c("555D6A"), 0.55), (c("373D47"), 1)], c("F1F3F6"), c("4A515D"))
            }
        }
    }

    /// Sans `style`, l'image suit celui de macOS.
    static func image(_ cote: CGFloat, style: Style? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: cote, height: cote), flipped: true) { zone in
            dessiner(zone, style ?? .actuel)
            return true
        }
        image.cacheMode = .never
        return image
    }

    /// Petite forme de la barre des menus : la réglette et une fenêtre.
    static func barre() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            NSBezierPath(roundedRect: NSRect(x: 1.6, y: 3, width: 3.2, height: 12), xRadius: 1.6, yRadius: 1.6).fill()
            let fenetre = NSBezierPath(roundedRect: NSRect(x: 7.4, y: 3.8, width: 9, height: 10.4), xRadius: 2.8, yRadius: 2.8)
            fenetre.lineWidth = 1.6
            fenetre.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = Identite.nom
        return image
    }

    private static func dessiner(_ zone: NSRect, _ style: Style) {
        let (degrade, page, trait) = style.couleurs
        let k = zone.width / 100
        func rect(_ x: CGFloat, _ y: CGFloat, _ l: CGFloat, _ h: CGFloat, _ r: CGFloat, _ couleur: NSColor) -> NSBezierPath {
            let p = NSBezierPath(roundedRect: NSRect(x: x * k, y: y * k, width: l * k, height: h * k), xRadius: r * k, yRadius: r * k)
            couleur.setFill()
            p.fill()
            return p
        }
        let forme = NSBezierPath(roundedRect: zone, xRadius: zone.width * 0.225, yRadius: zone.width * 0.225)
        NSGradient(colorsAndLocations: degrade[0], degrade[1], degrade[2])?
            .draw(in: forme, angle: 75)
        NSGraphicsContext.saveGraphicsState()
        forme.addClip()
        NSColor(white: 1, alpha: 0.45).setStroke()
        forme.lineWidth = max(zone.width * 0.012, 0.5)
        forme.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let blanc = NSColor.white
        guard zone.width >= 40 else {
            _ = rect(15, 20, 16, 60, 8, blanc.withAlphaComponent(0.72))
            _ = rect(40, 20, 46, 60, 11, page)
            return
        }
        _ = rect(48, 20, 38, 34, 8, blanc.withAlphaComponent(0.34))
        _ = rect(39, 33, 47, 47, 9.5, page)
        _ = rect(47, 42, 20, 4.5, 2.25, trait)
        _ = rect(47, 52, 31, 3.5, 1.75, trait.withAlphaComponent(0.28))
        _ = rect(47, 60, 31, 3.5, 1.75, trait.withAlphaComponent(0.28))
        _ = rect(47, 68, 19, 3.5, 1.75, trait.withAlphaComponent(0.28))
        let reglette = rect(13.5, 20, 17, 60, 8.5, blanc.withAlphaComponent(0.26))
        blanc.withAlphaComponent(0.8).setStroke()
        reglette.lineWidth = 1.2 * k
        reglette.stroke()
        _ = rect(17.5, 28, 9, 9, 3, blanc.withAlphaComponent(0.62))
        _ = rect(17.5, 45.5, 9, 9, 3, blanc)
        _ = rect(17.5, 63, 9, 9, 3, blanc.withAlphaComponent(0.62))
    }

    /// Écrit les tailles attendues par `iconutil`. Une marge entoure l'icône, comme pour les autres apps du Dock.
    static func ecrire(dans dossier: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            for base in [16, 32, 128, 256, 512] {
                for echelle in [1, 2] {
                    let pixels = base * echelle
                    guard let bits = NSBitmapImageRep(
                        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
                    ) else { return false }
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bits)
                    let c = CGFloat(pixels), marge = (c * 0.0977).rounded()
                    image(c - 2 * marge, style: .clair).draw(in: NSRect(x: marge, y: marge, width: c - 2 * marge, height: c - 2 * marge))
                    NSGraphicsContext.restoreGraphicsState()
                    guard let png = bits.representation(using: .png, properties: [:]) else { return false }
                    try png.write(to: dossier.appendingPathComponent("icon_\(base)x\(base)\(echelle == 2 ? "@2x" : "").png"))
                }
            }
            return true
        } catch {
            print("Icône : \(error.localizedDescription)")
            return false
        }
    }
}
