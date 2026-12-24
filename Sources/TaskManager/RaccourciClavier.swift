import AppKit
import Carbon.HIToolbox

/// Une combinaison de touches, enregistrable et lisible.
struct Combinaison: Equatable {
    var touche: Int
    var modificateurs: Int

    init(_ touche: Int, _ modificateurs: Int) {
        self.touche = touche
        self.modificateurs = modificateurs
    }

    init?(texte: String) {
        let p = texte.split(separator: ",").compactMap { Int($0) }
        guard p.count == 2 else { return nil }
        self.init(p[0], p[1])
    }

    var texte: String { "\(touche),\(modificateurs)" }

    init(evenement: NSEvent) {
        var m = 0
        let d = evenement.modifierFlags
        if d.contains(.control) { m |= controlKey }
        if d.contains(.option) { m |= optionKey }
        if d.contains(.shift) { m |= shiftKey }
        if d.contains(.command) { m |= cmdKey }
        self.init(Int(evenement.keyCode), m)
    }

    var symbolesModificateurs: String {
        (modificateurs & controlKey != 0 ? "⌃" : "") + (modificateurs & optionKey != 0 ? "⌥" : "")
            + (modificateurs & shiftKey != 0 ? "⇧" : "") + (modificateurs & cmdKey != 0 ? "⌘" : "")
    }

    var lisible: String { symbolesModificateurs + " " + Self.nom(touche) }

    private static let noms: [Int: String] = [
        kVK_Tab: "⇥", kVK_Space: "Espace", kVK_Return: "↩", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑",
        kVK_DownArrow: "↓", kVK_Delete: "⌫", kVK_Escape: "⎋", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
        kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// Nom de la touche sur le clavier réel : « A » reste « A » en AZERTY comme en QWERTY.
    static func nom(_ touche: Int) -> String {
        if let nom = noms[touche] { return nom }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let brut = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let donnees = Unmanaged<CFData>.fromOpaque(brut).takeUnretainedValue() as Data
        var mortes: UInt32 = 0
        var longueur = 0
        var lettres = [UniChar](repeating: 0, count: 4)
        let statut = donnees.withUnsafeBytes { octets -> OSStatus in
            guard let base = octets.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
            return UCKeyTranslate(base, UInt16(touche), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysMask), &mortes, 4, &longueur, &lettres)
        }
        guard statut == noErr, longueur > 0 else { return "?" }
        return String(utf16CodeUnits: lettres, count: longueur).uppercased()
    }
}

/// Raccourcis enregistrés auprès de macOS : l'app n'écoute pas le clavier et n'a besoin d'aucune autorisation.
final class Raccourcis {
    static let chiffres = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]

    private var references: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var prochain: UInt32 = 1
    private var gestionnaire: EventHandlerRef?

    init() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, evenement, contexte in
            guard let contexte, let evenement else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            guard GetEventParameter(evenement, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr else { return OSStatus(eventNotHandledErr) }
            Unmanaged<Raccourcis>.fromOpaque(contexte).takeUnretainedValue().actions[id.id]?()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &gestionnaire)
    }

    deinit {
        toutRetirer()
        if let gestionnaire { RemoveEventHandler(gestionnaire) }
    }

    /// Renvoie false si le raccourci est déjà pris par une autre app.
    @discardableResult
    func ajouter(_ c: Combinaison, action: @escaping () -> Void) -> Bool {
        let id = prochain
        prochain += 1
        var reference: EventHotKeyRef?
        guard RegisterEventHotKey(UInt32(c.touche), UInt32(c.modificateurs), EventHotKeyID(signature: OSType(0x544D_4752), id: id),
                                  GetApplicationEventTarget(), 0, &reference) == noErr, let reference else { return false }
        references[id] = reference
        actions[id] = action
        return true
    }

    func toutRetirer() {
        references.values.forEach { UnregisterEventHotKey($0) }
        references = [:]
        actions = [:]
    }
}

/// Les actions qui ont un raccourci. « aller » désigne une famille : ses modificateurs suivis d'un chiffre.
enum ActionClavier: String, CaseIterable {
    case selecteur, aller, panneau, gauche, droite, remplir

    var nom: String {
        switch self {
        case .selecteur: "Sélecteur de fenêtres"
        case .aller: "Aller à une fenêtre"
        case .panneau: "Afficher le panneau"
        case .gauche: "Ranger à gauche"
        case .droite: "Ranger à droite"
        case .remplir: "Remplir l’écran"
        }
    }

    private var parDefaut: Combinaison {
        let co = controlKey | optionKey
        return switch self {
        case .selecteur: Combinaison(kVK_Tab, optionKey)
        case .aller: Combinaison(kVK_ANSI_1, co)
        case .panneau: Combinaison(kVK_Space, co)
        case .gauche: Combinaison(kVK_LeftArrow, co)
        case .droite: Combinaison(kVK_RightArrow, co)
        case .remplir: Combinaison(kVK_Return, co)
        }
    }

    var combinaison: Combinaison {
        get { UserDefaults.standard.string(forKey: "touche-" + rawValue).flatMap(Combinaison.init(texte:)) ?? parDefaut }
        nonmutating set {
            UserDefaults.standard.set(newValue.texte, forKey: "touche-" + rawValue)
            NotificationCenter.default.post(name: Preferences.changement, object: Preferences.partagees)
        }
    }

    var lisible: String { self == .aller ? combinaison.symbolesModificateurs + " + numéro" : combinaison.lisible }
}
