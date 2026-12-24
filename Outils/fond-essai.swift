// Dessine le paysage du design et le met en fond d'écran. Réservé aux captures de test.
import AppKit

func c(_ v: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
let image = NSImage(size: NSSize(width: 1440, height: 900), flipped: true) { zone in
    c(0x9CC9EC).setFill(); zone.fill()
    c(0xBBDCF1).setFill(); NSRect(x: 0, y: 210, width: 1440, height: 260).fill()
    c(0xFFF3D6).setFill(); NSBezierPath(ovalIn: NSRect(x: 1038, y: 208, width: 184, height: 184)).fill()
    for (y, couleur) in [(400.0, 0x7FB2D6), (510.0, 0x5593C0), (630.0, 0x3477A6), (755.0, 0x1D5A88)] as [(CGFloat, UInt32)] {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 0, y: y))
        p.curve(to: NSPoint(x: 720, y: y + 20), controlPoint1: NSPoint(x: 240, y: y - 90), controlPoint2: NSPoint(x: 460, y: y + 40))
        p.curve(to: NSPoint(x: 1440, y: y), controlPoint1: NSPoint(x: 980, y: y - 40), controlPoint2: NSPoint(x: 1240, y: y - 60))
        p.line(to: NSPoint(x: 1440, y: 900)); p.line(to: NSPoint(x: 0, y: 900)); p.close()
        c(couleur).setFill(); p.fill()
    }
    return true
}
let fichier = URL(fileURLWithPath: CommandLine.arguments[1])
let bits = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bits.representation(using: .png, properties: [:])!.write(to: fichier)
for ecran in NSScreen.screens { try NSWorkspace.shared.setDesktopImageURL(fichier, for: ecran, options: [:]) }
RunLoop.main.run(until: Date().addingTimeInterval(2))
