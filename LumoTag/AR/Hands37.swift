import Foundation
import RealityKit
import simd
import UIKit

/// Build 37: first-person gloved hands holding the weapon (owner's top request). The arms are baked offline per v3
/// gun (hands37/bake37.py, the build-32 CC0 rig fitted to each v3 grip) in the gun's own metre frame, so they are
/// children of the gun and move with every kick, sway, reload, inspect, switch and dodge below.
///   hand_r          right arm (grip hand) without the index finger
///   idx_0 / idx_1   index finger at rest / squeezed (shown for a moment on every shot)
///   hand_l          support arm, pivot at the wrist (reload choreography moves it)
/// The viewmodel placement (where the gun sits on screen) is baked with the arms: Resources/viewmodel37.json.
enum Hands37 {
    enum Hold { case cup, foreEnd }
    static func hold(_ model: String) -> Hold { model == "vex" ? .cup : .foreEnd }
    static let triggerTime: Float = 0.09

    @inline(__always) static func smooth(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
    /// 0 -> 1 -> 0 bump between a..b..c..d.
    @inline(__always) static func bump(_ u: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
        if u <= a || u >= d { return 0 }
        if u < b { return smooth((u - a) / max(0.0001, b - a)) }
        if u <= c { return 1 }
        return 1 - smooth((u - c) / max(0.0001, d - c))
    }

    struct Pose: Equatable {
        var roll: Float = 0, pitch: Float = 0, yaw: Float = 0
        var dx: Float = 0, dy: Float = 0, dz: Float = 0
        static let zero = Pose()
    }

    /// The gun's own motion during a reload / vent (u = 0...1): it turns its side toward you and dips while the
    /// support hand works, the fresh cell seats with a jolt, then it settles back. Zero at both ends.
    static func reloadPose(_ h: Hold, _ u0: Float) -> Pose {
        let u = min(1, max(0, u0))
        guard u > 0, u < 1 else { return .zero }
        var p = Pose()
        let tilt = bump(u, 0, 0.16, 0.8, 1)
        switch h {
        case .foreEnd:
            p.roll = 0.42 * tilt; p.pitch = 0.12 * tilt; p.yaw = -0.08 * tilt
            p.dy = -0.012 * tilt + 0.006 * bump(u, 0.6, 0.63, 0.63, 0.7); p.dx = -0.008 * tilt
        case .cup:
            p.roll = 0.35 * tilt; p.pitch = 0.22 * tilt
            p.dy = 0.01 * tilt - 0.005 * bump(u, 0.58, 0.61, 0.61, 0.68); p.dx = -0.01 * tilt
        }
        return p
    }

    /// Support hand offset from rest (gun metres) + roll about the wrist during the reload. Rifles: the hand drops
    /// out of view for a fresh cell, comes back under the body to seat it with a slap, returns to the fore-end.
    /// Pistol: the support hand lets go, brings a cell to the grip and wraps it again.
    static func supportOffset(_ h: Hold, _ u0: Float) -> (SIMD3<Float>, Float) {
        let u = min(1, max(0, u0))
        guard u > 0, u < 1 else { return (.zero, 0) }
        switch h {
        case .cup:
            let away = bump(u, 0.06, 0.24, 0.42, 0.56)
            let seat = bump(u, 0.46, 0.58, 0.64, 0.8)
            return (SIMD3<Float>(-0.03, -0.2, 0.08) * away + SIMD3<Float>(0, -0.05, 0.01) * seat, 0.5 * away)
        case .foreEnd:
            let away = bump(u, 0.05, 0.22, 0.42, 0.56)
            let seat = bump(u, 0.46, 0.58, 0.66, 0.84)
            let slap = bump(u, 0.6, 0.625, 0.625, 0.66)
            return (SIMD3<Float>(-0.04, -0.26, 0.14) * away + SIMD3<Float>(0, -0.03 + 0.012 * slap, 0.09) * seat, 0.6 * away - 0.15 * seat)
        }
    }

    /// Inspect (u = 0...1): the gun turns to show its side and top, then comes back.
    static func inspectPose(_ u0: Float) -> Pose {
        let u = min(1, max(0, u0))
        guard u > 0, u < 1 else { return .zero }
        let a = bump(u, 0, 0.2, 0.45, 0.6), b = bump(u, 0.45, 0.6, 0.8, 1)
        var p = Pose()
        p.yaw = 0.85 * a - 0.25 * b
        p.roll = -0.55 * a + 0.7 * b
        p.pitch = 0.18 * a + 0.3 * b
        p.dx = -0.04 * a
        p.dz = 0.03 * a
        return p
    }

    /// Weapon switch (u = 0...1): the old gun drops out of view, the new one comes up.
    static func switchDrop(_ u0: Float) -> Float {
        let u = min(1, max(0, u0))
        return u < 0.5 ? smooth(u / 0.5) : 1 - smooth((u - 0.5) / 0.5)
    }

    /// Placement matrices (gear -> camera), baked with the arms.
    static let placements: [String: simd_float4x4] = {
        guard let u = Bundle.main.url(forResource: "viewmodel37", withExtension: "json"),
              let d = try? Data(contentsOf: u),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: [Double]] else { return [:] }
        var out: [String: simd_float4x4] = [:]
        for (k, v) in obj where v.count == 16 {
            let f = v.map { Float($0) }
            out[k] = simd_float4x4(columns: (SIMD4<Float>(f[0], f[1], f[2], f[3]), SIMD4<Float>(f[4], f[5], f[6], f[7]),
                                             SIMD4<Float>(f[8], f[9], f[10], f[11]), SIMD4<Float>(f[12], f[13], f[14], f[15])))
        }
        return out
    }()

