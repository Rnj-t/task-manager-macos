import AppKit

enum Desinstallation {
    /// Le script inclus dans l'app fait tout le travail, pour que le bouton et la commande soient identiques.
    static func lancer() -> String? {
        guard let script = Bundle.main.url(forResource: "desinstaller", withExtension: "sh") else {
            return "Le script de désinstallation est introuvable."
        }
        // Copie hors de l'app, qui va être déplacée pendant l'exécution.
        let copie = FileManager.default.temporaryDirectory.appendingPathComponent("task-manager-\(UUID().uuidString).sh")
        do {
            try FileManager.default.copyItem(at: script, to: copie)
            let processus = Process()
            processus.executableURL = URL(fileURLWithPath: "/bin/bash")
            processus.arguments = [copie.path, "--oui", "--app", Bundle.main.bundlePath, "--effacer-script"]
            try processus.run()
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
