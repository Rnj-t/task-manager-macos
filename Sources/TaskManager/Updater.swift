import AppKit
import Noyau

/// Cherche les nouvelles versions publiées sur GitHub, les vérifie, puis remplace l'app quand elle ne sert pas.
@MainActor
final class Updater {
    static let partage = Updater(folder: URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Application Support/Task Manager/Mises à jour", isDirectory: true))
    nonisolated static let changement = Notification.Name("local.task-manager.mise-a-jour")

    enum State: Equatable {
        case idle, checking, upToDate
        case ready(String)
        case failed(String)
    }

    private(set) var state = State.idle {
        didSet {
            // Hors du suivi d'un menu ou d'un glissement : les réglages se redessinent.
            RunLoop.main.perform(inModes: [.default]) { NotificationCenter.default.post(name: Self.changement, object: nil) }
        }
    }
    /// Faux tant qu'un redémarrage gênerait : panneau, sélecteur ou réglages ouverts, pause en cours.
    var canRestart: (() -> Bool)?
    var isAutomatic: (() -> Bool)?

    private struct Failure: Error { let message: String }
    private struct Staged {
        let app: URL
        let release: Release
    }

    private var staged: Staged?
    private var isInstalling = false
    private var timer: Timer?
    private var nextCheck = Date().addingTimeInterval(15)
    private let folder: URL
    /// Le script de remplacement y écrit le numéro d'une version qui n'a pas démarré.
    private var refusedFile: URL { folder.appendingPathComponent("refusee") }

    static var version: String { info("CFBundleShortVersionString") ?? "?" }
    static var build: Int { info("CFBundleVersion").flatMap(Int.init) ?? 0 }
    private static func info(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }

    init(folder: URL) { self.folder = folder }

    func start() {
        // Un minuteur de six heures s'arrêterait pendant la veille : comparer l'heure réelle, chaque minute.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 16) { self.tick() }
        // La version précédente ne sert qu'au retour arrière, décidé dans les premières secondes.
        // « precedente » vient des versions 0.9.3 et antérieures, l'autre dossier d'un remplacement coupé (remplacer.sh).
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
            guard !self.isInstalling else { return }
            let site = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(".Task Manager en cours")
            for rest in [self.folder.appendingPathComponent("precedente"), site] { try? FileManager.default.removeItem(at: rest) }
        }
    }

    private func tick() {
        guard isAutomatic?() == true else { return }
        if staged != nil {
            if canRestart?() == true { install() }
        } else if Date() >= nextCheck {
            check()
        }
    }

    func check() {
        guard state != .checking, staged == nil else { return }
        state = .checking
        nextCheck = Date().addingTimeInterval(6 * 3600)
        Task {
            do {
                if let found = try await self.fetch() {
                    self.staged = found
                    self.state = .ready(found.release.version + " (\(found.release.build))")
                    Log.write("mise à jour prête : \(found.release.version) (\(found.release.build))")
                } else {
                    self.state = .upToDate
                    Log.write("mise à jour : aucune nouvelle version")
                }
            } catch {
                let message = (error as? Failure)?.message ?? "Pas de réponse de GitHub. Vérifiez votre connexion."
                self.state = .failed(message)
                // Au réveil, le réseau n'est pas toujours prêt : ne pas attendre six heures.
                if !(error is Failure) { self.nextCheck = Date().addingTimeInterval(15 * 60) }
                Log.write("mise à jour : \(message) \(error is Failure ? "" : error.localizedDescription)")
            }
        }
    }

    // MARK: Téléchargement

    private func fetch() async throws -> Staged? {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let latest = URL(string: "https://api.github.com/repos/Rnj-t/task-manager-macos/releases/latest") else { return nil }
        var request = URLRequest(url: latest)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (answer, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil } // Aucune version publiée.
        guard status == 200 else { throw Failure(message: "GitHub a répondu par une erreur (\(status)).") }
        guard let release = Release(answer: answer) else { throw Failure(message: "La version publiée est illisible.") }
        let refused = (try? String(contentsOf: refusedFile, encoding: .utf8))
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard release.isUseful(current: Self.build, refused: refused) else { return nil }

        let current = Bundle.main.bundleURL
        let files = FileManager.default
        // Une app ouverte depuis Téléchargements tourne parfois dans une copie en lecture seule.
        guard files.isWritableFile(atPath: current.deletingLastPathComponent().path), files.isWritableFile(atPath: current.path) else {
            throw Failure(message: "Version \(release.version) disponible. Placez l’app dans Applications pour qu’elle se mette à jour.")
        }

        let (zip, fileResponse) = try await session.download(from: release.download)
        defer { try? files.removeItem(at: zip) }
        guard (fileResponse as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(message: "Le téléchargement a échoué.") }
        let work = folder.appendingPathComponent("nouvelle", isDirectory: true)
        try? files.removeItem(at: work)
        try files.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return try await Task.detached(priority: .utility) {
            guard try Data(contentsOf: zip).sha256 == release.sha256 else { throw Failure(message: "Le fichier téléchargé est abîmé.") }
            let unzip = Process()
            unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            unzip.arguments = ["-x", "-k", zip.path, work.path]
            try unzip.run()
            unzip.waitUntilExit()
            let app = work.appendingPathComponent("Task Manager.app", isDirectory: true)
            guard unzip.terminationStatus == 0 else { throw Failure(message: "Le fichier téléchargé est illisible.") }
            try Self.verify(app, build: release.build)
            return Staged(app: app, release: release)
        }.value
    }