    private static var texCache: [String: TextureResource] = [:]
    static func map(_ name: String, _ semantic: TextureResource.Semantic) -> TextureResource? {
        let key = name + "#\(semantic)"
        if let t = texCache[key] { return t }
        guard let u = Bundle.main.url(forResource: name, withExtension: "jpg") ?? Bundle.main.url(forResource: name, withExtension: "png"),
              let t = try? TextureResource.load(contentsOf: u, withName: name, options: TextureResource.CreateOptions(semantic: semantic, mipmapsMode: .allocateAndGenerateAll))
        else { return nil }
        texCache[key] = t
        return t
    }

    /// Tactical glove material (albedo + normal + roughness + the gun's contact AO), tinted by the glove cosmetic.
    static func glove(model: String, tint: UIColor?, simple: Bool) -> RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        let t = map("hands_albedo", .color)
        m.baseColor = PhysicallyBasedMaterial.BaseColor(tint: tint ?? .white, texture: t.map { MaterialParameters.Texture($0) })
        m.metallic = .init(floatLiteral: 0)
        if !simple, let r = map("hands_rough", .raw) {
            m.roughness = PhysicallyBasedMaterial.Roughness(scale: 1, texture: MaterialParameters.Texture(r))
        } else {
            m.roughness = .init(floatLiteral: 0.8)
        }
        if !simple, let n = map("hands_normal", .normal) { m.normal = PhysicallyBasedMaterial.Normal(texture: MaterialParameters.Texture(n)) }
        if !simple, let a = map("hao_w_" + model, .raw) { m.ambientOcclusion = PhysicallyBasedMaterial.AmbientOcclusion(texture: MaterialParameters.Texture(a)) }
        return m
    }
}

/// The held weapon + arms, and every first-person motion. Lives under the camera anchor.
final class Viewmodel37 {
    let root = Entity()
    private let place = Entity()
    private var place2: Entity?
    private(set) var gun: Entity?
    private(set) var gun2: Entity?
    private(set) var mesh: LMesh?
    private var handR: [Entity] = []
    private var idx0: Entity?
    private var idx1: Entity?
    private var idx0b: Entity?
    private var idx1b: Entity?
    private var handL: Entity?
    private var flash: ModelEntity?
    private var flash2: ModelEntity?
    private(set) var weapon: Weapon
    private var hold: Hands37.Hold = .foreEnd
    private var basePlace = Transform()
    private var basePlace2 = Transform()

