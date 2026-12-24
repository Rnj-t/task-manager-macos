/// Courbe d'animation identique à `cubic-bezier` du design. Peut dépasser 1.
public struct Courbe: Equatable, Sendable {
    let x1, y1, x2, y2: Double

    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    public static let nette = Courbe(0.32, 0.72, 0, 1)

    /// Position (0 au départ, 1 à l'arrivée) pour une fraction de la durée.
    public func valeur(_ temps: Double) -> Double {
        if temps <= 0 { return 0 }
        if temps >= 1 { return 1 }
        // x(s) est croissante : une dichotomie suffit et ne diverge jamais.
        var bas = 0.0, haut = 1.0
        for _ in 0..<30 {
            let milieu = (bas + haut) / 2
            if Self.bezier(milieu, x1, x2) < temps { bas = milieu } else { haut = milieu }
        }
        return Self.bezier((bas + haut) / 2, y1, y2)
    }

    private static func bezier(_ s: Double, _ a: Double, _ b: Double) -> Double {
        let r = 1 - s
        return 3 * r * r * s * a + 3 * r * s * s * b + s * s * s
    }
}
