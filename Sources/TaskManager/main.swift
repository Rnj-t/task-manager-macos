import AppKit

// Options réservées aux scripts d'installation et aux vérifications.
switch CommandLine.arguments.dropFirst().first {
case "--retirer-ouverture":
    exit(OuvertureAuDemarrage.regler(false) == nil ? 0 : 1)
case "--icone":
    exit(Icone.ecrire(dans: URL(fileURLWithPath: CommandLine.arguments.last ?? "")) ? 0 : 1)
case "--verifier":
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    exit(Verification.lancer() ? 0 : 1)
case "--verifier-actions":
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    exit(VerificationActions.lancer() ? 0 : 1)
case "--verifier-ecrans":
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    exit(VerificationEcrans.lancer() ? 0 : 1)
default:
    let app = NSApplication.shared
    let delegue = DelegueApp()
    app.delegate = delegue
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegue) { app.run() }
}