    // motion state
    private var t: Float = 0
    private var recoil: Float = 0
    private var trigger: Float = 0
    private var triggerB: Float = 0
    private var flashLeft: Float = 0
    private var flash2Left: Float = 0
    private var inspectU: Float = 0
    private var inspecting = false
    private var dodgeU: Float = 0
    private var dodgeDir: Float = 1
    private var hurt: Float = 0
    private var hurtDir: Float = 1
    private var switchU: Float = 1
    private var pendingSwap: (() -> Void)?
    var reduceMotion = false
    var size: Float = 1
    var distance: Float = 1
    /// Alternating barrel for the dual pistols.
    private(set) var leftNext = false

    init(weapon: Weapon) {
        self.weapon = weapon
        root.addChild(place)
    }

    /// Builds (or rebuilds) the gun and arms for a weapon.
    func load(_ w: Weapon, skin: Skin, glove: UIColor?, simple: Bool) {
        weapon = w
        hold = Hands37.hold(w.model)
        pivotRest = nil
        leftNext = false
        for c in Array(place.children) { c.removeFromParent() }
        place2?.removeFromParent(); place2 = nil
        gun = nil; gun2 = nil; handR = []; idx0 = nil; idx1 = nil; idx0b = nil; idx1b = nil; handL = nil; flash = nil; flash2 = nil
        guard let built = Models.entity("w_" + w.model, skin: skin) else { return }
        let e = built.0
        mesh = built.1
        place.addChild(e)
        gun = e
        let m = Hands37.placements[w.model] ?? Self.fallback(w.model, built.1)
        basePlace = Transform(matrix: m)
        place.transform = basePlace
        flash = makeFlash(on: e, at: built.1.muzzle, color: w.beam)
        attachHands(to: e, model: w.model, glove: glove, simple: simple, support: w.style != .dual, second: false)
        if w.style == .dual, let b2 = Models.entity("w_" + w.model, skin: skin) {
            // the left pistol: the right-hand setup mirrored across the screen centre
            let p2 = Entity()
            let S = simd_float3x3(diagonal: SIMD3<Float>(-1, 1, 1))
            let R = simd_float3x3(SIMD3<Float>(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                                  SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                                  SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z))
            let k = simd_length(R.columns.0)
            let Rn = R * (1 / max(0.0001, k))
            let Rm = S * Rn * S
            var tr = Transform()
            tr.rotation = simd_quatf(Rm)
            tr.scale = SIMD3<Float>(-k, k, k)
            tr.translation = SIMD3<Float>(-m.columns.3.x, m.columns.3.y, m.columns.3.z)
            p2.transform = tr
            basePlace2 = tr
            root.addChild(p2)
            p2.addChild(b2.0)
            place2 = p2
            gun2 = b2.0
            flash2 = makeFlash(on: b2.0, at: b2.1.muzzle, color: w.beam)
            attachHands(to: b2.0, model: w.model, glove: glove, simple: simple, support: false, second: true)
            // mirrored by a negative scale: draw both faces so nothing shows inside-out
            Self.drawBothSides(b2.0)
        }
    }

    static func drawBothSides(_ e: Entity) {
        if let m = e as? ModelEntity, var mc = m.model {
            mc.materials = mc.materials.map { mat -> RealityKit.Material in
                if var p = mat as? PhysicallyBasedMaterial { p.faceCulling = .none; return p }
                if var u = mat as? UnlitMaterial { u.faceCulling = .none; return u }
                return mat
            }
            m.model = mc
        }
        for c in e.children { drawBothSides(c) }
    }

    /// A placement when the baked table has no entry (keeps the gun low right, muzzle forward).
    static func fallback(_ model: String, _ m: LMesh) -> simd_float4x4 {
        var tr = Transform()
        tr.translation = SIMD3<Float>(0.14, -0.16, -0.24) - m.grip
        tr.rotation = simd_quatf(angle: 0.06, axis: [0, 1, 0])
        return tr.matrix
    }

