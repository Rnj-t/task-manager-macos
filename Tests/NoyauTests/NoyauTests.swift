import Foundation
import Testing
@testable import Noyau

private let cadre = Cadre(x: 10, y: 20, largeur: 800, hauteur: 600)

private func fenetre(_ titre: String?, _ c: Cadre = cadre) -> Fenetre {
    Fenetre(identifiant: 1, pid: 1, app: "Notes", titre: titre, cadre: c)
}

@Test func libelleSansTitre() {
    #expect(fenetre(nil).libelle == "Notes")
    #expect(fenetre("").libelle == "Notes")
    #expect(fenetre("Courses").libelle == "Courses")
}

@Test func triDesSurfaces() {
    #expect(Tri.estUneVraieFenetre(couche: 0, opacite: 1, cadre: cadre))
    #expect(!Tri.estUneVraieFenetre(couche: 25, opacite: 1, cadre: cadre))
    #expect(!Tri.estUneVraieFenetre(couche: 0, opacite: 0, cadre: cadre))
    #expect(!Tri.estUneVraieFenetre(couche: 0, opacite: 1, cadre: Cadre(x: 0, y: 0, largeur: 40, hauteur: 600)))
}

@Test func correspondanceParTitreEtCadre() {
    let c = [Candidate(titre: "A", cadre: cadre), Candidate(titre: "B", cadre: cadre)]
    #expect(Correspondance.trouver(fenetre("B"), parmi: c) == 1)
}

@Test func correspondanceSansTitre() {
    let autre = Cadre(x: 400, y: 20, largeur: 300, hauteur: 300)
    let c = [Candidate(titre: "A", cadre: autre), Candidate(titre: "B", cadre: cadre)]
    #expect(Correspondance.trouver(fenetre(nil), parmi: c) == 1)
}

@Test func correspondanceFenetreDeplacee() {
    let autre = Cadre(x: 400, y: 20, largeur: 300, hauteur: 300)
    #expect(Correspondance.trouver(fenetre("A"), parmi: [Candidate(titre: "A", cadre: autre)]) == 0)
}

@Test func correspondanceAmbigueRefusee() {
    let c = [Candidate(titre: "A", cadre: cadre), Candidate(titre: "A", cadre: cadre)]
    #expect(Correspondance.trouver(fenetre("A"), parmi: c) == nil)
    #expect(Correspondance.trouver(fenetre(nil), parmi: c) == nil)
    #expect(Correspondance.trouver(fenetre("A"), parmi: []) == nil)
}

@Test func correspondanceParIdentifiant() {
    let autre = Cadre(x: 400, y: 20, largeur: 300, hauteur: 300)
    let c = [Candidate(identifiant: 2, titre: "A", cadre: cadre), Candidate(identifiant: 1, titre: "B", cadre: autre)]
    #expect(Correspondance.trouver(fenetre("A"), parmi: c) == 1)
    // La fenêtre a disparu : celle qui occupe sa place n'est pas elle.
    #expect(Correspondance.trouver(fenetre("A"), parmi: [c[0]]) == nil)
    #expect(Correspondance.trouver(fenetre(nil), parmi: [c[0]]) == nil)
    // Une app qui ne donne pas d'identifiant reste reconnue autrement.
    #expect(Correspondance.trouver(fenetre("A"), parmi: [c[0], Candidate(titre: "A", cadre: cadre)]) == 1)
}

@Test func correspondanceDUneFenetreReduite() {
    var f = Fenetre(identifiant: nil, pid: 1, app: "Notes", titre: "A", cadre: cadre, reduite: true)
    let c = [Candidate(identifiant: 7, titre: "A", cadre: cadre), Candidate(identifiant: 8, titre: "A", cadre: cadre)]
    #expect(Correspondance.trouver(f, parmi: c) == nil)
    f.reference = 8
    #expect(Correspondance.trouver(f, parmi: c) == 1)
}

@Test func fermetureSansDoute() {
    let c = [Candidate(titre: "Contrat", cadre: cadre)]
    // Un onglet qui change de titre reste la même fenêtre pour y aller, pas pour la fermer.
    #expect(Correspondance.trouver(fenetre("Budget"), parmi: c) == 0)
    #expect(Correspondance.trouver(fenetre("Budget"), parmi: c, strict: true) == nil)
    #expect(Correspondance.trouver(fenetre("Contrat"), parmi: c, strict: true) == 0)
    #expect(Correspondance.trouver(fenetre(nil), parmi: c, strict: true) == 0)
}

