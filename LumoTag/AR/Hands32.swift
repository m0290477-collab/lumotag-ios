import Foundation
import RealityKit
import simd
import UIKit

// Build 32 (owner's screenshot 2026-12-30, Rings mode: the gear floated in the air with no hands; "why are there no
// hands of a person holding the weapon … the hands should feel real"): every weapon is held by gloved first-person
// arms again. Build 30 had dropped the round-4 arms because they were posed for the retired realistic models.
//
// The arms are baked offline per v3 gear design (gear32/hands32.py, same CC0 rig as round 4) in the gear's OWN metre
// frame, so they hang under the same animated holder as the gear and inherit every recoil kick, sway, walk bob,
// breathing, draw / lower, aim and inspect motion. Each file `hg_<gearKey>.lmsh` has:
//   hand_r  the right arm (grip hand, or the fist inside a gauntlet) without the index finger tip
//   idx_0 / idx_1  the index finger at rest and squeezed (shown for a moment on every shot)
//   hand_l  the support arm, its pivot at the wrist, moved by the reload choreography below
// Materials: one tactical-glove PBR set (1024 albedo / normal, 512 roughness) shared by all weapons, plus a small
// per-weapon contact-AO map (256 px) where the fingers meet the gear. Lit by the scene's lights and the room
// reflections exactly like the gear. The forearms leave the screen through the bottom edge (elbows are placed under
// the bottom edge for every phone aspect), so the weapon reads as held, not floating.
enum Hands32 {
    enum Hold: String { case cup, vgrip, foreEnd, gauntlet, bow, sword }

    /// Same table as gear32/hands32.py STYLE (anything not listed is a rifle-style hold: support hand under the fore-end).
    static let holds: [String: Hold] = [
        "w_p9": .cup, "w_magnum": .cup, "w_stun": .cup, "w_twin": .cup,
        "w_smg": .vgrip, "w_launcher": .vgrip, "w_beamc": .vgrip,
        "w_shotgun": .gauntlet, "w_gravity": .gauntlet,
        "w_tempest": .bow, "w_blade": .sword, "w_comet": .sword, "w_maul": .sword,
    ]
    static func hold(_ gearKey: String) -> Hold { holds[gearKey] ?? .foreEnd }
    static func model(_ gearKey: String) -> String { "hg_" + gearKey }
    static func available(_ gearKey: String) -> Bool { LMesh.url(model(gearKey)) != nil }
    /// Two-handed holds have a support arm; the bow and the blades are held in one hand.
    static func hasSupport(_ h: Hold) -> Bool { h != .bow && h != .sword }
    /// The gauntlets are worn (fist inside), so there is no trigger finger to squeeze.
    static func hasTrigger(_ h: Hold) -> Bool { h != .gauntlet }
    /// How long the squeezed index pose shows after a shot.
    static let triggerTime: Float = 0.09

    /// Emotes that spin or throw the gear: it turns between the fingers while the arms stay where they are.
    static func spinsGear(_ e: Emote28) -> Bool { e == .twirl || e == .tossCatch || e == .spinout || e == .juggle }

