import Foundation
import CoreGraphics
import simd

// Build 29 (owner 2026-12-29: "when I toggle over weapons, they don't show the same weapons"). Every screen that
// draws a weapon resolves it through one key: the weapon's own gear design (w_<id>). The old `model` field is only
// size / grip metadata borrowed from a base mesh and must never decide what is drawn.

extension Blaster {
    /// The design key that is drawn for this weapon everywhere (stage, Inspect, thumbnails, match viewmodel, HUD).
    var stageKey: String { gearKey }
    /// True when this weapon has a design of its own (all 26 do; tests keep it that way).
    var hasOwnDesign: Bool { GearCatalog.design("w_" + id) != nil }
}

extension WeaponSkin {
    /// Build 29: finishes in the order you unlock them (Lv 1, 2, 4, 6, 8, 10, 11, 13, 14, 17, 20), then the Babylon
    /// Shop finishes, then the Pro sets. Build 28 listed them in catalogue order (Lv 4, 6, 8, 10, 14, 20, 11, 13).
    static var unlockOrder: [WeaponSkin] {
        let free = all.filter { $0.product == nil }.enumerated().sorted { a, b in
            a.element.unlockLevel != b.element.unlockLevel ? a.element.unlockLevel < b.element.unlockLevel : a.offset < b.offset
        }.map(\.element)
        let shop = all.filter { $0.product != nil }
        return free + shop + ProCatalog.finishes
    }
}

/// Build 29 theme: "Desert sunset ziggurat" (owner picked mockup 7 on 2026-12-29). Menus only; the in-match HUD keeps
/// its dark readable plates and only takes the accents.
enum Sunset29 {
    // build 30: the accent formerly called teal is signal amber; the rest is charcoal + brass hairlines
    // build 33 Obsidian & Gold (b30 values: teal 0xE8A93E, tealDeep 0xA86E1C, amber 0xFFB547, ember 0xFF7A2F,
    // gold 0xE2B04A, bronze 0x8A5A2B, panels 0x1A1815 / 0x0D0C0B, violet 0x4A2A6A)
    static let teal: UInt32 = 0xD4AF5A
    static let tealDeep: UInt32 = 0x8A6A2E
    static let amber: UInt32 = 0xE6C574
    static let ember: UInt32 = 0xC9963E
    static let gold: UInt32 = 0xD4AF5A
    static let bronze: UInt32 = 0x6E5428
    static let panelTop: UInt32 = 0x1A1A1E
    static let panelBottom: UInt32 = 0x0C0C0E
    static let violet: UInt32 = 0x2A2622
    /// Drifting sand: count by power state (none when Battery saver / Reduce Motion / snapshots).
    static func sandCount(saver: Bool, reduceMotion: Bool) -> Int { 0 }   // build 30: no drifting particles (perf + premium)
}

extension Blaster {
    /// Build 29: the one-line "how it fires" text for THIS weapon. The 12 build-28 weapons borrow a firing rule, and
    /// build 28 showed the borrowed weapon's text (Tiamat Arc Thrower read "A crescent disc that bounces...").
    var kindLine: String {
        let ar = L.lang == .ar
        switch id {
        case "arc": return ar ? "أقواس برق تقفز على درونين ثانيين." : L.tr("Lightning arcs that jump to two more drones.")
        case "scatter": return ar ? "مروحة من تسع كرات ضوء، أقوى من قريب." : L.tr("A fan of nine light pellets, strongest up close.")
        case "pulse": return ar ? "رشقات نبض من ثلاث طلقات لازوردية." : L.tr("Three-round pulse bursts of lapis bolts.")
        case "twin": return ar ? "مسدسين يرمون بالتناوب، اضغط أو ثبّت." : L.tr("Two blasters firing in turn; tap or hold.")
        case "prism": return ar ? "شعاع موشور يبرّد ويبطّئ كل اللي يلمسه." : L.tr("A prism ray that chills and slows what it touches.")
        case "comet": return ar ? "منجل ضوء يكنس كل اللي قريب منك." : L.tr("A glaive of light that sweeps everything close.")
        case "discl": return ar ? "يقذف أقراص الزقورة وترتد على درونين ثانيين." : L.tr("Launches ziggurat discs that bounce to two more drones.")
        case "swarm": return ar ? "خليّة صواريخ صغيرة تلاحق أقرب الدرونات." : L.tr("A hive of mini-rockets that home on the nearest drones.")
        default: return arch.line
        }
    }
}

// MARK: - HUD layout: one saved layout per screen size, shared by every mode (owner: it reset in another mode)

extension HUDLayout28 {
    /// Screen keys saved in the tweaks ("956x440", ...).
    static func savedScreens(_ tweaks: [String: HUDTweak28]) -> Set<String> {
        Set(tweaks.keys.compactMap { $0.split(separator: ".").first.map(String.init) })
    }
    /// Build 29: the tweaks for THIS screen. An exact size match first; otherwise the saved screen of the same
    /// shape closest in size (within 24 pt each side), so a few points of difference between the editor's and a
    /// match's measured screen (sheet vs full screen, Stage Manager, an iOS update) never drop the layout.
    static func resolved(_ tweaks: [String: HUDTweak28], screen: CGSize) -> [String: HUDTweak28] {
        guard !tweaks.isEmpty else { return tweaks }
        let want = deviceKey(screen)
        let screens = savedScreens(tweaks)
        if screens.contains(want) { return tweaks }
        let w = max(screen.width, screen.height), h = min(screen.width, screen.height)
        let near = screens.compactMap { k -> (String, CGFloat)? in
            let p = k.split(separator: "x").compactMap { Double($0) }
            guard p.count == 2 else { return nil }
            let dw = abs(CGFloat(p[0]) - w), dh = abs(CGFloat(p[1]) - h)
            return dw <= 24 && dh <= 24 ? (k, dw + dh) : nil
        }.min { $0.1 < $1.1 }
        guard let from = near?.0 else { return tweaks }
        var out = tweaks
        for (k, v) in tweaks where k.hasPrefix(from + ".") { out[want + k.dropFirst(from.count)] = v }
        return out
    }
    /// True when the player saved a layout for this screen (party HUD then uses the same rects).
    static func hasLayout(_ tweaks: [String: HUDTweak28], screen: CGSize) -> Bool {
        savedScreens(resolved(tweaks, screen: screen)).contains(deviceKey(screen))
    }
}

