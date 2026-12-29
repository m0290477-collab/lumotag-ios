import Foundation
import CoreGraphics
import simd

// Build 28 (owner 2026-12-29): pure rules behind the round — reload / emote choreography per weapon, the new
// arsenal, kill-streak abilities, straight hitscan, in-match callouts, the HUD layout editor, Spark packs, the
// switchable theme palettes and visible weapon upgrades. Everything here is unit-tested (Build28Tests).

// MARK: - Reload choreography (one per weapon; owner: "each weapon its own cool reload, not one shared animation")

enum ReloadStyle28: String, CaseIterable {
    case twirl, ventDump, railCharge, tankSwap, coreEject, fistPump, bowDraw, discToss, frostShake, podRotate
    case bladeFlourish, hammerFlip, arcFlick, orbitSwirl, barrelSpin, sideSlam, backFlip, ringCharge, twinSpin, hiveCrank
}

/// Offsets added to the held weapon (metres / radians, camera space) and how much its energy parts glow (0...1).
struct ReloadPose28: Equatable {
    var dx: Float = 0, dy: Float = 0, dz: Float = 0
    var yaw: Float = 0, pitch: Float = 0, roll: Float = 0
    var glow: Float = 0
    static let zero = ReloadPose28()
}

enum Reload28 {
    /// Every weapon id has its own style (no two weapons share one).
    static let styles: [String: ReloadStyle28] = [
        "p9": .twirl, "ar": .ventDump, "sniper": .railCharge, "smg": .tankSwap, "launcher": .coreEject, "shotgun": .fistPump,
        "tempest": .bowDraw, "magnum": .discToss, "lmg": .frostShake, "ak": .podRotate, "blade": .bladeFlourish, "maul": .hammerFlip,
        "stun": .arcFlick, "gravity": .orbitSwirl,
        "arc": .barrelSpin, "lance": .ringCharge, "discl": .sideSlam, "beamc": .hiveCrank, "nova": .backFlip, "twin": .twinSpin,
        // the last six reuse a motion but with their own mirrored / scaled variant (see `variant`)
        "scatter": .fistPump, "pulse": .ventDump, "swarm": .podRotate, "void": .orbitSwirl, "prism": .ringCharge, "comet": .bladeFlourish,
    ]
    /// Mirror / speed variant so the six reused motions still look different (sign of the big rotation, amplitude).
    static func variant(_ id: String) -> (sign: Float, amp: Float) {
        switch id {
        case "scatter": return (-1, 1.25)
        case "pulse": return (-1, 0.8)
        case "swarm": return (-1, 1.0)
        case "void": return (-1, 1.3)
        case "prism": return (1, 1.4)
        case "comet": return (-1, 1.2)
        default: return (1, 1)
        }
    }
    static func style(for id: String) -> ReloadStyle28 { styles[id] ?? .twirl }

