import AppKit
import Noyau

final class DelegueApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let service = ServiceFenetres()
    private lazy var panneau = Panneau(service: service)
    private lazy var selecteur = Selecteur(service: service)
    private lazy var reglages = Reglages()
    private lazy var accueil = Accueil()
    private let raccourcis = Raccourcis()
    private var element: NSStatusItem?
    private var enPause = false
    private var prises: [ActionClavier] = []
    private var enregistres: [String] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Une seule copie à la fois.
        let moi = NSRunningApplication.current
        let autres = NSRunningApplication.runningApplications(withBundleIdentifier: Identite.identifiant)
        if Bundle.main.bundleIdentifier == Identite.identifiant, autres.contains(where: { $0 != moi }) {
            NSApp.terminate(nil)
            return
        }
        let renouvelees = Autorisations.renouveler()
        panneau.surOuverture = { [weak self] in
            self?.selecteur.fermer()
            self?.accueil.panneauOuvert()
        }
        enregistrerRaccourcis()
        NotificationCenter.default.addObserver(self, selector: #selector(enregistrerRaccourcis), name: Preferences.changement, object: nil)
        installerMenu()
        panneau.installer()
        if !Accueil.dejaVu { accueil.ouvrir() } else if renouvelees { accueil.ouvrir(etape: 1, renouvellement: true) }
        let maj = Updater.partage
        maj.isAutomatic = { Preferences.partagees.majAuto }
        // La pause n'est pas enregistrée : un redémarrage la lèverait.
        maj.canRestart = { [weak self] in
            guard let self else { return false }
            return !enPause && !panneau.estOuvert && !selecteur.estOuvert && reglages.cadre == nil && accueil.cadre == nil && NSApp.modalWindow == nil
        }
        maj.start()
    }

    @objc private func enregistrerRaccourcis() {
        let voulus = ActionClavier.allCases.map(\.combinaison.texte) + [String(enPause)]
        guard voulus != enregistres else { return }
        enregistres = voulus
        raccourcis.toutRetirer()
        prises = []
        guard !enPause else { return }
        for action in ActionClavier.allCases {
            let libre: Bool
            switch action {
            case .selecteur: libre = raccourcis.ajouter(action.combinaison) { [weak self] in self?.ouvrirSelecteur(maintenu: true) }
            case .panneau: libre = raccourcis.ajouter(action.combinaison) { [weak self] in self?.panneau.basculer() }
            case .gauche: libre = raccourcis.ajouter(action.combinaison) { [weak self] in self?.panneau.rangerActive(.gauche) }
            case .droite: libre = raccourcis.ajouter(action.combinaison) { [weak self] in self?.panneau.rangerActive(.droite) }
            case .remplir: libre = raccourcis.ajouter(action.combinaison) { [weak self] in self?.panneau.rangerActive(.remplir) }
            case .aller:
                libre = Raccourcis.chiffres.enumerated().map { i, touche in
                    raccourcis.ajouter(Combinaison(touche, action.combinaison.modificateurs)) { [weak self] in self?.panneau.aller(auNumero: i + 1) }
                }.allSatisfy { $0 }
            }
            if !libre { prises.append(action) }
        }
    }

    private func ouvrirSelecteur(maintenu: Bool) {
        panneau.fermer()
        selecteur.ouvrir(maintenu: maintenu)
    }

    private func installerMenu() {
        let element = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        element.button?.image = Icone.barre()
        let menu = NSMenu()
        menu.delegate = self
        element.menu = menu
        self.element = element
    }

    /// Le menu se remplit à l'ouverture : il montre toujours l'état et les raccourcis du moment.
    func menuNeedsUpdate(_ menu: NSMenu) { remplir(menu) }

    func remplir(_ menu: NSMenu) {
        menu.removeAllItems()
        let fenetres = service.fenetresVisibles() + service.fenetresAilleurs()
        let apps = Set(fenetres.map(\.pid)).count
        let entete = NSMenuItem()
        entete.view = EnteteMenu(enPause ? "En pause" : "\(fenetres.count) fenêtre\(fenetres.count > 1 ? "s" : ""), \(apps) app\(apps > 1 ? "s" : "")")
        menu.addItem(entete)
        menu.autoenablesItems = false
        ajouter(menu, "Toutes les fenêtres", #selector(voirToutes), .selecteur, actif: !enPause)
        ajouter(menu, "Afficher le panneau", #selector(voirPanneau), .panneau, actif: !enPause)
        for action in prises {
            menu.addItem(withTitle: "\(action.lisible) est déjà utilisé par une autre app", action: nil, keyEquivalent: "").isEnabled = false
        }
        menu.addItem(.separator())
        ajouter(menu, enPause ? "Reprendre" : "Mettre en pause", #selector(changerPause))
        ajouter(menu, "Réglages…", #selector(ouvrirReglages)).keyEquivalent = ","
        ajouter(menu, "Revoir l’introduction", #selector(revoirAccueil))
        menu.addItem(.separator())
        let quitter = NSMenuItem(title: "Quitter Task Manager", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitter)
    }

    @discardableResult
    private func ajouter(_ menu: NSMenu, _ titre: String, _ action: Selector, _ raccourci: ActionClavier? = nil, actif: Bool = true) -> NSMenuItem {
        let e = NSMenuItem(title: titre, action: action, keyEquivalent: "")
        e.target = self
        e.isEnabled = actif
        if let raccourci { e.badge = NSMenuItemBadge(string: raccourci.lisible) }
        menu.addItem(e)
        return e
    }

    @objc private func changerPause() {
        enPause.toggle()
        element?.button?.appearsDisabled = enPause
        enregistrerRaccourcis()
        panneau.mettreEnPause(enPause)
    }

    @objc private func revoirAccueil() { accueil.ouvrir() }
    @objc private func voirToutes() { ouvrirSelecteur(maintenu: false) }
    @objc private func voirPanneau() { panneau.ouvrir(auClavier: true) }
    @objc private func ouvrirReglages() { reglages.ouvrir() }

    /// Rouvrir l'app depuis le Finder montre les réglages, seul moyen d'y accéder si l'icône est masquée.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reglages.ouvrir()
        return false
    }
}

/// Haut du menu : icône, nom et nombre de fenêtres.
final class EnteteMenu: VueRetournee {
    init(_ etat: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 284, height: 52))
        autoresizingMask = .width
        let icone = NSImageView(frame: NSRect(x: 14, y: 9, width: 34, height: 34))
        icone.image = Icone.image(34)
        let nom = texte(Identite.nom, taille: 14, graisse: .semibold)
        nom.frame = NSRect(x: 59, y: 9, width: 210, height: 18)
        let detail = texte(etat, taille: 12, couleur: Theme.encreDouce)
        detail.frame = NSRect(x: 59, y: 27, width: 210, height: 16)
        for v in [icone, nom, detail] as [NSView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { nil }
}
