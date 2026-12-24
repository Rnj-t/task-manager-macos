public enum Selection {
    /// Ligne choisie à l'ouverture. Au clavier, on vise la fenêtre précédente, pas celle déjà active.
    public static func initiale(nombre: Int, auClavier: Bool) -> Int? {
        guard nombre > 0 else { return nil }
        return auClavier && nombre > 1 ? 1 : 0
    }

    public static func deplacer(_ actuelle: Int?, de pas: Int, nombre: Int) -> Int? {
        guard nombre > 0 else { return nil }
        guard let actuelle else { return pas >= 0 ? 0 : nombre - 1 }
        return ((actuelle + pas) % nombre + nombre) % nombre
    }
}