    @inline(__always) static func smooth(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
    /// 0 → 1 between a and b, smoothed.
    @inline(__always) static func ramp(_ u: Float, _ a: Float, _ b: Float) -> Float { smooth((u - a) / max(0.0001, b - a)) }
    /// In / out envelope (raise at the start, settle at the end).
    @inline(__always) static func env(_ u: Float) -> Float { smooth(min(1, u * 5)) * smooth(min(1, (1 - u) * 5)) }

    /// The pose at u = 0...1 of the reload. Always zero at u = 0 and u = 1 (the weapon ends where it started).
    static func pose(_ s: ReloadStyle28, _ u0: Float, sign: Float = 1, amp: Float = 1) -> ReloadPose28 {
        let u = min(1, max(0, u0))
        let e = env(u)
        var p = ReloadPose28()
        let tau = 2 * Float.pi
        switch s {
        case .twirl:
            p.roll = sign * tau * ramp(u, 0.18, 0.72); p.dy = e * 0.03 * amp; p.pitch = e * 0.15
        case .ventDump:
            p.pitch = e * 0.6 * amp; p.dy = -e * 0.02
            if u > 0.3 && u < 0.62 { p.dx = sin(u * 90) * 0.0035 * e }
            p.glow = sin(u * .pi)
        case .railCharge:
            p.dz = e * 0.06 * amp - (u > 0.78 && u < 0.9 ? sin((u - 0.78) / 0.12 * .pi) * 0.04 : 0)
            p.roll = sign * e * 0.25; p.glow = ramp(u, 0.1, 0.85)
        case .tankSwap:
            p.roll = sign * -e * 0.9 * amp; p.dx = -e * 0.03; p.dy = -e * 0.05
            p.glow = ramp(u, 0.55, 0.85) * (1 - ramp(u, 0.9, 1))
        case .coreEject:
            p.pitch = -e * 0.5 * amp; p.dy = -e * 0.04 + (u > 0.45 && u < 0.6 ? sin((u - 0.45) / 0.15 * .pi) * 0.02 : 0)
            p.glow = ramp(u, 0.6, 0.8)
        case .fistPump:
            p.dz = -sin(u * tau) * 0.05 * e * amp; p.roll = sign * e * 0.3; p.pitch = e * 0.1
        case .bowDraw:
            p.roll = sign * e * (.pi / 2) * 0.8 * amp; p.dz = e * 0.04 * ramp(u, 0.4, 0.7); p.glow = ramp(u, 0.4, 0.75)
        case .discToss:
            p.dy = e * 0.06 * amp * sin(u * .pi); p.yaw = sign * tau * ramp(u, 0.25, 0.7)
        case .frostShake:
            p.dx = sin(u * 95) * 0.004 * e; p.dy = cos(u * 83) * 0.003 * e; p.pitch = e * 0.22 * amp; p.glow = e
        case .podRotate:
            p.roll = sign * Float.pi * ramp(u, 0.2, 0.8) * amp; p.dy = -e * 0.02
        case .bladeFlourish:
            p.yaw = sign * sin(u * tau) * 1.1 * e * amp; p.roll = e * 0.4; p.glow = e * 0.6
        case .hammerFlip:
            p.pitch = sign * tau * ramp(u, 0.15, 0.8); p.dy = e * 0.045 * amp
        case .arcFlick:
            p.yaw = sign * sin(u * 2 * tau) * 0.5 * e * amp; p.glow = abs(sin(u * 2 * tau)) * e
        case .orbitSwirl:
            p.dx = cos(u * tau) * 0.03 * e * amp - 0.03 * e * amp; p.dy = sign * sin(u * tau) * 0.03 * e * amp; p.roll = e * 0.3; p.glow = e
        case .barrelSpin:
            p.roll = sign * -2 * tau * ramp(u, 0.1, 0.9) * amp; p.dz = e * 0.02; p.glow = e
        case .sideSlam:
            let out = ramp(u, 0.05, 0.6), back = ramp(u, 0.62, 0.72)
            p.dx = sign * 0.06 * (out - back) * amp; p.roll = sign * 0.5 * (out - back)
            p.dy = -0.01 * (u > 0.7 && u < 0.8 ? 1 : 0)
        case .backFlip:
            p.pitch = sign * -tau * ramp(u, 0.2, 0.8); p.dz = e * 0.03 * amp; p.dy = e * 0.02
        case .ringCharge:
            p.dz = e * 0.03 * amp; p.roll = sign * sin(u * .pi) * 0.25; p.glow = sin(u * .pi)
        case .twinSpin:
            p.yaw = sign * tau * ramp(u, 0.15, 0.55); p.roll = sign * -tau * ramp(u, 0.45, 0.85); p.dy = e * 0.02 * amp
        case .hiveCrank:
            p.roll = sign * (Float.pi / 2) * (ramp(u, 0.2, 0.35) + ramp(u, 0.45, 0.6) - 2 * ramp(u, 0.75, 0.95)) * amp
            p.dy = -e * 0.02; p.glow = ramp(u, 0.2, 0.9)
        }
        if u <= 0 || u >= 1 { return .zero }
        return p
    }

    /// Foley cues (fraction of the reload, sound file name, volume), all from the bundled synthesized foley.
    static func cues(_ s: ReloadStyle28) -> [(Float, String, Float)] {
        switch s {
        case .twirl: return [(0.18, "foley_draw", 0.6), (0.72, "foley_slide", 0.9)]
        case .ventDump: return [(0.2, "foley_open", 0.8), (0.4, "foley_charge", 0.7), (0.75, "foley_close", 0.9)]
        case .railCharge: return [(0.1, "foley_charge", 0.9), (0.8, "foley_bolt", 0.9)]
        case .tankSwap: return [(0.2, "foley_mag_out", 0.9), (0.6, "foley_mag_in", 0.9)]
        case .coreEject: return [(0.25, "foley_open", 0.9), (0.6, "foley_shell", 0.9), (0.82, "foley_close", 0.9)]
        case .fistPump: return [(0.25, "foley_pump", 0.9), (0.75, "foley_pump", 0.9)]
        case .bowDraw: return [(0.4, "foley_draw", 0.9), (0.78, "foley_charge", 0.7)]
        case .discToss: return [(0.25, "foley_draw", 0.7), (0.7, "foley_close", 0.9)]
        case .frostShake: return [(0.2, "foley_charge", 0.6), (0.7, "foley_mag_in", 0.8)]
        case .podRotate: return [(0.2, "foley_bolt", 0.8), (0.5, "foley_shell", 0.8), (0.8, "foley_bolt", 0.8)]
        case .bladeFlourish: return [(0.2, "foley_draw", 0.8), (0.6, "foley_draw", 0.7)]
        case .hammerFlip: return [(0.15, "foley_draw", 0.8), (0.82, "foley_close", 1)]
        case .arcFlick: return [(0.25, "foley_charge", 0.6), (0.75, "foley_charge", 0.6)]
        case .orbitSwirl: return [(0.3, "foley_charge", 0.7), (0.8, "foley_close", 0.8)]
        case .barrelSpin: return [(0.1, "foley_bolt", 0.7), (0.9, "foley_slide", 0.9)]
        case .sideSlam: return [(0.1, "foley_mag_out", 0.8), (0.62, "foley_mag_in", 1)]
        case .backFlip: return [(0.2, "foley_draw", 0.8), (0.8, "foley_close", 0.9)]
        case .ringCharge: return [(0.15, "foley_charge", 0.8), (0.85, "foley_bolt", 0.8)]
        case .twinSpin: return [(0.15, "foley_slide", 0.7), (0.5, "foley_slide", 0.7), (0.85, "foley_close", 0.8)]
        case .hiveCrank: return [(0.25, "foley_bolt", 0.8), (0.55, "foley_bolt", 0.8), (0.85, "foley_charge", 0.8)]
        }
    }
}

// MARK: - Emotes (owner: an emote wheel with cool weapon animations, unlockable in the Armory)

enum Emote28: String, CaseIterable, Identifiable, Codable {
    case twirl, tossCatch, flourish, powerGlow, salute, spinout, juggle, aimPose
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .twirl: return ar ? "تدوير" : L.tr("Twirl")
        case .tossCatch: return ar ? "رمي ومسك" : L.tr("Toss & catch")
        case .flourish: return ar ? "استعراض" : L.tr("Flourish")
        case .powerGlow: return ar ? "شحن القوة" : L.tr("Power glow")
        case .salute: return ar ? "تحية" : L.tr("Salute")
        case .spinout: return ar ? "دوامة" : L.tr("Spin-out")
        case .juggle: return ar ? "تقليب" : L.tr("Juggle")
        case .aimPose: return ar ? "وقفة القنّاص" : L.tr("Sharpshooter")
        }
    }
    var symbol: String {
        switch self {
        case .twirl: return "arrow.triangle.2.circlepath"
        case .tossCatch: return "arrow.up.and.down"
        case .flourish: return "sparkles"
        case .powerGlow: return "bolt.fill"
        case .salute: return "hand.raised.fill"
        case .spinout: return "tornado"
        case .juggle: return "circle.hexagongrid.fill"
        case .aimPose: return "scope"
        }
    }
    var duration: Double { self == .powerGlow ? 1.8 : (self == .juggle ? 2.2 : 1.5) }
    /// Free ones start owned; the rest unlock with a level or Sparks.
    var unlockLevel: Int { [1, 1, 3, 5, 7, 9, 12, 15][Emote28.allCases.firstIndex(of: self) ?? 0] }
    var price: Int { [0, 0, 400, 600, 800, 1000, 1400, 1800][Emote28.allCases.firstIndex(of: self) ?? 0] }
    static let starter: [Emote28] = [.twirl, .tossCatch]
    static let maxSlots = 4

    func pose(_ u0: Float) -> ReloadPose28 {
        let u = min(1, max(0, u0))
        if u <= 0 || u >= 1 { return .zero }
        let e = Reload28.env(u)
        let tau = 2 * Float.pi
        var p = ReloadPose28()
        switch self {
        case .twirl: p.roll = tau * 2 * Reload28.ramp(u, 0.1, 0.85); p.dy = e * 0.03
        case .tossCatch:
            let up = sin(min(1, max(0, (u - 0.1) / 0.75)) * .pi)
            p.dy = up * 0.14; p.pitch = tau * Reload28.ramp(u, 0.12, 0.82); p.dz = -up * 0.03
        case .flourish: p.yaw = sin(u * tau) * 1.0 * e; p.roll = sin(u * tau * 2) * 0.6 * e; p.dx = -e * 0.03; p.glow = e
        case .powerGlow: p.dz = -e * 0.04; p.dy = e * 0.02; p.glow = e; p.dx = sin(u * 120) * 0.002 * e
        case .salute: p.pitch = e * 1.1; p.dy = e * 0.06; p.dx = -e * 0.03
        case .spinout: p.yaw = tau * Reload28.ramp(u, 0.1, 0.9); p.dx = -e * 0.05
        case .juggle: p.dy = abs(sin(u * .pi * 3)) * 0.09 * e; p.roll = tau * 3 * Reload28.ramp(u, 0.05, 0.95)
        case .aimPose: p.dx = -e * 0.06; p.dy = e * 0.03; p.yaw = e * 0.25; p.pitch = -e * 0.05; p.glow = e * 0.5
        }
        return p
    }
}

// MARK: - New weapons (owner: "I only see one weapon in different colours" — many more, all different shapes)