    private func makeFlash(on e: Entity, at p: SIMD3<Float>, color c: SIMD3<Float>) -> ModelEntity {
        var fm = UnlitMaterial(color: UIColor(red: CGFloat(min(1, c.x * 0.5 + 0.5)), green: CGFloat(min(1, c.y * 0.5 + 0.5)), blue: CGFloat(min(1, c.z * 0.5 + 0.5)), alpha: 1))
        fm.blending = .transparent(opacity: .init(floatLiteral: 0.9))
        let f = ModelEntity(mesh: .generateSphere(radius: 0.03), materials: [fm])
        f.position = p
        f.isEnabled = false
        e.addChild(f)
        return f
    }

    private func attachHands(to e: Entity, model: String, glove: UIColor?, simple: Bool, support: Bool, second: Bool) {
        guard let built = Models.mesh("hg_w_" + model) else { return }
        let m = built.0, res = built.1
        let mat = Hands37.glove(model: model, tint: glove, simple: simple)
        for (i, p) in m.parts.enumerated() where i < res.count {
            let me = ModelEntity(mesh: res[i], materials: [mat])
            switch p.name {
            case "hand_l":
                guard support else { continue }
                let pivot = Entity()
                pivot.position = p.pivot
                pivot.addChild(me)
                e.addChild(pivot)
                handL = pivot
            case "idx_0":
                e.addChild(me)
                if second { idx0b = me } else { idx0 = me }
            case "idx_1":
                me.isEnabled = false
                e.addChild(me)
                if second { idx1b = me } else { idx1 = me }
            default:
                me.position = p.pivot
                e.addChild(me)
                handR.append(me)
            }
        }
    }

    var muzzleWorld: SIMD3<Float>? {
        let useLeft = weapon.style == .dual && !leftNext
        if useLeft, let g = gun2, let m = mesh { return g.convert(position: m.muzzle, to: nil) }
        guard let g = gun, let m = mesh else { return nil }
        return g.convert(position: m.muzzle, to: nil)
    }

    // MARK: events

    func fired() {
        recoil = min(1.4, recoil + (weapon.style == .cannon || weapon.style == .rail ? 1.4 : 0.85))
        if weapon.style == .dual {
            if leftNext { triggerB = Hands37.triggerTime; flash2Left = 0.06 } else { trigger = Hands37.triggerTime; flashLeft = 0.06 }
            leftNext.toggle()
        } else {
            trigger = Hands37.triggerTime
            flashLeft = 0.06
        }
        inspecting = false
        inspectU = 0
    }
    func inspect() { guard switchU >= 1 else { return }; inspecting = true; inspectU = 0 }
    func dodge(dir: Float) { dodgeDir = dir >= 0 ? 1 : -1; dodgeU = 0.0001 }
    func hit() { hurt = 1; hurtDir = Bool.random() ? 1 : -1 }
    /// Lowers the current gun, runs `swap` (load the next one) at the bottom, raises the new gun.
    func beginSwitch(_ swap: @escaping () -> Void) { switchU = 0; pendingSwap = swap; inspecting = false }

    // MARK: per frame