@Test func clesUniques() {
    func reduite(_ titre: String?, _ reference: UInt32? = nil) -> Fenetre {
        var f = Fenetre(identifiant: nil, pid: 1, app: "Notes", titre: titre, cadre: cadre, reduite: true)
        f.reference = reference
        return f
    }
    let f = Fenetre.distinguer([reduite("A"), reduite("A"), reduite("B"), reduite(nil), reduite(nil), reduite("A", 7), reduite("A", 8)])
    #expect(Set(f.map(\.cle)).count == f.count)
    // Relire la même liste redonne les mêmes clés.
    #expect(Fenetre.distinguer(f) == f)
    // « r: » désigne une fenêtre récente dans le panneau.
    #expect(f.allSatisfy { !$0.cle.hasPrefix("r:") })
    #expect(fenetre("A").cle == "f1")
}

@Test func numerosStables() {
    var n = Numeros()
    n.mettreAJour(visibles: [10, 20, 30], existantes: [10, 20, 30])
    n.mettreAJour(visibles: [30, 10], existantes: [10, 30])
    #expect(n.numero(de: 10) == 1)
    #expect(n.numero(de: 20) == nil)
    #expect(n.numero(de: 30) == 3)
    n.mettreAJour(visibles: [40, 30, 10], existantes: [10, 30, 40])
    #expect(n.numero(de: 40) == 2)
}

@Test func numeroGardeSurUnAutreBureau() {
    var n = Numeros()
    n.mettreAJour(visibles: [10, 20], existantes: [10, 20])
    n.mettreAJour(visibles: [20, 30], existantes: [10, 20, 30])
    #expect(n.numero(de: 10) == 1)
    #expect(n.numero(de: 30) == 3)
}

@Test func pousseeVolontaire() {
    var p = PousseeBord()
    let r1 = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 0)
    #expect(!r1)
    let r2 = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 0.1)
    #expect(!r2)
    let r3 = p.mouvement(auBord: true, deltaX: 0, bord: .gauche, instant: 0.15)
    #expect(!r3)
    let r4 = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 0.2)
    #expect(r4)
    let r5 = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 0.3)
    #expect(!r5)
}

@Test func pousseeInterrompue() {
    var p = PousseeBord()
    _ = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 0)
    let r6 = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 1)
    #expect(!r6)
    _ = p.mouvement(auBord: false, deltaX: 5, bord: .gauche, instant: 1.05)
    let r7 = p.mouvement(auBord: true, deltaX: -3, bord: .gauche, instant: 1.2)
    #expect(!r7)
}

@Test func pousseeADroite() {
    var p = PousseeBord()
    _ = p.mouvement(auBord: true, deltaX: 3, bord: .droite, instant: 0)
    _ = p.mouvement(auBord: true, deltaX: 3, bord: .droite, instant: 0.1)
    let r8 = p.mouvement(auBord: true, deltaX: 3, bord: .droite, instant: 0.19)
    #expect(r8)
}

@Test func selection() {
    #expect(Selection.initiale(nombre: 0, auClavier: true) == nil)
    #expect(Selection.initiale(nombre: 1, auClavier: true) == 0)
    #expect(Selection.initiale(nombre: 3, auClavier: true) == 1)
    #expect(Selection.initiale(nombre: 3, auClavier: false) == 0)
    #expect(Selection.deplacer(2, de: 1, nombre: 3) == 0)
    #expect(Selection.deplacer(0, de: -1, nombre: 3) == 2)
    #expect(Selection.deplacer(nil, de: 1, nombre: 3) == 0)
}

@Test func courbeDuDesign() {
    let c = Courbe(0.22, 1.08, 0.36, 1)
    #expect(c.valeur(0) == 0)
    #expect(c.valeur(1) == 1)
    #expect(c.valeur(0.3) > 0.7)
    #expect(abs(Courbe(0, 0, 1, 1).valeur(0.4) - 0.4) < 0.001)
}

