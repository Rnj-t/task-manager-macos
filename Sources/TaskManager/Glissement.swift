import AppKit
import Noyau
import QuartzCore

/// Appelle `pas` à chaque rafraîchissement de l'écran, puis s'arrête complètement quand il répond `true`.
final class Cadence: NSObject {
    private var lien: CADisplayLink?
    private var avant: CFTimeInterval = 0
    private var pas: (Double) -> Bool = { _ in true }

    var enCours: Bool { lien != nil }

    func lancer(sur ecran: NSScreen, _ pas: @escaping (Double) -> Bool) {
        self.pas = pas
        guard lien == nil else { return }
        avant = 0
        let lien = ecran.displayLink(target: self, selector: #selector(avancer))
        lien.add(to: .main, forMode: .common)
        self.lien = lien
    }

    func arreter() {
        lien?.invalidate()
        lien = nil
        pas = { _ in true }
    }

    @objc private func avancer() {
        let maintenant = CACurrentMediaTime()
        // Le mouvement commence à la première image, et reprend au lieu de sauter après un arrêt imprévu.
        let ecoule = avant == 0 ? 1.0 / 120 : min(maintenant - avant, 0.05)
        avant = maintenant
        if pas(ecoule) { arreter() }
    }
}

/// Mène une valeur jusqu'à une autre avec un ressort.
final class Glissement {
    private let cadence = Cadence()
    private var ressort = Ressort(0)

    var enCours: Bool { cadence.enCours }

    /// Sans `reglage`, l'arrivée est immédiate. `elan` : garde la vitesse du mouvement interrompu.
    func lancer(de depart: CGFloat, a arrivee: CGFloat, reglage: ReglageRessort?, elan: Bool = false, ecran: NSScreen?,
                appliquer: @escaping (CGFloat) -> Void, fin: @escaping () -> Void = {}) {
        let vitesse = elan && enCours ? ressort.vitesse : 0
        arreter()
        guard let reglage, abs(arrivee - depart) > 0.5, let ecran = ecran ?? NSScreen.main else {
            appliquer(arrivee)
            fin()
            return
        }
        ressort = Ressort(Double(depart))
        ressort.cible = Double(arrivee)
        ressort.vitesse = vitesse
        let tolerance = Double(abs(arrivee - depart)) / 1000
        cadence.lancer(sur: ecran) { [weak self] ecoule in
            guard let self else { return true }
            self.ressort.avancer(ecoule, reglage)
            guard self.ressort.estArrive(a: tolerance) else {
                appliquer(CGFloat(self.ressort.valeur))
                return false
            }
            // `fin` peut lancer un autre mouvement : celui-ci doit déjà être terminé.
            self.arreter()
            appliquer(arrivee)
            fin()
            return !self.enCours
        }
    }

    func arreter() { cadence.arreter() }
}

/// Un trajet joué par Core Animation : il reste régulier même quand l'app est occupée.
/// Les vues sont déjà à l'arrivée ; seul leur affichage part de plus loin.
final class GlissementSysteme {
    /// Ce qui change en route : une propriété d'une couche, selon la position.
    struct Piste {
        var couche: CALayer?
        var cle: String
        var valeur: (CGFloat) -> CGFloat
    }

    private var trajet: Trajet?
    private var debut: CFTimeInterval = 0
    private var pistes: [Piste] = []
    private var tour = 0

    var enCours: Bool { trajet != nil }
    /// Position et vitesse affichées en ce moment.
    var etat: (valeur: Double, vitesse: Double)? { trajet?.etat(a: CACurrentMediaTime() - debut) }

    func lancer(_ trajet: Trajet, _ pistes: [Piste], fin: @escaping () -> Void) {
        arreter()
        let courant = tour
        self.trajet = trajet
        self.pistes = pistes
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, courant == self.tour else { return }
            self.arreter()
            fin()
        }
        for piste in pistes {
            let a = CAKeyframeAnimation(keyPath: piste.cle)
            a.values = trajet.valeurs.map { piste.valeur(CGFloat($0)) }
            a.duration = trajet.duree
            a.calculationMode = .linear
            piste.couche?.add(a, forKey: "glissement-" + piste.cle)
        }
        CATransaction.commit()
        // Envoyé tout de suite : le départ n'attend pas la fin du travail en cours.
        CATransaction.flush()
        debut = CACurrentMediaTime()
    }

    func arreter() {
        tour += 1
        trajet = nil
        for piste in pistes { piste.couche?.removeAnimation(forKey: "glissement-" + piste.cle) }
        pistes = []
    }
}
