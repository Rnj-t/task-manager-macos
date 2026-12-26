import AppKit

#if ESSAIS
// Chaque ligne du journal des essais porte ainsi sa vraie heure, au lieu d'arriver en bloc à la fin.
setvbuf(stdout, nil, _IOLBF, 0)
#endif

// Options réservées aux scripts. Les essais ne sont compilés que dans l'app d'essai, jamais dans l'app publiée.
switch CommandLine.arguments.dropFirst().first {
case "--retirer-ouverture":
    exit(OuvertureAuDemarrage.regler(false) == nil ? 0 : 1)
case "--icone":
    exit(Icone.ecrire(dans: URL(fileURLWithPath: CommandLine.arguments.last ?? "")) ? 0 : 1)
#if ESSAIS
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
case "--essayer-remplacement":
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    DispatchQueue.main.async {
        MainActor.assumeIsolated { Updater.essayerRemplacement(Array(CommandLine.arguments.dropFirst(2))) }
        // L'app aurait dû se fermer.
        exit(1)
    }
    app.run()
#endif
default:
    let app = NSApplication.shared
    let delegue = DelegueApp()
    app.delegate = delegue
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegue) { app.run() }
}