@Test(arguments: [("lisb", 1), ("bpl", 2), ("agages", 3), ("edrl", 4)])
func rechercheTolerante(saisie: String, attendu: Int) {
    let titre = ["lisb": "Quartiers de Lisbonne", "bpl": "Billets Paris–Lisbonne", "agages": "Bagages", "edrl": "EdgeRail.swift"][saisie]!
    #expect(Recherche.rang(titre: titre, app: "Code", saisie: saisie) == attendu)
}

@Test func rechercheSansAccentNiFauxResultat() {
    #expect(Recherche.rang(titre: "Itinéraire", app: "Notes", saisie: "ITINE") == 1)
    #expect(Recherche.rang(titre: "EdgeRail.swift", app: "Code", saisie: "rail") == 1)
    #expect(Recherche.rang(titre: "Musique", app: "Notes", saisie: "xyz") == nil)
}

@Test func rangementCommeLeDesign() {
    let zone = Cadre(x: 0, y: 32, largeur: 1440, hauteur: 792)
    #expect(Rangement.gauche.cadre(dans: zone) == Cadre(x: 8, y: 40, largeur: 708, hauteur: 776))
    #expect(Rangement.droite.cadre(dans: zone) == Cadre(x: 724, y: 40, largeur: 708, hauteur: 776))
    #expect(Rangement.remplir.cadre(dans: zone) == Cadre(x: 8, y: 40, largeur: 1424, hauteur: 776))
}

@Test func groupesStablesEtHauteur() {
    func f(_ id: UInt32, _ pid: Int32) -> Fenetre {
        Fenetre(identifiant: id, pid: pid, app: "A\(pid)", titre: nil, cadre: Cadre(x: 0, y: 0, largeur: 9, hauteur: 9))
    }
    let groupes = Disposition.grouper([f(3, 2), f(1, 1), f(2, 2)]) { $0.identifiant.map(Int.init) }
    #expect(groupes.map(\.pid) == [1, 2])
    #expect(groupes[1].fenetres.map(\.identifiant) == [2, 3])
    let place = Place(largeur: 1440, hauteur: 2000)
    let m = Disposition.mesurer(groupes, avecRecentes: true, avecBureaux: false, avecApercus: true, dans: place)
    let plan = Disposition.planifier(groupes, m)
    // Une seule fenêtre : pas d'en-tête. Deux fenêtres : le nom de l'app au-dessus.
    #expect(plan.cartes == [.init(y: 0, hauteur: 92, avecEntete: false, lignes: [8]),
                            .init(y: 104, hauteur: 194, avecEntete: true, lignes: [138, 214])])
    // Un filet entre les deux fenêtres de la même app, aucun pour l'app qui n'en a qu'une.
    #expect(plan.cartes.map(\.filets) == [[], [214]])
    #expect(Disposition.hauteurPanneau(groupes, m, dans: place) == 80 + 188 + 298 + 18)
}

/// `n` fenêtres réparties dans six apps.
private func groupes(_ n: Int) -> [Groupe] {
    let f = (0..<n).map { i in
        Fenetre(identifiant: UInt32(i + 1), pid: Int32(i % 6), app: "A\(i % 6)", titre: nil, cadre: Cadre(x: 0, y: 0, largeur: 9, hauteur: 9))
    }
    return Disposition.grouper(f) { $0.identifiant.map(Int.init) }
}

/// Place laissée au panneau : un écran, moins 80 points de barres et 24 de marge, divisé par l'agrandissement.
private func place(_ l: Double, _ h: Double, _ k: Double) -> Place { Place(largeur: l / k, hauteur: (h - 104) / k) }

@Test func recentesSansFenetreRentree() {
    var f = (1...5).map { Fenetre(identifiant: $0, pid: 1, app: "A", titre: nil, cadre: Cadre(x: 0, y: 0, largeur: 9, hauteur: 9)) }
    f[1].reduite = true
    f[2].masquee = true
    #expect(Disposition.recentes(f).map(\.identifiant) == [4, 5])
}