    @inline(__always) static func smooth(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
    /// 0 → 1 → 0 bump between a..b..c..d.
    @inline(__always) static func bump(_ u: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
        if u <= a || u >= d { return 0 }
        if u < b { return smooth((u - a) / max(0.0001, b - a)) }
        if u <= c { return 1 }
        return 1 - smooth((u - c) / max(0.0001, d - c))
    }

    /// Handed reload (u = 0...1): the weapon turns its side toward you and dips a little while the support hand does the
    /// work, then settles back. Zero at both ends. Replaces the build-28 gear spins (a spin would swing the arms around).
    static func reloadPose(_ h: Hold, _ u0: Float, sign: Float = 1, amp: Float = 1) -> ReloadPose28 {
        let u = min(1, max(0, u0))
        var p = ReloadPose28()
        guard u > 0, u < 1 else { return .zero }
        let tilt = bump(u, 0, 0.16, 0.8, 1)
        switch h {
        case .foreEnd, .vgrip, .gauntlet:
            p.roll = 0.42 * tilt * amp
            p.pitch = 0.12 * tilt
            p.yaw = -0.08 * tilt * sign
            p.dy = -0.012 * tilt
            p.dx = -0.008 * tilt
            // the fresh cell seats with a jolt
            p.dy += 0.006 * bump(u, 0.6, 0.63, 0.63, 0.7)
            p.glow = bump(u, 0.62, 0.7, 0.85, 0.98)
        case .cup:
            p.roll = 0.35 * tilt * amp
            p.pitch = 0.22 * tilt
            p.dy = 0.01 * tilt
            p.dx = -0.01 * tilt
            p.dy -= 0.005 * bump(u, 0.58, 0.61, 0.61, 0.68)
            p.glow = bump(u, 0.6, 0.68, 0.85, 0.98)
        case .bow:
            // draw and charge: the bow cants, the hand pulls it back a touch
            p.roll = 0.5 * tilt * sign
            p.dz = 0.02 * bump(u, 0.25, 0.45, 0.7, 0.85)
            p.glow = bump(u, 0.3, 0.6, 0.85, 0.98)
        case .sword:
            // wrist turn to show the edge while it recharges (no full flips: the hand stays on the handle)
            p.roll = 0.55 * tilt * sign
            p.pitch = 0.25 * tilt
            p.yaw = sin(u * .pi * 2) * 0.18 * tilt * amp
            p.glow = bump(u, 0.2, 0.5, 0.8, 0.98)
        }
        return p
    }

    /// The support hand's offset from its rest pose in gear metres, plus a roll (radians) about the wrist, during the
    /// reload. Zero at both ends. Rifle holds: the hand drops off the fore-end, out of view (fetching a fresh cell),
    /// comes back up under the body to seat it with a slap, then returns to the fore-end. Pistols: the support hand
    /// lets go, brings a cell to the grip and wraps the grip again. One-handed holds: none.
    static func supportOffset(_ h: Hold, _ u0: Float) -> (SIMD3<Float>, Float) {
        let u = min(1, max(0, u0))
        guard u > 0, u < 1, hasSupport(h) else { return (.zero, 0) }
        switch h {
        case .cup:
            let away = bump(u, 0.06, 0.24, 0.42, 0.56)
            let seat = bump(u, 0.46, 0.58, 0.64, 0.8)
            let off = SIMD3<Float>(-0.03, -0.2, 0.08) * away + SIMD3<Float>(0, -0.05, 0.01) * seat
            return (off, 0.5 * away)
        default:
            // out of view (drop + pull back), then to the cell port under the body (behind the rest point), slap, return
            let away = bump(u, 0.05, 0.22, 0.42, 0.56)
            let seat = bump(u, 0.46, 0.58, 0.66, 0.84)
            let slap = bump(u, 0.6, 0.625, 0.625, 0.66)
            let off = SIMD3<Float>(-0.04, -0.26, 0.14) * away + SIMD3<Float>(0, -0.03 + 0.012 * slap, 0.09) * seat
            return (off, 0.6 * away - 0.15 * seat)
        }
    }

    /// When each of a style's foley cues plays in the handed reload: release, seat, lock (extra cues spread between).
    static func cueTimes(count: Int) -> [Float] {
        switch count {
        case ...0: return []
        case 1: return [0.6]
        case 2: return [0.12, 0.6]
        case 3: return [0.12, 0.6, 0.8]
        default:
            let base: [Float] = [0.12, 0.6, 0.8]
            return (0..<count).map { i in i < 3 ? base[i] : min(0.95, 0.82 + Float(i - 2) * 0.04) }
        }
    }

    /// Simple look for the lowest effects level (phone hot / battery saver): same arms, one albedo map, no normal /
    /// roughness / AO maps (cheaper to shade). Still hands.
    static let simpleMaterial: RealityKit.Material = {
        var m = PhysicallyBasedMaterial()
        if let t = ModelLibrary.map("hands_albedo", semantic: .color) {
            m.baseColor = PhysicallyBasedMaterial.BaseColor(tint: .white, texture: MaterialParameters.Texture(t))
        } else {
            m.baseColor = PhysicallyBasedMaterial.BaseColor(tint: UIColor(white: 0.25, alpha: 1))
        }
        m.roughness = .init(floatLiteral: 0.8)
        m.metallic = .init(floatLiteral: 0)
        return m
    }()
}

/// Build 32: the arms are built once per weapon per match and re-parented on every switch (never rebuilt).
/// Generic so the cache rule is unit-tested without RealityKit.
final class Hands32Cache<T: AnyObject> {
    private var store: [String: T] = [:]
    private(set) var builds = 0
    func get(_ key: String, make: () -> T?) -> T? {
        if let v = store[key] { return v }
        guard let v = make() else { return nil }
        builds += 1
        store[key] = v
        return v
    }
    var count: Int { store.count }
    func removeAll() { store = [:] }
}