enum Arsenal28 {
    /// 12 more weapons; each has its own design (gear_designs.json w_<id>), sound, reload and name. They reuse the
    /// proven firing rules of the build-27 archetypes (so nothing new can break the hit maths) with their own stats.
    static let extra: [Blaster] = [
        Blaster(id: "arc", en: "Tiamat Arc Thrower", ar: "قاذف قوس تيامات", cls: .smg, model: "w_smg", damage: 9, interval: 0.12, mag: 36, reload: 1.8,
                pellets: 1, spread: 0.002, assist: 1.15, style: .auto, zoom: 1.2, splash: 0, recoil: 0.25, unlockLevel: 2,
                symbol: "bolt.horizontal.circle.fill", sound: "shot_arc", reloadSound: "foley_charge", hold: WeaponHold(scale: 0.7, x: 0.085, y: -0.08, z: -0.33), arch: .disc),
        Blaster(id: "lance", en: "Anu Rail Lance", ar: "رمح آنو", cls: .sniper, model: "w_sniper", damage: 78, interval: 1.2, mag: 4, reload: 2.5,
                pellets: 1, spread: 0, assist: 0.75, style: .charge, zoom: 2.6, splash: 0, recoil: 1.6, unlockLevel: 13,
                symbol: "line.diagonal.arrow", sound: "shot_lance", reloadSound: "foley_bolt", hold: WeaponHold(scale: 0.5, x: 0.095, y: -0.085, z: -0.37), arch: .railgun),
        Blaster(id: "discl", en: "Ziggurat Disc Launcher", ar: "قاذف أقراص الزقورة", cls: .launcher, model: "w_launcher", damage: 34, interval: 0.75, mag: 6, reload: 2.1,
                pellets: 1, spread: 0, assist: 1.2, style: .single, zoom: 1.2, splash: 0, recoil: 1.0, unlockLevel: 6,
                symbol: "circle.circle.fill", sound: "shot_disc2", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.32, x: 0.11, y: -0.095, z: -0.48), arch: .disc),
        Blaster(id: "beamc", en: "Utu Beam Cannon", ar: "مدفع شعاع أوتو", cls: .rifle, model: "w_ar", damage: 8, interval: 0.07, mag: 70, reload: 2.4,
                pellets: 1, spread: 0.002, assist: 1.1, style: .auto, zoom: 1.3, splash: 0, recoil: 0.3, unlockLevel: 10,
                symbol: "sun.haze.fill", sound: "shot_beamc", reloadSound: "foley_charge", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .beam),
        Blaster(id: "nova", en: "Nebula Launcher", ar: "قاذف السديم", cls: .launcher, model: "w_launcher", damage: 60, interval: 1.6, mag: 3, reload: 2.6,
                pellets: 1, spread: 0, assist: 1.4, style: .single, zoom: 1.2, splash: 1.1, recoil: 1.8, unlockLevel: 17,
                symbol: "aqi.medium", sound: "shot_nova", reloadSound: "foley_shell", hold: WeaponHold(scale: 0.32, x: 0.11, y: -0.095, z: -0.48), arch: .plasma),
        Blaster(id: "twin", en: "Kingu Twin Blasters", ar: "مسدسا كنغو التوأم", cls: .pistol, model: "w_p9", damage: 11, interval: 0.13, mag: 24, reload: 1.3,
                pellets: 1, spread: 0.003, assist: 1.1, style: .auto, zoom: 1.2, splash: 0, recoil: 0.45, unlockLevel: 3,
                symbol: "pause.fill", sound: "shot_twin", reloadSound: "foley_slide", hold: WeaponHold(scale: 0.74, x: 0.074, y: -0.076, z: -0.49), arch: .blaster),
        Blaster(id: "scatter", en: "Pazuzu Scatter", ar: "مشتّت بازوزو", cls: .shotgun, model: "w_shotgun", damage: 8, interval: 0.7, mag: 8, reload: 2.0,
                pellets: 9, spread: 0.09, assist: 1.3, style: .spread, zoom: 1.15, splash: 0, recoil: 1.2, unlockLevel: 8,
                symbol: "fan.fill", sound: "shot_scatter", reloadSound: "foley_pump", hold: WeaponHold(scale: 0.55, x: 0.095, y: -0.085, z: -0.37), arch: .gauntlet),
        Blaster(id: "pulse", en: "Sargon Pulse Carbine", ar: "كاربين نبض سرجون", cls: .rifle, model: "w_ar", damage: 10, interval: 0.09, mag: 30, reload: 1.9,
                pellets: 1, spread: 0.002, assist: 1.0, style: .burst, zoom: 1.4, splash: 0, recoil: 0.6, unlockLevel: 5,
                symbol: "waveform.path", sound: "shot_pulse", reloadSound: "foley_mag_in", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .heavyBlaster),
        Blaster(id: "swarm", en: "Hammurabi Hive", ar: "خليّة حمورابي", cls: .launcher, model: "w_ak", damage: 16, interval: 1.2, mag: 5, reload: 2.3,
                pellets: 1, spread: 0, assist: 1.3, style: .single, zoom: 1.2, splash: 0.3, recoil: 1.2, unlockLevel: 15,
                symbol: "hexagon.fill", sound: "shot_swarm", reloadSound: "foley_bolt", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .smart),
        Blaster(id: "void", en: "Apsu Void Cannon", ar: "مدفع فراغ أبسو", cls: .launcher, model: "w_shotgun", damage: 28, interval: 1.3, mag: 3, reload: 2.4,
                pellets: 1, spread: 0, assist: 1.3, style: .single, zoom: 1.15, splash: 1.8, recoil: 1.1, unlockLevel: 20,
                symbol: "circle.dotted.circle", sound: "shot_void", reloadSound: "foley_charge", hold: WeaponHold(scale: 0.55, x: 0.095, y: -0.085, z: -0.37), arch: .gravity),
        Blaster(id: "prism", en: "Lapis Prism Ray", ar: "شعاع موشور اللازورد", cls: .smg, model: "w_ak", damage: 8, interval: 0.08, mag: 50, reload: 2.2,
                pellets: 1, spread: 0.002, assist: 1.1, style: .auto, zoom: 1.25, splash: 0, recoil: 0.2, unlockLevel: 11,
                symbol: "triangle.lefthalf.filled", sound: "shot_prism", reloadSound: "foley_charge", hold: WeaponHold(scale: 0.6, x: 0.095, y: -0.09, z: -0.36), arch: .cryo),
        Blaster(id: "comet", en: "Comet Glaive", ar: "منجل المذنّب", cls: .shotgun, model: "w_p9", damage: 42, interval: 0.55, mag: 10, reload: 0.9,
                pellets: 1, spread: 0, assist: 1.6, style: .single, zoom: 1.1, splash: 0, recoil: 0.5, unlockLevel: 9,
                symbol: "moon.stars.fill", sound: "shot_comet", reloadSound: "foley_draw", hold: WeaponHold(scale: 0.74, x: 0.074, y: -0.076, z: -0.49), arch: .blade),
    ]

    /// Card label for weapons whose firing rule is borrowed (so a twin blaster never reads "Blaster pistol" twice).
    static func label(_ b: Blaster) -> String {
        let ar = L.lang == .ar
        switch b.id {
        case "arc": return ar ? "قاذف أقواس" : L.tr("Arc thrower")
        case "lance": return ar ? "رمح سكة" : L.tr("Rail lance")
        case "discl": return ar ? "قاذف أقراص" : L.tr("Disc launcher")
        case "beamc": return ar ? "مدفع شعاع" : L.tr("Beam cannon")
        case "nova": return ar ? "قاذف سديم" : L.tr("Nebula launcher")
        case "twin": return ar ? "مسدسات توأم" : L.tr("Twin blasters")
        case "scatter": return ar ? "مشتّت مروحي" : L.tr("Fan scatter")
        case "pulse": return ar ? "كاربين نبض" : L.tr("Pulse carbine")
        case "swarm": return ar ? "خليّة صواريخ" : L.tr("Hive launcher")
        case "void": return ar ? "مدفع فراغ" : L.tr("Void cannon")
        case "prism": return ar ? "شعاع موشور" : L.tr("Prism ray")
        case "comet": return ar ? "منجل طاقة" : L.tr("Energy glaive")
        default: return b.arch.label
        }
    }

    /// Any weapon above your level can be unlocked early with Sparks (owner: see the whole arsenal, not just two).
    static func earlyPrice(_ b: Blaster) -> Int { b.unlockLevel <= 1 ? 0 : 400 + b.unlockLevel * 120 }

    /// Rarity tier by unlock level (Armory showcase colour + label).
    static func tier(_ b: Blaster) -> Int { b.unlockLevel >= 16 ? 3 : (b.unlockLevel >= 10 ? 2 : (b.unlockLevel >= 5 ? 1 : 0)) }
}

