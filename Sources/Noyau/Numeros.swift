/// Attribue à chaque fenêtre un numéro qui ne bouge pas tant qu'elle existe.
public struct Numeros: Sendable {
    private var attribues: [UInt32: Int] = [:]

    public init() {}

    public func numero(de identifiant: UInt32) -> Int? { attribues[identifiant] }

    /// `existantes` : toutes les fenêtres encore ouvertes, même celles que la liste ne montre pas.
    public mutating func mettreAJour(visibles: [UInt32], existantes: Set<UInt32>) {
        let gardees = existantes.union(visibles)
        attribues = attribues.filter { gardees.contains($0.key) }
        var pris = Set(attribues.values)
        var prochain = 1
        for identifiant in visibles where attribues[identifiant] == nil {
            while pris.contains(prochain) { prochain += 1 }
            attribues[identifiant] = prochain
            pris.insert(prochain)
        }
    }
}