    /// `reload` = progress 0...1 of the current cell swap / vent (0 when none); `speed` = how fast the player walks.
    func update(dt: Float, reload: Float, speed: Float, overheated: Bool) {
        t += dt
        recoil = max(0, recoil - dt * 6)
        trigger = max(0, trigger - dt)
        triggerB = max(0, triggerB - dt)
        hurt = max(0, hurt - dt * 3.5)
        if inspecting {
            inspectU += dt / 1.8
            if inspectU >= 1 { inspecting = false; inspectU = 0 }
        }
        if dodgeU > 0 {
            dodgeU += dt / 0.45
            if dodgeU >= 1 { dodgeU = 0 }
        }
        if switchU < 1 {
            let before = switchU
            switchU = min(1, switchU + dt / Float(MatchLogic.switchTime))
            if before < 0.5 && switchU >= 0.5, let s = pendingSwap { pendingSwap = nil; s() }
        }
        idx0?.isEnabled = trigger <= 0
        idx1?.isEnabled = trigger > 0
        idx0b?.isEnabled = triggerB <= 0
        idx1b?.isEnabled = triggerB > 0
        if flashLeft > 0 { flashLeft -= dt; flash?.isEnabled = flashLeft > 0; flash?.scale = SIMD3<Float>(repeating: 0.6 + max(0, flashLeft) * 12) }
        if flash2Left > 0 { flash2Left -= dt; flash2?.isEnabled = flash2Left > 0; flash2?.scale = SIMD3<Float>(repeating: 0.6 + max(0, flash2Left) * 12) }

        let rm: Float = reduceMotion ? 0.2 : 1
        // idle breathing sway + walk bob
        let bob = min(1, speed / 1.2) * rm
        var pos = SIMD3<Float>(sin(t * 1.3) * 0.004 * rm + sin(t * 6.5) * 0.006 * bob,
                               sin(t * 2.1) * 0.003 * rm + abs(sin(t * 6.5)) * 0.007 * bob,
                               (distance - 1) * -0.12)
        var rot = simd_quatf(angle: 0, axis: [0, 0, 1])
        // recoil: kick back and up
        pos += SIMD3<Float>(0, recoil * 0.008, recoil * 0.03)
        rot = rot * simd_quatf(angle: recoil * 0.1, axis: [1, 0, 0])
        // reload / vent
        let rp = Hands37.reloadPose(hold, reload)
        pos += SIMD3<Float>(rp.dx, rp.dy, rp.dz)
        rot = rot * simd_quatf(angle: rp.roll, axis: [0, 0, 1]) * simd_quatf(angle: rp.pitch, axis: [1, 0, 0]) * simd_quatf(angle: rp.yaw, axis: [0, 1, 0])
        // inspect
        let ip = Hands37.inspectPose(inspectU)
        pos += SIMD3<Float>(ip.dx, ip.dy, ip.dz)
        rot = rot * simd_quatf(angle: ip.yaw, axis: [0, 1, 0]) * simd_quatf(angle: ip.roll, axis: [0, 0, 1]) * simd_quatf(angle: ip.pitch, axis: [1, 0, 0])
        // dodge: lean the whole view-model sideways and down, then back
        let d = Hands37.bump(dodgeU, 0, 0.25, 0.55, 1)
        pos += SIMD3<Float>(dodgeDir * 0.06 * d, -0.05 * d, 0.02 * d)
        rot = rot * simd_quatf(angle: -dodgeDir * 0.35 * d, axis: [0, 0, 1])
        // hit flinch
        pos += SIMD3<Float>(0, -0.01 * hurt, 0.015 * hurt)
        rot = rot * simd_quatf(angle: hurtDir * 0.12 * hurt * rm, axis: [0, 0, 1])
        // overheated: the gun dips and shakes a little
        if overheated { pos.y -= 0.01; rot = rot * simd_quatf(angle: sin(t * 40) * 0.01, axis: [0, 0, 1]) }
        // switch: drop out of view and come back
        let s = Hands37.switchDrop(switchU)
        pos += SIMD3<Float>(0.02 * s, -0.22 * s, 0.05 * s)
        rot = rot * simd_quatf(angle: -0.7 * s, axis: [1, 0, 0])
        root.position = pos
        root.orientation = rot
        place.scale = basePlace.scale * size
        if let p2 = place2 { p2.scale = basePlace2.scale * size }
        // support hand choreography
        if let hl = handL {
            let (off, roll) = Hands37.supportOffset(hold, reload)
            hl.transform.translation = (hl.parent == nil ? .zero : basePivot(hl)) + off
            hl.orientation = simd_quatf(angle: roll, axis: [0, 0, 1])
        }
    }

    private var pivotRest: SIMD3<Float>?
    private func basePivot(_ e: Entity) -> SIMD3<Float> {
        if let p = pivotRest { return p }
        pivotRest = e.position
        return e.position
    }
}