extension Blaster {
    /// The label every card shows (build 28: own label for the new weapons).
    var archLabel: String { Arsenal28.label(self) }
}

// MARK: - Visible upgrades (owner: buying an upgrade must show on the weapon, not only in the stats)

enum UpgradeLook28 {
    /// The player's upgrade level per weapon id (kept in step with the profile by ProfileStore).
    static var tunes: [String: Int] = [:]
    struct Part: Equatable {
        var kind: String           // "box" | "sphere" | "cone" | "torus" | "diamond"
        var pos: SIMD3<Float>
        var size: SIMD3<Float>
        var mat: String            // material key in ArenaGearFactory ("trim", "core", "glow", "crystal", "graphite")
        var anim: String? = nil
        var rot: SIMD3<Float> = .zero
    }
    /// Parts added at weapon level 2...5 (tune 1...4), placed from the design's emitter point and length:
    /// Lv2 barrel extension + emitter ring, Lv3 glowing core sphere on top, Lv4 side fins, Lv5 crown sight + halo.
    static func parts(tune: Int, muzzle m: SIMD3<Float>, length L: Float) -> [Part] {
        let t = min(4, max(0, tune))
        guard t > 0 else { return [] }
        var out: [Part] = []
        let s = max(0.18, min(0.8, L))
        // Lv2: barrel extension in front of the emitter + a spinning emitter ring
        out.append(Part(kind: "cone", pos: m + SIMD3<Float>(0, 0, -0.025 * s / 0.4), size: SIMD3<Float>(0.011 * s / 0.4, 0.05 * s / 0.4, 0.009 * s / 0.4), mat: "graphite"))
        out.append(Part(kind: "torus", pos: m + SIMD3<Float>(0, 0, -0.045 * s / 0.4), size: SIMD3<Float>(0.018 * s / 0.4, 0.003, 22), mat: "glow", anim: "spin"))
        if t >= 2 {
            // Lv3: a glowing power core riding on top of the body
            out.append(Part(kind: "sphere", pos: SIMD3<Float>(0, m.y + 0.05, m.z + L * 0.55), size: SIMD3<Float>(0.012, 0, 0), mat: "core", anim: "pulse"))
            out.append(Part(kind: "torus", pos: SIMD3<Float>(0, m.y + 0.05, m.z + L * 0.55), size: SIMD3<Float>(0.019, 0.0025, 20), mat: "trim", anim: "spinR"))
        }
        if t >= 3 {
            // Lv4: swept energy fins on both flanks
            for sx: Float in [-1, 1] {
                out.append(Part(kind: "box", pos: SIMD3<Float>(sx * 0.034, m.y + 0.01, m.z + L * 0.45), size: SIMD3<Float>(0.004, 0.022, L * 0.32), mat: "trim", rot: SIMD3<Float>(0, sx * 0.12, sx * -0.3)))
                out.append(Part(kind: "box", pos: SIMD3<Float>(sx * 0.037, m.y + 0.012, m.z + L * 0.45), size: SIMD3<Float>(0.0015, 0.004, L * 0.28), mat: "glow", rot: SIMD3<Float>(0, sx * 0.12, sx * -0.3)))
            }
        }
        if t >= 4 {
            // Lv5 (max): crown sight with a crystal and a halo around the emitter
            out.append(Part(kind: "diamond", pos: SIMD3<Float>(0, m.y + 0.075, m.z + L * 0.7), size: SIMD3<Float>(0.016, 0.022, 0.016), mat: "crystal", anim: "hover"))
            out.append(Part(kind: "torus", pos: m + SIMD3<Float>(0, 0, -0.01), size: SIMD3<Float>(0.03 * s / 0.4, 0.004, 26), mat: "core", anim: "spinR"))
        }
        return out
    }
    /// Short names for what each level adds (Armory upgrade track).
    static func label(level: Int) -> String {
        let ar = L.lang == .ar
        switch level {
        case 2: return ar ? "سبطانة + حلقة" : L.tr("Barrel + ring")
        case 3: return ar ? "نواة طاقة" : L.tr("Power core")
        case 4: return ar ? "زعانف طاقة" : L.tr("Energy fins")
        case 5: return ar ? "تاج + هالة" : L.tr("Crown + halo")
        default: return ar ? "أساسي" : L.tr("Base")
        }
    }
}

// MARK: - Kill-streak abilities (every 10 kills a different super power for a short time)

