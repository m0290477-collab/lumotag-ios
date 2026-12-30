import Foundation
import simd

// Build 27 Babylon arsenal (owner 2026-12-28: "the store is full of weapons but they're all the same thing"). Every
// weapon is its own archetype with its own silhouette, colour, firing effect, sound and feel, fused with a
// Mesopotamian motif. The rules here are pure (unit-tested); SoloGame draws them.

enum Archetype27: String, CaseIterable, Codable {
    case blaster, heavyBlaster, railgun, beam, plasma, gauntlet, bow, disc, cryo, smart, blade, maul, stun, gravity

    private var isAr: Bool { L.lang == .ar }

    /// Short archetype label shown on every weapon card (Store, Armory, Try it, HUD).
    var label: String {
        switch self {
        case .blaster: return L.p(isAr, "Blaster pistol", "مسدس طاقة")
        case .heavyBlaster: return L.p(isAr, "Heavy blaster rifle", "بندقية طاقة ثقيلة")
        case .railgun: return L.p(isAr, "Charge railgun", "مدفع سكة مشحون")
        case .beam: return L.p(isAr, "Particle beam", "شعاع جزيئات")
        case .plasma: return L.p(isAr, "Plasma cannon", "مدفع بلازما")
        case .gauntlet: return L.p(isAr, "Gauntlet cannon", "قفاز مدفع")
        case .bow: return L.p(isAr, "Energy bow", "قوس طاقة")
        case .disc: return L.p(isAr, "Ricochet disc", "قرص مرتد")
        case .cryo: return L.p(isAr, "Cryo ray", "شعاع تجميد")
        case .smart: return L.p(isAr, "Smart launcher", "قاذف ذكي")
        case .blade: return L.p(isAr, "Energy blade", "نصل طاقة")
        case .maul: return L.p(isAr, "Storm maul", "مطرقة العاصفة")
        case .stun: return L.p(isAr, "Stun pistol", "مسدس صعق")
        case .gravity: return L.p(isAr, "Gravity gauntlet", "قفاز الجاذبية")
        }
    }

    /// One line on how it fires and feels.
    var line: String {
        switch self {
        case .blaster: return L.p(isAr, "Quick green bolts, tap as fast as you like.", "طلقات خضرة سريعة، اضغط بقد ما تريد.")
        case .heavyBlaster: return L.p(isAr, "Hold for a stream of heavy lapis bolts.", "اضغط مطوّل لسيل طلقات لازوردية ثقيلة.")
        case .railgun: return L.p(isAr, "Hold to charge, release: a sun line pierces every drone in its path.", "اضغط للشحن واترك: خط شمس يخترق كل الدرونات بطريقه.")
        case .beam: return L.p(isAr, "A continuous river of particles while you hold.", "نهر جزيئات متواصل طول ما تضغط.")
        case .plasma: return L.p(isAr, "A slow molten orb that bursts and splashes.", "كرة منصهرة بطيئة تنفجر وتتطاير.")
        case .gauntlet: return L.p(isAr, "Worn on your hand: a wide close-range blast.", "تلبسه بإيدك: ضربة عريضة من قريب.")
        case .bow: return L.p(isAr, "Draw and release an arrow of light that pierces.", "اسحب واترك سهم ضوء يخترق.")
        case .disc: return L.p(isAr, "A crescent disc that bounces to two more drones.", "قرص هلال يرتد على درونين ثانيين.")
        case .cryo: return L.p(isAr, "A freezing ray that slows every drone it touches.", "شعاع يجمّد ويبطّئ كل درون يلمسه.")
        case .smart: return L.p(isAr, "Fires four homing mini-rockets at the nearest drones.", "يرمي أربع صواريخ صغيرة تلاحق أقرب الدرونات.")
        case .blade: return L.p(isAr, "A sweeping light blade that cuts everything close.", "نصل ضوء يكنس كل اللي قريب.")
        case .maul: return L.p(isAr, "Throw the storm hammer; it flies back to you.", "ارمِ مطرقة العاصفة وترجعلك.")
        case .stun: return L.p(isAr, "Arcs that freeze a drone in place for a moment.", "شرارات توقف الدرون بمكانه لحظة.")
        case .gravity: return L.p(isAr, "Pulls drones together and slams them.", "يسحب الدرونات سوا ويضربهم.")
        }
    }

    /// Hold-to-charge archetypes (release to fire).
    var charges: Bool { self == .railgun || self == .bow }
    /// Seconds to a full charge.
    var chargeTime: Double { self == .railgun ? 0.9 : (self == .bow ? 0.6 : 0) }
    /// How the shot is drawn (beam width in metres and how long the round takes to fly: 0 = instant line).
    var beamWidth: Float {
        switch self {
        case .railgun: return 0.022
        case .beam, .cryo: return 0.016
        case .plasma: return 0.03
        case .blade: return 0.012
        case .stun: return 0.006
        case .heavyBlaster: return 0.011
        default: return 0.009
        }
    }
}