@Test func dispositionSelonLaPlace() {
    func mesures(_ n: Int, _ p: Place, apercus: Bool = true) -> MesuresPanneau {
        Disposition.mesurer(groupes(n), avecRecentes: true, avecBureaux: false, avecApercus: apercus, dans: p)
    }
    // Comme la maquette : quatre fenêtres ont de grandes lignes, sept des lignes de 60 avec les récentes.
    #expect(mesures(4, place(1440, 900, 1)).hauteurLigne == 76)
    #expect(mesures(4, place(1440, 900, 1)).avecRecentes)
    let grand = mesures(10, place(3008, 1692, 1.5))
    #expect(grand.largeur == 460 && grand.hauteurLigne == 68 && !grand.avecRecentes)
    #expect(mesures(10, place(3008, 1692, 1)).hauteurLigne == 76)
    // Les lignes ne passent jamais sous 60 : la liste défile, coupée au milieu d'une ligne.
    for n in [10, 20, 40] {
        let p = place(1440, 900, 1), m = mesures(n, p)
        #expect(m.largeur == 420 && m.hauteurLigne == 60 && !m.avecRecentes)
        let h = Disposition.hauteurPanneau(groupes(n), m, dans: p)
        #expect(h <= p.hauteur && h > p.hauteur - 120)
    }
    // Sans aperçus, le pied propose de les activer et les lignes restent simples.
    let simple = mesures(4, place(3008, 1692, 1), apercus: false)
    #expect(simple.hauteurLigne == 60 && simple.pied == 44 && grand.pied == 0)
}

@Test func vignettesDuSelecteur() {
    func carte(_ l: Double, _ h: Double, _ k: Double) -> MesuresCarte { Disposition.carte(nombre: 10, dans: place(l, h, k)) }
    #expect(carte(3008, 1692, 1.5).largeur == 300)
    #expect(carte(3008, 1692, 2).largeur == 224)
    #expect(carte(1024, 768, 1).largeur == 192)
    let c = carte(1440, 900, 1)
    #expect(c.vignette == 208 && c.hauteur == 194)
    let g = Disposition.grille(nombre: 10, carte: c, largeurMaximale: 1400)
    #expect(g.colonnes == 5 && g.largeur == 1248 && g.hauteur == 546)
    #expect(Disposition.grille(nombre: 10, carte: c, largeurMaximale: 700).colonnes == 2)
}

@Test func ressortSansAcoup() {
    var r = Ressort(0)
    r.cible = 100
    for _ in 0..<6 { r.avancer(1 / 60, .ouverture) }
    // La cible change en route : la vitesse est gardée.
    let vitesse = r.vitesse
    r.cible = 0
    #expect(vitesse > 0 && r.vitesse == vitesse)
    for _ in 0..<120 { r.avancer(1 / 60, .repli) }
    #expect(r.estArrive(a: 0.1))
    // Une image très en retard ne fait pas diverger le ressort.
    r.cible = 50
    r.avancer(2, .vif)
    #expect(abs(r.valeur - 50) < 0.1)
}

private func moniteur(_ nom: String, _ x: Double, _ y: Double = 0, dock: Bord? = nil) -> Moniteur {
    Moniteur(identifiant: nom, cadre: Cadre(x: x, y: y, largeur: 1000, hauteur: 800), dock: dock)
}

@Test func ecranChoisi() {
    let deux = [moniteur("mac", 0), moniteur("externe", 1000)]
    func place(_ choisi: String?, _ m: [Moniteur], _ bord: Bord = .gauche, occupee: Bool = false) -> ChoixEcran.Place? {
        ChoixEcran.place(m, choisi: choisi, voulu: bord, gaucheOccupee: occupee)
    }
    #expect(place(nil, deux) == .init(indice: 0, bord: .gauche))
    // Un écran choisi garde le côté voulu, même contre l'autre écran.
    #expect(place("externe", deux) == .init(indice: 1, bord: .gauche))
    #expect(place("externe", deux, .droite) == .init(indice: 1, bord: .droite))
    #expect(place("mac", deux, .droite) == .init(indice: 0, bord: .droite))
    // Sans choix, le côté voulu passe avant l'écran principal.
    #expect(place(nil, deux, .droite) == .init(indice: 1, bord: .droite))
    // Écran débranché.
    #expect(place("externe", [moniteur("mac", 0)]) == .init(indice: 0, bord: .gauche))
    // Écrans superposés : les deux côtés restent libres.
    let haut = [moniteur("mac", 0), moniteur("externe", 0, 800)]
    #expect(place("externe", haut) == .init(indice: 1, bord: .gauche))
    #expect(place("externe", haut, occupee: true) == .init(indice: 1, bord: .droite))
    #expect(place("mac", [moniteur("mac", 0, dock: .gauche)]) == .init(indice: 0, bord: .droite))
    let trois = [moniteur("mac", 0), moniteur("milieu", 1000), moniteur("fin", 2000)]
    #expect(place("milieu", trois, .droite) == .init(indice: 1, bord: .droite))
    #expect(!ChoixEcran.estExterieur(.droite, 1, trois) && ChoixEcran.estExterieur(.droite, 2, trois))
    #expect(place(nil, []) == nil)
}

