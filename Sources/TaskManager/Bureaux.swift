import AppKit
import CoreGraphics

/// Sait sur quel bureau se trouve chaque fenêtre. macOS n'offre rien de public pour cela :
/// ces fonctions privées sont cherchées à l'exécution, et leur absence retire seulement les autres bureaux de la liste.
enum Bureaux {
    private typealias Connexion = @convention(c) () -> Int32
    private typealias EspacesDeFenetres = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias EspacesGeres = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let bibliotheque = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    private static func fonction<T>(_ noms: [String], _ type: T.Type) -> T? {
        for nom in noms { if let p = dlsym(bibliotheque, nom) { return unsafeBitCast(p, to: type) } }
        return nil
    }

    private static let connexion = fonction(["SLSMainConnectionID", "CGSMainConnectionID"], Connexion.self)
    private static let espacesDeFenetres = fonction(["SLSCopySpacesForWindows", "CGSCopySpacesForWindows"], EspacesDeFenetres.self)
    private static let espacesGeres = fonction(["SLSCopyManagedDisplaySpaces", "CGSCopyManagedDisplaySpaces"], EspacesGeres.self)

    struct Plan {
        /// Nom de chaque bureau, « Bureau 1 » ou « Plein écran ».
        var noms: [UInt64: String] = [:]
        var actifs: Set<UInt64> = []
    }

    static func plan() -> Plan {
        var plan = Plan()
        guard let connexion, let espacesGeres,
              let ecrans = espacesGeres(connexion())?.takeRetainedValue() as? [[String: Any]] else { return plan }
        var numero = 0
        for ecran in ecrans {
            if let actuel = ecran["Current Space"] as? [String: Any], let id = (actuel["id64"] as? NSNumber)?.uint64Value {
                plan.actifs.insert(id)
            }
            for espace in ecran["Spaces"] as? [[String: Any]] ?? [] {
                guard let id = (espace["id64"] as? NSNumber)?.uint64Value else { continue }
                if (espace["type"] as? NSNumber)?.intValue == 0 {
                    numero += 1
                    plan.noms[id] = "Bureau \(numero)"
                } else {
                    plan.noms[id] = "Plein écran"
                }
            }
        }
        return plan
    }

    static func espace(de fenetre: UInt32) -> UInt64? {
        guard let connexion, let espacesDeFenetres else { return nil }
        let liste = [NSNumber(value: fenetre)] as CFArray
        // 7 : tous les bureaux, visibles ou non.
        let espaces = espacesDeFenetres(connexion(), 7, liste)?.takeRetainedValue() as? [NSNumber]
        return espaces?.first?.uint64Value
    }

    /// Stage Manager range ses vignettes au bord gauche.
    static var stageManager: Bool {
        UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "GloballyEnabled") ?? false
    }
}
