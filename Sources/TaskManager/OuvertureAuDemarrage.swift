import ServiceManagement

enum OuvertureAuDemarrage {
    static var active: Bool { SMAppService.mainApp.status == .enabled }

    /// Renvoie un message d'erreur, ou nil si tout va bien.
    static func regler(_ activer: Bool) -> String? {
        do {
            if activer {
                try SMAppService.mainApp.register()
            } else if SMAppService.mainApp.status != .notRegistered, SMAppService.mainApp.status != .notFound {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