enum Ability28: String, CaseIterable, Identifiable, Codable {
    case chainLightning, timeSlow, plasmaNova, orbitalStrike, homingSwarm, blackHole, overdrive, shieldAura
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .chainLightning: return ar ? "برق متسلسل" : L.tr("CHAIN LIGHTNING")
        case .timeSlow: return ar ? "إبطاء الزمن" : L.tr("TIME SLOW")
        case .plasmaNova: return ar ? "انفجار البلازما" : L.tr("PLASMA NOVA")
        case .orbitalStrike: return ar ? "ضربة مدارية" : L.tr("ORBITAL STRIKE")
        case .homingSwarm: return ar ? "سرب ملاحِق" : L.tr("HOMING SWARM")
        case .blackHole: return ar ? "ثقب أسود" : L.tr("BLACK HOLE")
        case .overdrive: return ar ? "أوفردرايف" : L.tr("OVERDRIVE")
        case .shieldAura: return ar ? "هالة الدرع" : L.tr("SHIELD AURA")
        }
    }
    var line: String {
        let ar = L.lang == .ar
        switch self {
        case .chainLightning: return ar ? "كل إصابة تقفز على درونين" : L.tr("Every hit jumps to two more drones")
        case .timeSlow: return ar ? "الأعداء يبطؤون، إنت لا" : L.tr("Enemies slow down, you don't")
        case .plasmaNova: return ar ? "موجة تحرق كل اللي حواليك" : L.tr("A blast wave burns everything around you")
        case .orbitalStrike: return ar ? "أشعة من السما على الأعداء" : L.tr("Beams from orbit hit your enemies")
        case .homingSwarm: return ar ? "كل طلقة صواريخ ملاحِقة" : L.tr("Every shot becomes homing rockets")
        case .blackHole: return ar ? "ثقب يسحب الأعداء ويسحقهم" : L.tr("A singularity pulls enemies in and crushes them")
        case .overdrive: return ar ? "رمي أسرع وضرر أكبر" : L.tr("Faster fire and more damage")
        case .shieldAura: return ar ? "ما تتأذى" : L.tr("You take no damage")
        }
    }
    var symbol: String {
        switch self {
        case .chainLightning: return "bolt.fill"
        case .timeSlow: return "hourglass"
        case .plasmaNova: return "sun.max.fill"
        case .orbitalStrike: return "scope"
        case .homingSwarm: return "paperplane.fill"
        case .blackHole: return "circle.dotted.circle"
        case .overdrive: return "flame.fill"
        case .shieldAura: return "shield.lefthalf.filled"
        }
    }
    var hex: UInt32 {
        switch self {
        case .chainLightning: return 0x7FE8FF
        case .timeSlow: return 0x8A7CFF
        case .plasmaNova: return 0xFF7A3D
        case .orbitalStrike: return 0xFF3B5C
        case .homingSwarm: return 0xFFC13D
        case .blackHole: return 0xB04CFF
        case .overdrive: return 0xFF4F7B
        case .shieldAura: return 0x3DF5FF
        }
    }
    /// Seconds it lasts (instant ones keep a short visible timer while their effect plays out).
    var duration: Double {
        switch self {
        case .plasmaNova: return 2.5
        case .orbitalStrike: return 4.5
        case .blackHole: return 5
        case .timeSlow: return 6
        default: return 10
        }
    }

    /// Next ability: random, never the same as the last one.
    static func next(after last: Ability28?, roll: Double) -> Ability28 {
        let pool = allCases.filter { $0 != last }
        let i = min(pool.count - 1, max(0, Int(roll * Double(pool.count))))
        return pool[i]
    }
}

/// Kill counting, one ability at a time. The clock is the match clock passed in by the caller (it stops while
/// paused because the game loop does not run then).
struct KillStreak28: Equatable {
    static let every = 10
    private(set) var kills = 0            // towards the next ability (0...10)
    private(set) var active: Ability28?
    private(set) var left: Double = 0     // seconds left of the active one
    private(set) var last: Ability28?
    private(set) var granted = 0

    var progress: Double { Double(min(kills, Self.every)) / Double(Self.every) }
    var timerFrac: Double { active.map { left / max(0.1, $0.duration) } ?? 0 }
    /// Ready but waiting for the current ability to end.
    var pending: Bool { kills >= Self.every && active != nil }

    /// A kill. Returns the ability granted now (nil while one is still running: the meter stays full and the next one
    /// starts when it ends — never two at once, never twice for one kill).
    mutating func kill(roll: Double) -> Ability28? {
        kills = min(Self.every, kills + 1)
        return grantIfReady(roll: roll)
    }

    /// Advance the timer. Returns (the ability that just ended, the one granted after it).
    mutating func tick(_ dt: Double, roll: Double) -> (ended: Ability28?, granted: Ability28?) {
        guard let a = active else { return (nil, nil) }
        left -= max(0, dt)
        guard left <= 0 else { return (nil, nil) }
        active = nil
        left = 0
        return (a, grantIfReady(roll: roll))
    }

    private mutating func grantIfReady(roll: Double) -> Ability28? {
        guard active == nil, kills >= Self.every else { return nil }
        let a = Ability28.next(after: last, roll: roll)
        active = a
        left = a.duration
        last = a
        kills = 0
        granted += 1
        return a
    }

    /// The player went down: the streak and any running ability end.
    mutating func playerDown() { kills = 0; active = nil; left = 0 }
    /// Match over / leave / restart: nothing carries over.
    mutating func clear() { kills = 0; active = nil; left = 0; last = nil; granted = 0 }
}

// MARK: - Straight hitscan (owner: shots go 100% straight down the crosshair, even at 30 m / 100 m)

enum Straight28 {
    /// No drop, no drift: the target is tested where it really is.
    static func testPoint(_ target: SIMD3<Float>) -> SIMD3<Float> { target }
    /// The hit direction is the crosshair (camera forward) itself; only multi-pellet weapons spread.
    static func cone(pellets: Int, spread: Float) -> Float { pellets > 1 ? spread : 0 }
    /// Where the beam ends: on the crosshair ray at the hit distance (or far down the ray on a miss).
    static let missLength: Float = 120
    static func end(origin o: SIMD3<Float>, dir d: SIMD3<Float>, hit t: Float?) -> SIMD3<Float> {
        o + simd_normalize(d) * (t ?? missLength)
    }
    /// Distance of a point from the crosshair ray (0 = exactly on it).
    static func offRay(_ p: SIMD3<Float>, origin o: SIMD3<Float>, dir d: SIMD3<Float>) -> Float {
        let n = simd_normalize(d)
        let v = p - o
        return simd_length(v - n * simd_dot(v, n))
    }
    /// Tracer speed (m/s): effectively instant across a room and at 100 m.
    static let tracerSpeed: Float = 2_400
}

// MARK: - In-match callouts ("Move forward", "Behind you!", "Enemy on your right / left")

enum Callout28: String, CaseIterable, Equatable {
    case behind, right, left, forward
    var text: String {
        let ar = L.lang == .ar
        switch self {
        case .behind: return ar ? "انتبه — وراك!" : L.tr("Watch out — behind you!")
        case .right: return ar ? "عدو على يمينك" : L.tr("Enemy on your right")
        case .left: return ar ? "عدو على يسارك" : L.tr("Enemy on your left")
        case .forward: return ar ? "تقدّم لقدّام" : L.tr("Move forward")
        }
    }
    /// What is spoken (on-device speech; English or Arabic voice).
    var spoken: String { text.replacingOccurrences(of: "—", with: ",") }
    /// Arrow direction in screen degrees (0 = up/ahead, 90 = right).
    var arrowDegrees: Double {
        switch self {
        case .behind: return 180
        case .right: return 90
        case .left: return -90
        case .forward: return 0
        }
    }
    var priority: Int {
        switch self {
        case .behind: return 3
        case .right, .left: return 2
        case .forward: return 1
        }
    }

    /// The zone of a threat at `angle` (radians, 0 = ahead, + = right) and distance.
    static func zone(angle a: Double, distance d: Float) -> Callout28? {
        let deg = abs(a) * 180 / .pi
        if deg >= 125 { return d < 7 ? .behind : (a > 0 ? .right : .left) }
        if deg >= 50 { return a > 0 ? .right : .left }
        return nil
    }

