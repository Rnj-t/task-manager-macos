import AppKit
import ApplicationServices
import Noyau

/// Lit les fenêtres ouvertes et bascule vers l'une d'elles.
/// Les appels aux autres apps passent par des files à part : une app bloquée ne fige pas la liste.
final class ServiceFenetres {
    private let lecture = DispatchQueue(label: "local.task-manager.lecture", qos: .userInitiated)
    /// Une file par app pour agir : la lecture ou une autre app bloquée ne retardent pas la bascule.
    private var files: [pid_t: DispatchQueue] = [:]
    /// Surfaces d'apps masquées qui ne sont pas des fenêtres à montrer, d'après ces apps.
    private var ecartees: [UInt32: pid_t] = [:]
    private static let delaiMaximal: Float = 0.25
    /// Fermetures demandées il y a moins d'une seconde.
    private var fermetures: Set<String> = []

    // MARK: Liste

    /// Fenêtres du bureau actif, de la plus récente à la plus ancienne.
    func fenetresVisibles() -> [Fenetre] {
        let moi = ProcessInfo.processInfo.processIdentifier
        let ignorees = Preferences.partagees.appsIgnorees
        return Self.lire([.optionOnScreenOnly, .excludeDesktopElements]).filter { f in
            guard f.pid != moi else { return false }
            return ignorees.isEmpty || !Self.estIgnoree(f.pid, ignorees)
        }
    }

    /// Fenêtres des autres bureaux, y compris les apps en plein écran, puis celles des apps masquées.
    func fenetresAilleurs() -> [Fenetre] {
        let plan = Bureaux.plan()
        var masquees: [pid_t: Bool] = [:]
        func estMasquee(_ pid: pid_t) -> Bool {
            if let connue = masquees[pid] { return connue }
            let oui = NSRunningApplication(processIdentifier: pid)?.isHidden ?? false
            masquees[pid] = oui
            return oui
        }
        ecartees = ecartees.filter { estMasquee($0.value) }
        let moi = ProcessInfo.processInfo.processIdentifier
        let ignorees = Preferences.partagees.appsIgnorees
        let toutes = Self.lire([.optionAll, .excludeDesktopElements], horsEcran: true).compactMap { f -> Fenetre? in
            guard f.pid != moi, !Self.estIgnoree(f.pid, ignorees), let id = f.identifiant, ecartees[id] == nil else { return nil }
            let espace = Bureaux.espace(de: id)
            var f = f
            f.masquee = estMasquee(f.pid)
            if plan.noms.count > 1, let espace, !plan.actifs.contains(espace), let nom = plan.noms[espace] {
                f.lieu = nom
                f.autreBureau = true
                return f
            }
            // Une app masquée garde aussi des surfaces invisibles, sans titre ni bureau.
            return f.masquee && (espace != nil || !(f.titre ?? "").isEmpty) ? f : nil
        }
        return toutes.filter { !$0.masquee } + toutes.filter(\.masquee)
    }

    /// Identifiants de toutes les fenêtres ouvertes, autres bureaux compris.
    func identifiantsExistants() -> Set<UInt32> {
        Set(Self.lire([.optionAll, .excludeDesktopElements]).compactMap(\.identifiant))
    }

    private static func estIgnoree(_ pid: pid_t, _ ignorees: Set<String>) -> Bool {
        NSRunningApplication(processIdentifier: pid)?.bundleIdentifier.map(ignorees.contains) ?? false
    }