@Test func apercuACoteDuPanneau() {
    // Assez de place : la fenêtre s'écarte du panneau.
    #expect(PlaceApercu.abscisse(100, largeur: 600, panneau: .gauche, limite: 404, ecran: 1440) == 404)
    #expect(PlaceApercu.abscisse(700, largeur: 600, panneau: .droite, limite: 1036, ecran: 1440) == 436)
    // Déjà à côté : elle garde sa place.
    #expect(PlaceApercu.abscisse(500, largeur: 600, panneau: .gauche, limite: 404, ecran: 1440) == 500)
    // Trop large : elle s'arrête avant le bord opposé.
    #expect(PlaceApercu.abscisse(100, largeur: 1200, panneau: .gauche, limite: 404, ecran: 1440) == 224)
    #expect(PlaceApercu.abscisse(200, largeur: 1200, panneau: .droite, limite: 1036, ecran: 1440) == 16)
    #expect(PlaceApercu.abscisse(0, largeur: 1440, panneau: .gauche, limite: 404, ecran: 1440) == 0)
}

@Test func apercuDUnAutreEcran() {
    #expect(PlaceApercu.ramener(2000, taille: 600, ecran: 1440) == 824)
    #expect(PlaceApercu.ramener(-900, taille: 600, ecran: 1440) == 16)
    #expect(PlaceApercu.ramener(-50, taille: 600, ecran: 1440) == -50)
}

@Test func reductionDUnAutreEcran() {
    let zone = Cadre(x: 452, y: 16, largeur: 1400, hauteur: 1000)
    // Entière, plus petite, contre le panneau, à sa hauteur.
    let c = PlaceApercu.ailleurs(largeur: 800, hauteur: 600, zone: zone, panneau: .gauche, milieu: 500, dessous: 46)
    #expect(c == Cadre(x: 452, y: 290, largeur: 560, hauteur: 420))
    // Une grande fenêtre garde ses proportions et laisse la place du nom.
    let g = PlaceApercu.ailleurs(largeur: 3440, hauteur: 1440, zone: zone, panneau: .droite, milieu: 0, dessous: 46)
    #expect(g.largeur == 840 && abs(g.largeur / g.hauteur - 3440.0 / 1440) < 0.01)
    #expect(g.x + g.largeur == 1852 && g.y == 62)
}

@Test func ecranPrincipalDUneFenetre() {
    let ecrans = [Cadre(x: 0, y: 0, largeur: 1000, hauteur: 800), Cadre(x: 1000, y: 0, largeur: 1000, hauteur: 800)]
    #expect(ChoixEcran.principal(de: Cadre(x: 700, y: 0, largeur: 500, hauteur: 400), parmi: ecrans) == 0)
    #expect(ChoixEcran.principal(de: Cadre(x: 900, y: 0, largeur: 500, hauteur: 400), parmi: ecrans) == 1)
    #expect(ChoixEcran.principal(de: Cadre(x: -900, y: 0, largeur: 500, hauteur: 400), parmi: ecrans) == nil)
}

@Test func pointeurVersLaFenetre() {
    let ecrans = [Cadre(x: 0, y: 0, largeur: 1000, hauteur: 800), Cadre(x: 1000, y: 0, largeur: 1000, hauteur: 800)]
    let ici = Cadre(x: 500, y: 100, largeur: 400, hauteur: 200), ailleurs = Cadre(x: 1200, y: 100, largeur: 400, hauteur: 200)
    func but(_ s: SuiviCurseur, _ f: Cadre, x: Double = 10, y: Double = 10) -> [Double]? {
        s.destination(x: x, y: y, fenetre: f, ecrans: ecrans).map { [$0.x, $0.y] }
    }
    #expect(but(.jamais, ailleurs) == nil)
    #expect(but(.autreEcran, ici) == nil)
    #expect(but(.autreEcran, ailleurs) == [1400, 200])
    #expect(but(.toujours, ici) == [700, 200])
    // Déjà dessus : il ne bouge pas.
    #expect(but(.toujours, ici, x: 510, y: 110) == nil)
    // Une fenêtre qui dépasse : le centre de la partie visible.
    #expect(but(.autreEcran, Cadre(x: 1800, y: 100, largeur: 400, hauteur: 200)) == [1900, 200])
}

