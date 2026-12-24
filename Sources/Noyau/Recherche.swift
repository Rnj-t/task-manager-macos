import Foundation

/// Recherche tolérante : début de mot, initiales (« bpl »), milieu de mot, puis lettres sautées (« edrl »).
public enum Recherche {
    public static func normaliser(_ texte: String) -> String {
        texte.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased()
    }

    /// 1 est le meilleur rang, nil veut dire que rien ne correspond.
    public static func rang(titre: String, app: String, saisie: String) -> Int? {
        let q = normaliser(saisie.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return 1 }
        let brut = titre + " " + app
        let texte = normaliser(brut)
        let mots = decouper(normaliser(separerMajuscules(brut)))
        if mots.contains(where: { $0.hasPrefix(q) }) { return 1 }
        if q.count > 1, String(mots.compactMap(\.first)).contains(q) { return 2 }
        if texte.contains(q) { return 3 }
        guard q.count > 1 else { return nil }
        return decouper(texte).contains { $0.first == q.first && dansLOrdre(q, $0) } ? 4 : nil
    }

    /// Garde les éléments trouvés, les meilleurs d'abord, sans changer l'ordre à rang égal.
    public static func trier<T>(_ elements: [T], saisie: String, textes: (T) -> (titre: String, app: String)) -> [T] {
        elements.enumerated().compactMap { indice, element -> (Int, Int, T)? in
            let (titre, app) = textes(element)
            return rang(titre: titre, app: app, saisie: saisie).map { ($0, indice, element) }
        }
        .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
        .map(\.2)
    }

    private static func decouper(_ texte: String) -> [String] {
        texte.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// « EdgeRail » compte pour deux mots.
    private static func separerMajuscules(_ texte: String) -> String {
        var resultat = ""
        var precedente: Character?
        for lettre in texte {
            if let precedente, precedente.isLowercase, lettre.isUppercase { resultat.append(" ") }
            resultat.append(lettre)
            precedente = lettre
        }
        return resultat
    }

    private static func dansLOrdre(_ q: String, _ mot: String) -> Bool {
        var reste = Substring(q)
        for lettre in mot where lettre == reste.first { reste.removeFirst() }
        return reste.isEmpty
    }
}