    /// The callout to give now, if any: the most urgent zone; "Move forward" when every enemy is far ahead.
    static func pick(threats: [(angle: Double, distance: Float)], farAhead: Float = 9) -> Callout28? {
        var best: Callout28?
        for t in threats { if let z = zone(angle: t.angle, distance: t.distance), z.priority > (best?.priority ?? 0) { best = z } }
        if best != nil { return best }
        if !threats.isEmpty && threats.allSatisfy({ $0.distance > farAhead && abs($0.angle) < 0.6 }) { return .forward }
        return nil
    }
}

/// Spacing so callouts never chatter: one every `gap` seconds, the same one again only after `repeatGap`.
struct CalloutGate28: Equatable {
    var gap: Double = 2.2
    var repeatGap: Double = 6
    private(set) var lastAt: Double = -100
    private(set) var lastKind: [String: Double] = [:]
    mutating func allow(_ c: Callout28, now: Double) -> Bool {
        guard now - lastAt >= gap else { return false }
        if let t = lastKind[c.rawValue], now - t < repeatGap { return false }
        lastAt = now
        lastKind[c.rawValue] = now
        return true
    }
}

/// First-time short training flow (callouts + arrows), shown once; Settings › Help can replay it.
enum Training28 {
    static let key = "lumo.training28.seen"
    static func shouldShow(uiTest: Bool, online: Bool, calloutsOn: Bool, defaults: UserDefaults = .standard) -> Bool {
        !uiTest && !online && calloutsOn && !defaults.bool(forKey: key)
    }
    static func markSeen(_ d: UserDefaults = .standard) { d.set(true, forKey: key) }
    static func reset(_ d: UserDefaults = .standard) { d.removeObject(forKey: key) }
    struct Step: Equatable { let callout: Callout28; let hintEN: String; let hintAR: String }
    static let steps: [Step] = [
        Step(callout: .forward, hintEN: "Take a step forward — enemies come from the portal ahead.", hintAR: "خطوة لقدّام — الأعداء يطلعون من البوابة قدّامك."),
        Step(callout: .left, hintEN: "A red arrow points to an enemy off screen. Turn left.", hintAR: "السهم الأحمر يأشّر على عدو برّه الشاشة. لف يسار."),
        Step(callout: .right, hintEN: "Now one on your right. Turn right.", hintAR: "هسه واحد على يمينك. لف يمين."),
        Step(callout: .behind, hintEN: "The edge glows red when something is behind you. Turn around!", hintAR: "الحافة تضوي أحمر إذا اكو شي وراك. لف لورا!"),
    ]
    static let stepSeconds: Double = 2.6
}

// MARK: - HUD layout editor (every element: move, resize, opacity; per device size)

enum HUDElement28: String, CaseIterable, Identifiable, Codable {
    case fire, fireLeft, aim, zoom, reload, ammo, health, pause, score, gadget, ability, emote, radar
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .fire: return ar ? "زر الرمي" : L.tr("Fire")
        case .fireLeft: return ar ? "رمي يسار" : L.tr("Left fire")
        case .aim: return ar ? "تنشين" : L.tr("Aim")
        case .zoom: return ar ? "تقريب" : L.tr("Zoom")
        case .reload: return ar ? "شحن" : L.tr("Recharge")
        case .ammo: return ar ? "الشحنة" : L.tr("Ammo")
        case .health: return ar ? "الصحة" : L.tr("Health")
        case .pause: return ar ? "إيقاف" : L.tr("Pause")
        case .score: return ar ? "النقاط" : L.tr("Score")
        case .gadget: return ar ? "أداة" : L.tr("Gadget")
        case .ability: return ar ? "قدرة" : L.tr("Ability")
        case .emote: return ar ? "حركات" : L.tr("Emotes")
        case .radar: return ar ? "رادار" : L.tr("Radar")
        }
    }
    var symbol: String {
        switch self {
        case .fire, .fireLeft: return "scope"
        case .aim: return "viewfinder"
        case .zoom: return "plus.magnifyingglass"
        case .reload: return "arrow.triangle.2.circlepath"
        case .ammo: return "battery.75percent"
        case .health: return "heart.fill"
        case .pause: return "pause.fill"
        case .score: return "number"
        case .gadget: return "cube.transparent"
        case .ability: return "bolt.circle.fill"
        case .emote: return "face.smiling"
        case .radar: return "dot.radiowaves.left.and.right"
        }
    }
}

/// One element's change from its default spot: centre as a fraction of the screen (nil = default), size and opacity.
struct HUDTweak28: Codable, Equatable {
    var cx: Double? = nil
    var cy: Double? = nil
    var scale: Double = 1
    var opacity: Double = 1
    static let minScale = 0.6, maxScale = 1.8, minOpacity = 0.25
    func clamped() -> HUDTweak28 {
        var t = self
        t.scale = min(Self.maxScale, max(Self.minScale, scale))
        t.opacity = min(1, max(Self.minOpacity, opacity))
        if let x = cx { t.cx = min(1, max(0, x)) }
        if let y = cy { t.cy = min(1, max(0, y)) }
        return t
    }
}

enum HUDLayout28 {
    /// Layouts are kept per screen size (an iPhone and an iPad, or two iPhones, never share one).
    static func deviceKey(_ s: CGSize) -> String {
        let w = Int(max(s.width, s.height).rounded()), h = Int(min(s.width, s.height).rounded())
        return "\(w)x\(h)"
    }
    static func key(_ e: HUDElement28, screen: CGSize) -> String { deviceKey(screen) + "." + e.rawValue }

