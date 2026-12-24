import AppKit
import ApplicationServices

enum Autorisations {
    // macOS 27.3 : options absentes des SDK plus anciens, d'où les noms écrits en clair.
    private static let cleCible = "AXTrustedCheckOptionTargetBundleIdentifier"
    private static let toutesLesApps = "*"

    static var accesComplet: Bool { verifier(cible: toutesLesApps, demander: false) }

    static func peutControler(_ identifiantApp: String) -> Bool {
        verifier(cible: identifiantApp, demander: false)
    }

    /// Affiche la demande de macOS pour cette app. La réponse arrive plus tard.
    static func demander(pour identifiantApp: String) {
        _ = verifier(cible: identifiantApp, demander: true)
    }

    /// Depuis macOS 27.3, l'accès se donne app par app.
    static var parApp: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
    }

    static var cheminReglages: String {
        "Réglages Système › Confidentialité et sécurité › " + (parApp ? "Ignorer les protections du système et des apps" : "Accessibilité")
    }

    /// Apps ouvertes que l'on peut gérer, avec leur autorisation.
    static func appsOuvertes() -> [(app: NSRunningApplication, identifiant: String, autorisee: Bool)] {
        var vues = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in app.bundleIdentifier.map { (app, $0) } }
            .filter { vues.insert($0.1).inserted }
            .sorted { ($0.0.localizedName ?? "").localizedCaseInsensitiveCompare($1.0.localizedName ?? "") == .orderedAscending }
            .map { (app: $0.0, identifiant: $0.1, autorisee: peutControler($0.1)) }
    }

    private static func verifier(cible: String, demander: Bool) -> Bool {
        let options: [String: Any] = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: demander,
            cleCible: cible,
        ]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static func ouvrirReglagesSysteme() {
        let adresse = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: adresse) { NSWorkspace.shared.open(url) }
    }
}
