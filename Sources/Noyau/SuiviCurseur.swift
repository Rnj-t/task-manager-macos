/// Quand amener le pointeur sur la fenêtre choisie.
public enum SuiviCurseur: String, CaseIterable, Sendable {
    case jamais, autreEcran, toujours

    /// Où poser le pointeur, ou nil s'il doit rester en place. Il ne bouge jamais s'il est déjà sur la fenêtre.
    public func destination(x: Double, y: Double, fenetre: Cadre, ecrans: [Cadre]) -> (x: Double, y: Double)? {
        guard self != .jamais, !fenetre.contient(x: x, y: y), let i = ChoixEcran.principal(de: fenetre, parmi: ecrans) else { return nil }
        if self == .autreEcran, ecrans[i].contient(x: x, y: y) { return nil }
        // Le centre de ce que montre cet écran : une fenêtre qui dépasse peut avoir son vrai centre ailleurs.
        let c = fenetre.commun(avec: ecrans[i])
        return (c.x + c.largeur / 2, c.y + c.hauteur / 2)
    }
}