    /// The element's rect after its tweak, kept inside the safe area.
    static func apply(_ base: CGRect, tweak t0: HUDTweak28?, screen: CGSize, safe: CGRect) -> CGRect {
        guard let t = t0?.clamped() else { return base }
        let w = base.width * CGFloat(t.scale), h = base.height * CGFloat(t.scale)
        var c = CGPoint(x: base.midX, y: base.midY)
        if let x = t.cx { c.x = CGFloat(x) * screen.width }
        if let y = t.cy { c.y = CGFloat(y) * screen.height }
        return clamp(CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h), to: safe)
    }

    static func clamp(_ r: CGRect, to safe: CGRect) -> CGRect {
        var o = r.origin
        o.x = min(max(o.x, safe.minX), max(safe.minX, safe.maxX - r.width))
        o.y = min(max(o.y, safe.minY), max(safe.minY, safe.maxY - r.height))
        return CGRect(origin: o, size: r.size)
    }

    /// Snap a centre to the screen's centre lines and thirds, and to other elements' centres, within `tol` points.
    /// Returns the snapped point and the guide lines that matched (x values, y values).
    static func snap(_ p: CGPoint, screen: CGSize, others: [CGRect], tol: CGFloat = 8) -> (CGPoint, [CGFloat], [CGFloat]) {
        var xs: [CGFloat] = [screen.width / 2, screen.width / 3, screen.width * 2 / 3]
        var ys: [CGFloat] = [screen.height / 2, screen.height / 3, screen.height * 2 / 3]
        for o in others { xs.append(o.midX); ys.append(o.midY) }
        var q = p
        var gx: [CGFloat] = [], gy: [CGFloat] = []
        if let x = xs.min(by: { abs($0 - p.x) < abs($1 - p.x) }), abs(x - p.x) <= tol { q.x = x; gx.append(x) }
        if let y = ys.min(by: { abs($0 - p.y) < abs($1 - p.y) }), abs(y - p.y) <= tol { q.y = y; gy.append(y) }
        return (q, gx, gy)
    }

    /// Push `r` out of every rect it overlaps (shortest way out, a few passes), staying inside `safe`.
    static func resolve(_ r: CGRect, others: [CGRect], safe: CGRect, gap: CGFloat = 4) -> CGRect {
        var out = clamp(r, to: safe)
        for _ in 0..<6 {
            guard let o = others.first(where: { $0.insetBy(dx: -gap, dy: -gap).intersects(out) }) else { break }
            let oo = o.insetBy(dx: -gap, dy: -gap)
            let moves: [CGPoint] = [
                CGPoint(x: oo.minX - out.maxX, y: 0), CGPoint(x: oo.maxX - out.minX, y: 0),
                CGPoint(x: 0, y: oo.minY - out.maxY), CGPoint(x: 0, y: oo.maxY - out.minY),
            ]
            var best: CGRect?
            for m in moves.sorted(by: { hypot($0.x, $0.y) < hypot($1.x, $1.y) }) {
                let cand = out.offsetBy(dx: m.x, dy: m.y)
                if safe.contains(cand) { best = cand; break }
            }
            out = best ?? clamp(out.offsetBy(dx: moves[0].x, dy: 0), to: safe)
        }
        return out
    }

    /// True when no two rects overlap.
    static func noOverlaps(_ rs: [CGRect]) -> Bool {
        for i in rs.indices { for j in rs.indices where j > i { if rs[i].intersects(rs[j]) { return false } } }
        return true
    }
}

// MARK: - Spark packs (owner: more options — $9.99, $14.99, $19.99, $49.99, $99.99)

enum SparkPacks28 {
    static let p6500 = "com.irqus.lumotag.sparks.6500"
    static let p10000 = "com.irqus.lumotag.sparks.10000"
    static let p14000 = "com.irqus.lumotag.sparks.14000"
    static let p37500 = "com.irqus.lumotag.sparks.37500"
    static let p80000 = "com.irqus.lumotag.sparks.80000"
    /// Every pack in shop order (the build-8 three first).
    static var all: [String] { [PurchaseIDs.sparks500, PurchaseIDs.sparks1200, PurchaseIDs.sparks3000, p6500, p10000, p14000, p37500, p80000] }
    static let newPacks: [String] = [p6500, p10000, p14000, p37500, p80000]
    static func sparks(_ id: String) -> Int {
        switch id {
        case p6500: return 6_500
        case p10000: return 10_000
        case p14000: return 14_000
        case p37500: return 37_500
        case p80000: return 80_000
        default: return 0
        }
    }
    static func usd(_ id: String) -> Double {
        switch id {
        case PurchaseIDs.sparks500: return 0.99
        case PurchaseIDs.sparks1200: return 1.99
        case PurchaseIDs.sparks3000: return 4.99
        case p6500: return 9.99
        case p10000: return 14.99
        case p14000: return 19.99
        case p37500: return 49.99
        case p80000: return 99.99
        default: return 0
        }
    }
    static func fallbackPrice(_ id: String) -> String { String(format: "$%.2f", usd(id)) }
    /// Bonus over the $0.99 rate (500 per $0.99), shown as "+30% BONUS".
    static func bonusPercent(_ id: String) -> Int {
        let n = Double(PurchaseIDs.sparks(for: id)), p = usd(id)
        guard n > 0, p > 0 else { return 0 }
        let base = 500.0 / 0.99
        return max(0, Int(((n / p) / base - 1) * 100 + 0.5))
    }
}

// MARK: - Theme concepts (owner picks one of the five mockups; applying it is one line: ThemeConcept28.active)

enum ThemeConcept28: String, CaseIterable, Identifiable {
    case classic, neonCyber, deepSpace, goldenAncient, holoArcade, darkOps
    var id: String { rawValue }
    var name: String {
        switch self {
        case .classic: return "Classic"
        case .neonCyber: return "Neon Cyber-Babylon"
        case .deepSpace: return "Deep-Space Nebula"
        case .goldenAncient: return "Golden Ancient-Tech"
        case .holoArcade: return "Holographic Arcade"
        case .darkOps: return "Dark Ops Crimson"
        }
    }
    /// Accent, second accent, panel and backdrop colours.
    var palette: (accent: UInt32, accent2: UInt32, panel: UInt32, deep: UInt32) {
        switch self {
        case .classic: return (0x3DF5FF, 0xFF4FD8, 0x12142B, 0x03050F)
        case .neonCyber: return (0x00F0FF, 0xFF2BD6, 0x140A26, 0x05020E)
        case .deepSpace: return (0x7FE0D8, 0xC88BFF, 0x161A33, 0x070818)
        case .goldenAncient: return (0xFFC34A, 0x2F6BFF, 0x2A1E10, 0x120A04)
        case .holoArcade: return (0x7DF9C6, 0xFFA8D8, 0x2B2550, 0x1A1440)
        case .darkOps: return (0xFF2E3E, 0xC8C8D0, 0x141416, 0x070708)
        }
    }
    /// Not applied in build 28 (owner chooses first); the menus read this when it is set.
    static var active: ThemeConcept28 = .classic
}

// MARK: - First-launch language list: fixed order, nothing moves when one is picked

enum LangGrid28 {
    /// Positions never depend on the highlighted language (no RTL flip of the grid, no re-sorting).
    static func order() -> [Lang] { Lang.allCases }
}

// MARK: - HUD layout: defaults for the build-28 elements + the player's tweaks applied to the minimal HUD

struct HUDExtras28: Equatable {
    var ability: CGRect
    var emote: CGRect
    var radar: CGRect

    static func make(_ l: MinimalHUDLayout) -> HUDExtras28 {
        let ability = CGRect(x: l.pause.maxX + 12, y: l.pause.minY - 4, width: 42, height: 42)
        let emote = CGRect(x: l.aim.midX < 400 ? l.aim.maxX + 18 : l.aim.minX - 18 - 36, y: l.aim.midY - 18, width: 36, height: 36)
        let radar = CGRect(x: l.pause.minX + 12, y: l.pause.maxY + 18, width: 56, height: 56)
        return HUDExtras28(ability: ability, emote: emote, radar: radar)
    }
}

extension HUDLayout28 {
    /// Default rect of every element on this screen (what Reset goes back to).
    static func defaults(_ l: MinimalHUDLayout) -> [HUDElement28: CGRect] {
        let x = HUDExtras28.make(l)
        var d: [HUDElement28: CGRect] = [
            .fire: l.fire, .aim: l.aim, .zoom: l.zoom, .reload: l.reload, .ammo: l.ammo, .health: l.health,
            .pause: l.pause, .score: l.score, .ability: x.ability, .emote: x.emote, .radar: x.radar,
        ]
        d[.fireLeft] = l.fireLeft ?? CGRect(x: l.aim.midX - l.aim.width * 0.42, y: l.aim.minY - l.aim.width * 0.84 - 10, width: l.aim.width * 0.84, height: l.aim.width * 0.84)
        d[.gadget] = l.gadget ?? CGRect(x: l.fire.minX - 16 - 50, y: l.fire.midY - 25, width: 50, height: 50)
        return d
    }