@Test func trajetCalculeDAvance() {
    let t = Trajet(de: 14, a: 432, .ouverture)
    #expect(t.valeurs.first == 14 && t.valeurs.last == 432)
    #expect(t.duree > 0.3 && t.duree < 1.2)
    // Interrompu en route, le suivant repart de la même place et à la même vitesse.
    let e = t.etat(a: 0.1)
    #expect(e.valeur > 14 && e.valeur < 432 && e.vitesse > 0)
    let retour = Trajet(de: e.valeur, a: 14, vitesse: e.vitesse, .repli)
    #expect(retour.valeurs[1] > retour.valeurs[0] && retour.valeurs.last == 14)
    #expect(t.etat(a: 60).valeur == 432)
}

@Test func tailleDeLAffichage() {
    #expect(Taille.proche(0) == 100 && Taille.proche(150) == 150 && Taille.proche(190) == 200)
    #expect(Taille.limiter(1.5, largeur: 780, hauteur: 540, dans: (3000, 1600)) == 1.5)
    // La fenêtre s'arrête à la place disponible, sans passer sous sa taille d'origine.
    #expect(Taille.limiter(2, largeur: 780, hauteur: 540, dans: (1430, 810)) == 1.5)
    #expect(Taille.limiter(2, largeur: 780, hauteur: 540, dans: (700, 500)) == 1)
}

private func version(_ etiquette: String, fichier: String = "Task-Manager.zip", empreinte: String? = "sha256:" + String(repeating: "AB", count: 32),
                     adresse: String = "https://exemple.fr/a.zip") -> Release? {
    let digest = empreinte.map { "\"\($0)\"" } ?? "null"
    let reponse = "{\"tag_name\":\"\(etiquette)\",\"assets\":[{\"name\":\"\(fichier)\",\"browser_download_url\":\"\(adresse)\",\"digest\":\(digest)}]}"
    return Release(answer: Data(reponse.utf8))
}

@Test func versionPubliee() {
    let v = version("v0.7.0-57")
    #expect(v?.version == "0.7.0" && v?.build == 57)
    #expect(v?.sha256 == String(repeating: "ab", count: 32))
    #expect(version("captures") == nil && version("v0.7.0") == nil && version("v0.7.0-beta-2") == nil)
    #expect(version("v0.7.0-57", fichier: "autre.zip") == nil)
    #expect(version("v0.7.0-57", empreinte: nil) == nil && version("v0.7.0-57", empreinte: "sha256:ab") == nil)
    #expect(version("v0.7.0-57", adresse: "http://exemple.fr/a.zip") == nil)
}

@Test func versionUtile() {
    let v = version("v0.7.0-57")!
    #expect(v.isUseful(current: 56, refused: nil) && !v.isUseful(current: 57, refused: nil) && !v.isUseful(current: 58, refused: nil))
    #expect(!v.isUseful(current: 56, refused: 57) && v.isUseful(current: 56, refused: 55))
}

@Test func lieuCourtDansUneLigne() {
    func court(_ lieu: String?, autreBureau: Bool = false) -> String? {
        var f = Fenetre(identifiant: 1, pid: 1, app: "Notes", titre: nil, cadre: Cadre(x: 0, y: 0, largeur: 1, hauteur: 1), lieu: lieu)
        f.autreBureau = autreBureau
        return f.lieuCourt
    }
    #expect(court("Écran Retina intégré") == "Retina intégré")
    #expect(court("Écran externe") == "Écran externe" && court("Studio Display") == "Studio Display" && court(nil) == nil)
    #expect(court("Écran de travail", autreBureau: true) == "Écran de travail")
}

@Test func coinsEmboites() {
    #expect(Coins.panneau == 36 && Coins.selectionRecente == 19 && Coins.carteSelecteur == 20)
    #expect(Coins.bulleTeinte == 31 && Coins.bulleRangement == 32)
    #expect(Coins.appActive == 14 && Coins.message == 26)
    #expect(Coins.dans(4, marge: 8) == 0)
}
