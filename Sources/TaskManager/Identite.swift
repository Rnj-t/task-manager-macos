import Foundation

enum Identite {
    /// Ne jamais changer : macOS rattache les autorisations à cet identifiant.
    static let identifiant = "local.task-manager"
    static let nom = "Task Manager"

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "développement"
    }
}