    /// Every element's rect with the saved tweaks for this screen.
    static func rects(_ l: MinimalHUDLayout, screen: CGSize, safe: CGRect, tweaks: [String: HUDTweak28]) -> [HUDElement28: CGRect] {
        var out: [HUDElement28: CGRect] = [:]
        for (e, r) in defaults(l) { out[e] = apply(r, tweak: tweaks[key(e, screen: screen)], screen: screen, safe: safe) }
        return out
    }

    static func opacity(_ e: HUDElement28, screen: CGSize, tweaks: [String: HUDTweak28]) -> Double {
        tweaks[key(e, screen: screen)]?.clamped().opacity ?? 1
    }

    /// The minimal HUD layout with the player's tweaks applied (the match draws from this, so the editor is exact).
    static func tweaked(_ l: MinimalHUDLayout, screen: CGSize, safe: CGRect, tweaks: [String: HUDTweak28]) -> MinimalHUDLayout {
        guard !tweaks.isEmpty else { return l }
        let r = rects(l, screen: screen, safe: safe, tweaks: tweaks)
        var o = l
        o.fire = r[.fire] ?? l.fire
        o.aim = r[.aim] ?? l.aim
        o.zoom = r[.zoom] ?? l.zoom
        o.reload = r[.reload] ?? l.reload
        o.ammo = r[.ammo] ?? l.ammo
        o.health = r[.health] ?? l.health
        o.pause = r[.pause] ?? l.pause
        o.score = r[.score] ?? l.score
        if l.fireLeft != nil { o.fireLeft = r[.fireLeft] }
        if l.gadget != nil { o.gadget = r[.gadget] }
        return o
    }

    /// Safe rect inside the full screen (insets + a small margin).
    static func safeRect(screen: CGSize, insets: (top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat)) -> CGRect {
        CGRect(x: insets.left + 4, y: insets.top + 2, width: max(10, screen.width - insets.left - insets.right - 8), height: max(10, screen.height - insets.top - insets.bottom - 4))
    }
}

// MARK: - Daily spin (build 28): how a result is celebrated

enum SpinOutcome28: Equatable {
    /// A rare-or-better slice: full celebration, the reward flies to the counter.
    case bigWin
    /// A normal reward.
    case win
    /// A normal reward that stopped right next to a rare slice: "So close! Try again tomorrow".
    case nearMiss(rareIndex: Int)

    static func of(_ i: Int, count n: Int = SpinReward.wheel.count) -> SpinOutcome28 {
        guard n > 0, i >= 0, i < n else { return .win }
        if SpinReward.percent(i) <= 10 { return .bigWin }
        for j in [(i + 1) % n, (i - 1 + n) % n] where SpinReward.percent(j) <= 5 { return .nearMiss(rareIndex: j) }
        return .win
    }

    /// Spin length and turns: long ease-out so the last slices crawl past the pointer.
    static let duration: Double = 4.8
    static let turns = 6
    /// The overshoot (degrees, back up against the spin) on a near miss: the wheel creeps toward the rare slice,
    /// then settles back, so it really looks like it almost made it.
    static func creep(_ o: SpinOutcome28, sweep: Double) -> Double {
        if case .nearMiss = o { return sweep * 0.42 }
        return 0
    }
}

// MARK: - Armory (build 28): weapon families for the category bar

enum ArmoryCat28: String, CaseIterable, Identifiable {
    case all, sidearms, rifles, heavy, precision, exotic
    var id: String { rawValue }
    var name: String {
        let ar = L.lang == .ar
        switch self {
        case .all: return ar ? "الكل" : L.tr("All")
        case .sidearms: return ar ? "مسدسات" : L.tr("Sidearms")
        case .rifles: return ar ? "بنادق" : L.tr("Rifles")
        case .heavy: return ar ? "ثقيلة" : L.tr("Heavy")
        case .precision: return ar ? "دقة" : L.tr("Precision")
        case .exotic: return ar ? "غريبة" : L.tr("Exotic")
        }
    }
    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .sidearms: return "bolt.fill"
        case .rifles: return "wave.3.right"
        case .heavy: return "flame.fill"
        case .precision: return "scope"
        case .exotic: return "sparkles"
        }
    }
    static func of(_ a: Archetype27) -> ArmoryCat28 {
        switch a {
        case .blaster, .stun: return .sidearms
        case .heavyBlaster, .beam, .cryo: return .rifles
        case .plasma, .gauntlet, .maul, .smart: return .heavy
        case .railgun, .bow: return .precision
        case .disc, .blade, .gravity: return .exotic
        }
    }
    func contains(_ b: Blaster) -> Bool { self == .all || ArmoryCat28.of(b.arch) == self }
    /// Every weapon sits in exactly one family; the bar shows all of them, highest rarity first inside a family.
    static func list(_ c: ArmoryCat28, from all: [Blaster] = Blaster.all) -> [Blaster] {
        all.filter { c.contains($0) }.sorted { ($0.rarity.rawValue, $0.unlockLevel) < ($1.rarity.rawValue, $1.unlockLevel) }
    }
}

extension ProfileStore {
    /// Build 28: unlock a weapon before its level with Sparks (asks first in the UI).
    @discardableResult
    func unlockEarly(_ b: Blaster) -> Bool {
        let cost = Arsenal28.earlyPrice(b)
        guard !isUnlocked(b), profile.sparks >= cost else { return false }
        var p = profile
        p.sparks -= cost
        p.ownedWeapons28.append(b.id)
        profile = p
        return true
    }
    func ownsEmote(_ e: Emote28) -> Bool { profile.ownedEmotes28.contains(e.rawValue) }
    func canUnlockEmote(_ e: Emote28) -> Bool { !ownsEmote(e) && level >= e.unlockLevel && profile.sparks >= e.price }
    @discardableResult
    func buyEmote(_ e: Emote28) -> Bool {
        guard canUnlockEmote(e) else { return false }
        var p = profile
        p.sparks -= e.price
        p.ownedEmotes28.append(e.rawValue)
        if p.emoteSlots28.count < Emote28.maxSlots { p.emoteSlots28.append(e.rawValue) }
        profile = p
        return true
    }
    /// On the wheel or off it (the wheel holds up to four; it never goes empty).
    func toggleEmoteSlot(_ e: Emote28) {
        guard ownsEmote(e) else { return }
        var p = profile
        if let i = p.emoteSlots28.firstIndex(of: e.rawValue) {
            if p.emoteSlots28.count > 1 { p.emoteSlots28.remove(at: i) }
        } else {
            if p.emoteSlots28.count >= Emote28.maxSlots { p.emoteSlots28.removeFirst() }
            p.emoteSlots28.append(e.rawValue)
        }
        profile = p
    }
}
