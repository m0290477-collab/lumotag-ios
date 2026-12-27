import UIKit

/// Build 20: numbers for a physical, non-cartoon shot (energy beam, never a real bullet). Kept in one place so the
/// unit tests can check them: thin hot core, faint halo, ~60 ms life with a short afterimage, scorch cools ~2 s.
enum ShotLook {
    static let coreWidth: Float = 0.28
    static let haloWidth: Float = 1.5
    static let haloAlpha: CGFloat = 0.22
    static let life: Float = 0.06
    static let afterimage: Float = 0.2
    static let scorchCool: Float = 2.0
    /// Solo ballistic tracer: a 35 cm streak at 120 m/s (visible for a few frames, like a real tracer round).
    static let tracerLength: Float = 0.35
    static let tracerSpeed: Float = 120
    /// The halo colour: the tracer colour pulled 35% toward white-hot (no flat saturated colour).
    static func halo(_ c: UIColor) -> UIColor { c.blended(with: .white, 0.35) }
    /// Build 21: a tracer round's core: the colour pulled 65% toward white (reads as hot, keeps the colour).
    static func hotCore(_ c: UIColor) -> UIColor { c.blended(with: .white, 0.65) }
    /// Volume of a far sound: full up to 1 m, fades to 25% at 8 m.
    static func distanceVolume(_ d: Float) -> Float { max(0.25, min(1, 1 - (d - 1) / 9.3)) }
}

extension UIColor {
    /// Mix toward `o` by `t` (0 = self, 1 = o).
    func blended(with o: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        o.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let k = max(0, min(1, t))
        return UIColor(red: r1 + (r2 - r1) * k, green: g1 + (g2 - g1) * k, blue: b1 + (b2 - b1) * k, alpha: 1)
    }
}