    /// La signature de cette app, que la nouvelle doit porter aussi.
    private nonisolated static func ownRequirement() throws -> SecRequirement {
        var own: SecCode?
        var ownStatic: SecStaticCode?
        var requirement: SecRequirement?
        guard SecCodeCopySelf([], &own) == errSecSuccess, let own,
              SecCodeCopyStaticCode(own, [], &ownStatic) == errSecSuccess, let ownStatic,
              SecCodeCopyDesignatedRequirement(ownStatic, [], &requirement) == errSecSuccess, let requirement else {
            throw Failure(message: "La signature n’a pas pu être lue.")
        }
        return requirement
    }

    /// La même, en toutes lettres, pour que le script de remplacement la contrôle à son tour.
    private nonisolated static func ownRequirementText() throws -> String {
        var text: CFString?
        guard SecRequirementCopyString(try ownRequirement(), [], &text) == errSecSuccess, let text else {
            throw Failure(message: "La signature n’a pas pu être lue.")
        }
        return text as String
    }

    /// La nouvelle app doit porter la même signature que celle-ci. Une compilation locale, sans certificat, ne se met donc pas à jour.
    private nonisolated static func verify(_ app: URL, build: Int) throws {
        let requirement = try ownRequirement()
        var new: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &new) == errSecSuccess, let new else {
            throw Failure(message: "La signature n’a pas pu être lue.")
        }
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(new, flags, requirement) == errSecSuccess else {
            throw Failure(message: "La nouvelle version n’a pas la même signature que celle-ci. Elle n’a pas été installée.")
        }
        // Une ancienne version, bien signée, ne doit pas passer pour une nouvelle.
        let plist = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        guard info?["CFBundleVersion"] as? String == String(build) else { throw Failure(message: "Le numéro de la nouvelle version est inattendu.") }
    }

    // MARK: Remplacement

    /// Un script prend le relais : il attend la fermeture, remplace l'app, la relance, et remet l'ancienne en cas d'échec.
    func install() {
        guard let staged, !isInstalling else { return }
        do {
            try Self.verify(staged.app, build: staged.release.build)
            guard let script = Bundle.main.url(forResource: "remplacer", withExtension: "sh") else {
                throw Failure(message: "Cette version ne sait pas se remplacer.")
            }
            // Le texte entier est donné à bash : il ne dépend plus d'un fichier, alors que l'app va être déplacée.
            let text = try String(contentsOf: script, encoding: .utf8)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-c", text, "remplacer.sh", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
                                 staged.app.path, folder.path, String(staged.release.build), try Self.ownRequirementText()]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            isInstalling = true
            Log.write("mise à jour vers \(staged.release.version) (\(staged.release.build))")
            NSApp.terminate(nil)
        } catch {
            self.staged = nil
            let message = (error as? Failure)?.message ?? error.localizedDescription
            state = .failed(message)
            Log.write("mise à jour : \(message)")
        }
    }

    #if ESSAIS
    /// Se remplace par une app déjà préparée, comme après un téléchargement. L'app se ferme si le script est lancé.
    static func essayerRemplacement(_ arguments: [String]) {
        guard arguments.count == 3, let release = Release(answer: Data("""
            {"tag_name": "v0-\(arguments[2])", "assets": [{"name": "Task-Manager.zip", "browser_download_url": "https://localhost/essai",
            "digest": "sha256:\(String(repeating: "0", count: 64))"}]}
            """.utf8)) else { return Log.write("essai du remplacement : arguments inattendus") }
        let updater = Updater(folder: URL(fileURLWithPath: arguments[1], isDirectory: true))
        updater.staged = Staged(app: URL(fileURLWithPath: arguments[0], isDirectory: true), release: release)
        updater.install()
    }
    #endif
}