/// Pure rules behind each archetype's feel (balanced around the same damage per second band).
enum Arsenal27 {
    /// Charge damage: a tap still does 35 %, a full charge 100 %.
    static func chargePower(_ c: Double) -> Double { 0.35 + 0.65 * min(1, max(0, c)) }
    /// Extra drones a shot passes through after the first.
    static func pierce(_ a: Archetype27) -> Int { a == .railgun ? 8 : (a == .bow ? 1 : 0) }
    /// Damage kept per extra drone pierced.
    static let pierceKeep = 0.8

    // ricochet disc
    static let ricochetBounces = 2
    static let ricochetRadius: Float = 3.5
    static let ricochetKeep = 0.7
    /// The next drones a disc bounces to: nearest first, each within `ricochetRadius` of the last, never the same twice.
    static func ricochet(from start: SIMD3<Float>, first: Int, candidates: [(id: Int, pos: SIMD3<Float>)]) -> [Int] {
        var out: [Int] = []
        var at = start
        var used: Set<Int> = [first]
        for _ in 0..<ricochetBounces {
            let next = candidates.filter { !used.contains($0.id) && simd_distance($0.pos, at) <= ricochetRadius }
                .min { simd_distance($0.pos, at) < simd_distance($1.pos, at) }
            guard let n = next else { break }
            out.append(n.id); used.insert(n.id); at = n.pos
        }
        return out
    }

    // cryo / stun / gravity
    static let cryoSlow: Float = 0.4
    static let cryoFor: Double = 2.0
    static let stunFor: Double = 1.4
    static let gravityRadius: Float = 1.6
    static let gravityHold: Double = 1.0

    // smart launcher
    static let smartRockets = 4
    static let smartCone: Float = 0.45
    /// Up to four drones closest to the aim line inside the lock cone (rockets share the rest on the first one).
    static func smartTargets(origin: SIMD3<Float>, fwd: SIMD3<Float>, candidates: [(id: Int, pos: SIMD3<Float>)]) -> [Int] {
        let scored = candidates.compactMap { c -> (Int, Float)? in
            let to = c.pos - origin
            let d = simd_length(to)
            guard d > 0.2 else { return nil }
            let ang = acos(max(-1, min(1, simd_dot(to / d, simd_normalize(fwd)))))
            return ang <= smartCone ? (c.id, ang) : nil
        }.sorted { $0.1 < $1.1 }
        let ids = scored.prefix(smartRockets).map(\.0)
        guard !ids.isEmpty else { return [] }
        return (0..<smartRockets).map { ids[$0 % ids.count] }
    }

    // energy blade
    static let bladeReach: Float = 9   // build 29: was 4.5 m, shorter than where drones hold (4–8 m)
    static let bladeCone: Float = 0.6
    static func bladeHits(origin: SIMD3<Float>, fwd: SIMD3<Float>, candidates: [(id: Int, pos: SIMD3<Float>)]) -> [Int] {
        candidates.filter { c in
            let to = c.pos - origin
            let d = simd_length(to)
            guard d > 0.05, d <= bladeReach else { return false }
            return acos(max(-1, min(1, simd_dot(to / d, simd_normalize(fwd))))) <= bladeCone
        }.map(\.id)
    }

    // storm maul: flies out along the aim, hits everything near its path, then returns
    static let maulRange: Float = 12   // build 29: past the 8 m spawn band
    static let maulRadius: Float = 0.7
    static func maulHits(origin: SIMD3<Float>, dir: SIMD3<Float>, candidates: [(id: Int, pos: SIMD3<Float>)]) -> [Int] {
        let d = simd_normalize(dir)
        return candidates.filter { c in
            let to = c.pos - origin
            let t = simd_dot(to, d)
            guard t > 0, t <= maulRange else { return false }
            return simd_length(to - d * t) <= maulRadius
        }.map(\.id)
    }

    /// Rough damage per second of a weapon (for the balance test): damage × rounds per second × pellets.
    static func dps(_ b: Blaster) -> Double {
        let shots = 1 / max(0.05, b.interval)
        var dmg = Double(b.damage) * Double(max(1, b.pellets))
        switch b.arch {
        case .smart: dmg *= Double(smartRockets)
        case .disc: dmg *= 1 + ricochetKeep * 0.6
        case .railgun, .bow: return Double(b.damage) / max(b.interval, b.arch.chargeTime)
        default: break
        }
        return dmg * shots
    }
}

/// Build 27 (owner: enemies should read clearly): closer bands (Spawn25: appear 5-8 m, pace 4-7 m, hold ≥4 m) and
/// bigger models; the hit radius comes from the scaled model bounds, so it grows with them.
enum Enemy27 {
    static let scale: Float = 1.3
}