    private static func lire(_ options: CGWindowListOption, horsEcran: Bool = false) -> [Fenetre] {
        guard let brutes = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return brutes.compactMap { infos in
            guard let numero = (infos[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let pid = (infos[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let dictionnaire = infos[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dictionnaire as CFDictionary)
            else { return nil }
            if horsEcran, (infos[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue == true { return nil }
            let cadre = Cadre(rect)
            let couche = (infos[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let opacite = (infos[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            guard Tri.estUneVraieFenetre(couche: couche, opacite: opacite, cadre: cadre),
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited
            else { return nil }
            return Fenetre(
                identifiant: numero,
                pid: pid,
                app: app.localizedName ?? infos[kCGWindowOwnerName as String] as? String ?? "App",
                titre: infos[kCGWindowName as String] as? String,
                cadre: cadre
            )
        }
    }

    // MARK: Titres et fenêtres réduites

    /// Complète la liste avec ce que les apps autorisées indiquent elles-mêmes.
    func completer(_ fenetres: [Fenetre], ensuite: @escaping ([Fenetre]) -> Void) {
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular, let identifiant = app.bundleIdentifier,
                  !Preferences.partagees.appsIgnorees.contains(identifiant) else { return false }
            return Autorisations.peutControler(identifiant)
        }.map { (pid: $0.processIdentifier, nom: $0.localizedName ?? "App") }

        lecture.async {
            var resultat = fenetres
            var ecartees: [UInt32: pid_t] = [:]
            var reduites: [Fenetre] = []
            for app in apps {
                guard let elements = Self.fenetresAX(app.pid) else { continue }
                let candidates = elements.map(Self.candidate)
                for i in resultat.indices where resultat[i].pid == app.pid && (resultat[i].titre ?? "").isEmpty {
                    if let j = Correspondance.trouver(resultat[i], parmi: candidates) {
                        resultat[i].titre = candidates[j].titre
                    }
                }
                let sorties = zip(elements, candidates).filter { !Self.estReduite($0.0) }.map(\.1)
                // Une app ne donne que ses fenêtres du bureau affiché : on ne juge pas celles des autres bureaux.
                for f in resultat where f.pid == app.pid && f.masquee && !f.autreBureau {
                    if let id = f.identifiant, Correspondance.trouver(f, parmi: sorties) == nil { ecartees[id] = f.pid }
                }
                for (element, candidate) in zip(elements, candidates) where Self.estReduite(element) {
                    var reduite = Fenetre(
                        identifiant: nil, pid: app.pid, app: app.nom, titre: candidate.titre,
                        cadre: candidate.cadre ?? Cadre(x: 0, y: 0, largeur: 0, hauteur: 0), reduite: true
                    )
                    reduite.reference = candidate.identifiant
                    reduites.append(reduite)
                }
            }
            resultat.removeAll { $0.identifiant.map { ecartees[$0] != nil } ?? false }
            DispatchQueue.main.async {
                self.ecartees.merge(ecartees) { $1 }
                ensuite(resultat + Fenetre.distinguer(reduites))
            }
        }
    }

    // MARK: Bascule

    /// À appeler sur le fil principal.
    private func file(_ pid: pid_t) -> DispatchQueue {
        if let file = files[pid] { return file }
        files = files.filter { NSRunningApplication(processIdentifier: $0.key) != nil }
        let file = DispatchQueue(label: "local.task-manager.app.\(pid)", qos: .userInitiated)
        files[pid] = file
        return file
    }

    /// Passe à la fenêtre. Sans autorisation pour cette app, ou en cas de doute, active seulement l'app.
    func basculer(vers fenetre: Fenetre) {
        guard let app = NSRunningApplication(processIdentifier: fenetre.pid) else { return }
        let autorisee = app.bundleIdentifier.map(Autorisations.peutControler) ?? false
        file(fenetre.pid).async {
            let reussi = autorisee && Self.mettreAuPremierPlan(fenetre)
            if !reussi { DispatchQueue.main.async { Self.activer(app) } }
        }
    }

    private static func mettreAuPremierPlan(_ fenetre: Fenetre) -> Bool {
        let elements = (fenetresAX(fenetre.pid) ?? []).filter { estReduite($0) == fenetre.reduite }
        guard let indice = Correspondance.trouver(fenetre, parmi: elements.map(candidate)) else { return false }
        let element = elements[indice]
        if fenetre.masquee { demasquer(fenetre.pid) }
        if fenetre.reduite {
            AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        guard AXUIElementPerformAction(element, kAXRaiseAction as CFString) == .success else { return false }
        let app = AXUIElementCreateApplication(fenetre.pid)
        AXUIElementSetMessagingTimeout(app, delaiMaximal)
        return AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue) == .success
    }

    private static func demasquer(_ pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, delaiMaximal)
        AXUIElementSetAttributeValue(app, kAXHiddenAttribute as CFString, kCFBooleanFalse)
    }

    // MARK: Actions

    enum Action {
        case fermer
        case reduire(Bool)
        case placer(Cadre)
    }

    func peutAgir(sur fenetre: Fenetre) -> Bool {
        NSRunningApplication(processIdentifier: fenetre.pid)?.bundleIdentifier.map(Autorisations.peutControler) ?? false
    }

    /// Agit sur une seule fenêtre. Répond false si l'app n'est pas autorisée ou si la fenêtre n'est pas identifiée sans doute.
    /// Un double clic sur « Fermer » ne compte qu'une fois : la seconde demande reste sans réponse.
    func agir(_ action: Action, sur fenetre: Fenetre, ensuite: @escaping (Bool) -> Void) {
        guard peutAgir(sur: fenetre) else { return ensuite(false) }
        let cle = fenetre.cle
        var ferme = false
        if case .fermer = action {
            guard fermetures.insert(cle).inserted else { return }
            ferme = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.fermetures.remove(cle) }
        }
        let anime = !Preferences.partagees.sansMouvement
        file(fenetre.pid).async {
            let reussi = Self.executer(action, sur: fenetre, anime: anime)
            DispatchQueue.main.async {
                // Après un échec, on peut réessayer tout de suite.
                if ferme, !reussi { self.fermetures.remove(cle) }
                ensuite(reussi)
            }
        }
    }

    private static func executer(_ action: Action, sur fenetre: Fenetre, anime: Bool) -> Bool {
        let elements = (fenetresAX(fenetre.pid) ?? []).filter { estReduite($0) == fenetre.reduite }
        var strict = false
        if case .fermer = action { strict = true }
        guard let indice = Correspondance.trouver(fenetre, parmi: elements.map(candidate), strict: strict) else { return false }
        let element = elements[indice]
        switch action {
        case .fermer:
            guard let bouton = valeur(element, kAXCloseButtonAttribute), CFGetTypeID(bouton) == AXUIElementGetTypeID()
            else { return false }
            return AXUIElementPerformAction(bouton as! AXUIElement, kAXPressAction as CFString) == .success
        case .reduire(let oui):
            return AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, oui ? kCFBooleanTrue : kCFBooleanFalse) == .success
        case .placer(let cadre):
            if fenetre.masquee { demasquer(fenetre.pid) }
            if fenetre.reduite {
                AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            } else if anime, let depart = candidate(element).cadre {
                AXUIElementPerformAction(element, kAXRaiseAction as CFString)
                deplacer(element, de: depart, a: cadre)
            }
            var origine = CGPoint(x: cadre.x, y: cadre.y)
            var taille = CGSize(width: cadre.largeur, height: cadre.hauteur)
            guard let p = AXValueCreate(.cgPoint, &origine), let t = AXValueCreate(.cgSize, &taille) else { return false }
            // La taille d'abord et après : une app peut la limiter tant que la fenêtre touche un bord.
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, t)
            let place = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, p) == .success
            let ajustee = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, t) == .success
            // Une fenêtre de taille fixe est bien rangée dès qu'elle est à sa place.
            return place && (ajustee || !tailleModifiable(element))
        }
    }

    /// Vrai aussi quand l'app ne répond pas : dans le doute, le rangement n'est pas réussi.
    private static func tailleModifiable(_ element: AXUIElement) -> Bool {
        var modifiable = DarwinBoolean(true)
        guard AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &modifiable) == .success else { return true }
        return modifiable.boolValue
    }

    /// Mène la fenêtre à sa place en 280 ms. L'app concernée redessine à chaque étape :
    /// si elle est trop lente, on s'arrête là et la fenêtre va directement à l'arrivée.
    private static func deplacer(_ element: AXUIElement, de a: Cadre, a b: Cadre) {
        let duree = 0.28, pas = 1.0 / 60
        let debut = ProcessInfo.processInfo.systemUptime
        var t = pas / duree
        while t < 1 {
            let k = Courbe.nette.valeur(t)
            var origine = CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k)
            var taille = CGSize(width: a.largeur + (b.largeur - a.largeur) * k, height: a.hauteur + (b.hauteur - a.hauteur) * k)
            guard let p = AXValueCreate(.cgPoint, &origine), let s = AXValueCreate(.cgSize, &taille) else { return }
            let etape = ProcessInfo.processInfo.systemUptime
            guard AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, p) == .success,
                  AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, s) == .success else { return }
            let prise = ProcessInfo.processInfo.systemUptime - etape
            guard prise < 0.05 else { return }
            if prise < pas { Thread.sleep(forTimeInterval: pas - prise) }
            t = (ProcessInfo.processInfo.systemUptime - debut) / duree
        }
    }

    /// Comme un clic dans le Dock : fonctionne sans autorisation.
    private static func activer(_ app: NSRunningApplication) {
        guard let url = app.bundleURL else {
            app.activate()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    // MARK: Lecture d'une app

    /// Nil si l'app ne répond pas.
    private static func fenetresAX(_ pid: pid_t) -> [AXUIElement]? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, delaiMaximal)
        var resultat: CFTypeRef?
        let reponse = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &resultat)
        guard reponse == .success || reponse == .noValue else { return nil }
        let fenetres = resultat as? [AXUIElement] ?? []
        fenetres.forEach { AXUIElementSetMessagingTimeout($0, delaiMaximal) }
        return fenetres
    }

    private static func valeur(_ element: AXUIElement, _ attribut: String) -> CFTypeRef? {
        var resultat: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribut as CFString, &resultat) == .success else { return nil }
        return resultat
    }

    private static func estReduite(_ element: AXUIElement) -> Bool {
        valeur(element, kAXMinimizedAttribute) as? Bool ?? false
    }

    private typealias LireIdentifiant = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    /// Fonction privée de macOS, cherchée à l'exécution comme dans `Bureaux`.
    /// Sans elle, les fenêtres se reconnaissent à leur titre et à leur place.
    private static let lireIdentifiant = dlsym(dlopen(nil, RTLD_LAZY), "_AXUIElementGetWindow")
        .map { unsafeBitCast($0, to: LireIdentifiant.self) }

    private static func identifiant(de element: AXUIElement) -> UInt32? {
        var numero: CGWindowID = 0
        guard let lireIdentifiant, lireIdentifiant(element, &numero) == .success, numero != 0 else { return nil }
        return numero
    }

    /// Identifiants que l'app donne pour ses fenêtres.
    static func identifiantsPourEssai(_ pid: pid_t) -> [UInt32?] { (fenetresAX(pid) ?? []).map(identifiant(de:)) }

    private static func candidate(_ element: AXUIElement) -> Candidate {
        var origine = CGPoint.zero
        var taille = CGSize.zero
        var cadre: Cadre?
        if let p = valeur(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
           let t = valeur(element, kAXSizeAttribute), CFGetTypeID(t) == AXValueGetTypeID(),
           AXValueGetValue(p as! AXValue, .cgPoint, &origine),
           AXValueGetValue(t as! AXValue, .cgSize, &taille) {
            cadre = Cadre(CGRect(origin: origine, size: taille))
        }
        return Candidate(identifiant: identifiant(de: element), titre: valeur(element, kAXTitleAttribute) as? String, cadre: cadre)
    }
}

extension Cadre {
    init(_ rect: CGRect) {
        self.init(x: rect.minX, y: rect.minY, largeur: rect.width, hauteur: rect.height)
    }
}