// MARK: - Hits match what you see (owner: "sometimes I shoot them and they don't get damaged")

/// Build 29 hit test: a ray against the target's visible box (its model bounds in its own frame, scaled and turned
/// with it), padded a little and more with distance so a crosshair on the model always counts.
enum HitBox29 {
    /// Extra margin (metres) around the visible box: 3 cm up close, growing ~4 mm per metre (≈0.43 m at 100 m).
    static func pad(distance: Float, assist: Float = 1) -> Float { (0.03 + 0.004 * max(0, distance)) * max(0.6, assist) }
    /// Entry distance along the ray, or nil. `center` / `rotation` / `scale` place the box (bmin...bmax, local).
    static func ray(origin o: SIMD3<Float>, dir d0: SIMD3<Float>, center: SIMD3<Float>, rotation q: simd_quatf, scale s: Float,
                    min bmin: SIMD3<Float>, max bmax: SIMD3<Float>, pad: Float) -> Float? {
        let d = simd_normalize(d0)
        let inv = q.inverse
        let lo = inv.act(o - center) / max(0.001, s)
        let ld = inv.act(d) / max(0.001, s)
        let p = pad / max(0.001, s)
        let mn = bmin - SIMD3<Float>(repeating: p), mx = bmax + SIMD3<Float>(repeating: p)
        var t0: Float = -.infinity, t1: Float = .infinity
        for i in 0..<3 {
            if abs(ld[i]) < 1e-7 {
                if lo[i] < mn[i] || lo[i] > mx[i] { return nil }
            } else {
                var a = (mn[i] - lo[i]) / ld[i], b = (mx[i] - lo[i]) / ld[i]
                if a > b { swap(&a, &b) }
                t0 = Swift.max(t0, a); t1 = Swift.min(t1, b)
                if t0 > t1 { return nil }
            }
        }
        if t1 < 0 { return nil }
        // local t is in units of ld (scaled by 1/s), which equals world distance along d
        return Swift.max(0, t0)
    }
    /// Build 29: enemies read bigger (owner: the ones he kills are too small). Drones and robots ×1.7 of the model
    /// size (was 1.3), bosses stay ×1.3. Distances are unchanged (spawn 5–8 m, hold ≥ 4 m from build 27).
    static let droneScale: Float = 1.7
    static let bossScale: Float = 1.3
    /// A target is hittable as soon as it is visibly there (build 28 waited until it had grown to 60 %).
    static let minSpawn: Float = 0.15
    /// The real room only stops a shot at a drone that is hiding behind real cover; everything else you can see on
    /// screen is drawn over the walls (no occlusion), so it can be hit (build 28 dropped hits behind any wall/plane).
    static func wallBlocks(hiding: Bool, wallDistance: Float, targetDistance: Float) -> Bool { hiding && wallDistance < targetDistance }
}

// MARK: - First-person motion (owner: holding and shooting did not feel real)

/// Build 29 per-weapon recoil: how far the gear kicks back / up and turns, by archetype and the weapon's recoil.
/// Pure so the tests can check every weapon kicks and every kick settles.
struct Recoil29: Equatable {
    var back: Float      // metres toward the camera
    var up: Float        // metres up
    var pitch: Float     // radians muzzle up
    var yaw: Float       // radians side jitter (random sign)
    var roll: Float      // radians
    static func profile(_ b: Blaster) -> Recoil29 {
        let r = max(0.15, Float(b.recoil))
        var p = Recoil29(back: 0.010 + 0.012 * r, up: 0.002 + 0.003 * r, pitch: 0.035 + 0.05 * r, yaw: 0.012 + 0.012 * r, roll: 0.01 + 0.02 * r)
        switch b.arch {
        case .railgun, .bow: p.back *= 1.6; p.pitch *= 1.5            // one heavy release
        case .plasma, .gravity, .maul: p.back *= 1.4; p.up *= 1.6; p.pitch *= 1.3
        case .beam, .cryo: p.back *= 0.35; p.pitch *= 0.3; p.yaw *= 0.5  // continuous ray: a hum, not a kick
        case .gauntlet: p.back *= 1.3; p.roll *= 1.8
        case .blade: p.back *= 0.5; p.yaw *= 3; p.roll *= 2.5           // a sweep, not a kick
        case .smart: p.up *= 1.8; p.pitch *= 1.2
        default: break
        }
        return p
    }
    /// Critically damped spring step (no overshoot snapping): returns (value, velocity).
    static func spring(_ x: Float, _ v: Float, target: Float, omega: Float, dt: Float) -> (Float, Float) {
        let f = 1 + 2 * dt * omega, oo = omega * omega
        let hoo = dt * oo, hhoo = dt * hoo
        let det = 1 / (f + hhoo)
        let nx = (f * x + dt * v + hhoo * target) * det
        let nv = (v + hoo * (target - x)) * det
        return (nx, nv)
    }
}
