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
    static func hold(_ model: String) -> Hold { model == "duals" ? .cup : .foreEnd }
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

    /// Placement matrices (gear -> camera), baked with the arms (build 38: hands38.py, fixed viewmodel scale, farther).
    static let placements: [String: simd_float4x4] = {
        guard let u = Bundle.main.url(forResource: "viewmodel38", withExtension: "json"),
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

// MARK: - Build 38 skinned arms

/// Build 38 (owner 11:12 PST: "the hands must look real, with real movements"): the first-person arms are ONE skinned
/// mesh (Resources/Models/arms38.usdz, UsdSkel, 49 joints: both arms, every finger bone) posed every frame through
/// ModelEntity.jointTransforms. Per weapon the poses come from hands38.py (Resources/arms38_poses.json): gripR (both
/// hands on the weapon at grip_R / grip_L), trigR (index squeezed), reachL (support hand off for a fresh cell),
/// seatL (support hand pressing the cell home). They are blended per joint (slerp) with trigger, reload and idle
/// finger motion; recoil, sway, inspect, switch, dodge, flinch and sprint move the whole rig with the gun.
/// If the skinned import is not available on a device the static build-37-style hands (hg_w_<id>.lmsh) are used.
final class Arms38 {
    struct Rec { let left: Bool; let poses: [String: [Transform]] }
    struct Data38 { let paths: [String]; let weapons: [String: Rec] }

    static let data: Data38? = {
        guard let u = Bundle.main.url(forResource: "arms38_poses", withExtension: "json"), let d = try? Data(contentsOf: u),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let paths = obj["paths"] as? [String], let ws = obj["weapons"] as? [String: Any] else { return nil }
        var out: [String: Rec] = [:]
        for (id, any) in ws {
            guard let w = any as? [String: Any], let ps = w["poses"] as? [String: Any] else { continue }
            var poses: [String: [Transform]] = [:]
            for (name, list) in ps {
                guard let rows = list as? [[Double]] else { continue }
                poses[name] = rows.map { r -> Transform in
                    guard r.count >= 8 else { return Transform() }
                    var t = Transform()
                    t.translation = SIMD3<Float>(Float(r[0]), Float(r[1]), Float(r[2]))
                    t.rotation = simd_quatf(ix: Float(r[3]), iy: Float(r[4]), iz: Float(r[5]), r: Float(r[6]))
                    t.scale = SIMD3<Float>(repeating: Float(r[7]))
                    return t
                }
            }
            out[id] = Rec(left: (w["left"] as? Bool) ?? true, poses: poses)
        }
        return Data38(paths: paths, weapons: out)
    }()

    private static var template: Entity?
    private static var triedLoad = false
    /// The skinned arms asset, loaded once (nil when it cannot be read or has no skeleton).
    static func templateEntity() -> Entity? {
        if triedLoad { return template }
        triedLoad = true
        guard let u = Bundle.main.url(forResource: "arms38", withExtension: "usdz"), let e = try? Entity.load(contentsOf: u),
              skinned(in: e) != nil else { return nil }
        template = e
        return e
    }

    static func skinned(in e: Entity) -> ModelEntity? {
        if let m = e as? ModelEntity, !m.jointNames.isEmpty { return m }
        for c in e.children { if let m = skinned(in: c) { return m } }
        return nil
    }

    static func lerp(_ a: Transform, _ b: Transform, _ t: Float) -> Transform {
        if t <= 0 { return a }
        if t >= 1 { return b }
        var o = Transform()
        o.translation = a.translation + (b.translation - a.translation) * t
        o.rotation = simd_slerp(a.rotation, b.rotation, t)
        o.scale = a.scale + (b.scale - a.scale) * t
        return o
    }

    let entity: Entity
    private let model: ModelEntity
    private let rec: Rec
    /// model joint index -> pose joint index (or -1)
    private var map: [Int] = []
    private var fingerL: [Int] = []
    private var fingerR: [Int] = []
    /// Build 40 (owner: fingers must wrap the grip): the middle / tip joints of the gripping fingers curl a bit more.
    private var wrapJoints: [Int] = []
    private var hideLeft: Int = -1
    private var base: [Transform]
    private let collapseLeft: Bool

    /// nil when the asset / poses are missing (the caller uses the static hands).
    init?(weapon: String, material: RealityKit.Material, collapseLeft: Bool = false) {
        guard let d = Self.data, let rec = d.weapons[weapon], let grip = rec.poses["gripR"], grip.count == d.paths.count,
              let t = Self.templateEntity() else { return nil }
        let e = t.clone(recursive: true)
        guard let m = Self.skinned(in: e) else { return nil }
        entity = e
        model = m
        self.rec = rec
        self.collapseLeft = collapseLeft || !rec.left
        base = grip
        var byPath: [String: Int] = [:]
        var byLeaf: [String: Int] = [:]
        for (i, p) in d.paths.enumerated() {
            byPath[p] = i
            byLeaf[String(p.split(separator: "/").last ?? Substring(p))] = i
        }
        let names = m.jointNames
        map = names.map { n -> Int in
            if let i = byPath[n] { return i }
            let leaf = String(n.split(separator: "/").last ?? Substring(n))
            return byLeaf[leaf] ?? -1
        }
        guard map.filter({ $0 >= 0 }).count >= d.paths.count - 2 else { return nil }
        for (k, n) in names.enumerated() {
            let leaf = String(n.split(separator: "/").last ?? Substring(n))
            if leaf.hasPrefix("f_") && leaf.hasSuffix("_01_L") { fingerL.append(k) }
            if leaf.hasPrefix("f_") && leaf.hasSuffix("_01_R") && !leaf.contains("index") { fingerR.append(k) }
            if leaf == "upper_arm_L" { hideLeft = k }
            let mid = leaf.hasSuffix("_02_R") || leaf.hasSuffix("_03_R") || leaf.hasSuffix("_02_L") || leaf.hasSuffix("_03_L")
            if leaf.hasPrefix("f_") && mid && !leaf.contains("index_0") { wrapJoints.append(k) }
            if leaf.hasPrefix("f_index_0") && leaf.hasSuffix("_L") && mid { wrapJoints.append(k) }
        }
        if var mc = m.model {
            mc.materials = Array(repeating: material, count: max(1, mc.materials.count))
            m.model = mc
        }
        apply(trigger: 0, reload: 0, t: 0, grip: 0)
    }

    /// trigger 0...1, reload 0...1 (0 = none), t = time (idle finger life), grip 0...1 (extra squeeze on recoil).
    func apply(trigger: Float, reload: Float, t: Float, grip: Float) {
        var pose = base
        if let trig = rec.poses["trigR"], trig.count == pose.count, trigger > 0 {
            for i in pose.indices { pose[i] = Self.lerp(pose[i], trig[i], trigger) }
        }
        if reload > 0 && reload < 1, rec.left {
            let wr = Hands37.bump(reload, 0.05, 0.22, 0.42, 0.56)
            let ws = Hands37.bump(reload, 0.46, 0.58, 0.66, 0.84)
            if let r = rec.poses["reachL"], r.count == pose.count, wr > 0 { for i in pose.indices { pose[i] = Self.lerp(pose[i], r[i], wr) } }
            if let s = rec.poses["seatL"], s.count == pose.count, ws > 0 { for i in pose.indices { pose[i] = Self.lerp(pose[i], s[i], ws) } }
        }
        var out = model.jointTransforms
        if out.count != map.count { out = Array(repeating: Transform(), count: map.count) }
        for (k, i) in map.enumerated() where i >= 0 && i < pose.count { out[k] = pose[i] }
        // idle life: the support fingers breathe a little, the grip fingers tighten on recoil
        let breath = sin(t * 1.7) * 0.035
        for k in fingerL where k < out.count { out[k].rotation = out[k].rotation * simd_quatf(angle: breath, axis: [1, 0, 0]) }
        if grip > 0 { for k in fingerR where k < out.count { out[k].rotation = out[k].rotation * simd_quatf(angle: 0.08 * grip, axis: [1, 0, 0]) } }
        for k in wrapJoints where k < out.count { out[k].rotation = out[k].rotation * simd_quatf(angle: 0.16, axis: [1, 0, 0]) }
        if collapseLeft, hideLeft >= 0, hideLeft < out.count { out[hideLeft].scale = SIMD3<Float>(repeating: 0.0001) }
        model.jointTransforms = out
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
    private var arms: Arms38?
    private var arms2: Arms38?
    private var handR: [Entity] = []
    private var idx0: Entity?
    private var idx1: Entity?
    private var idx0b: Entity?
    private var idx1b: Entity?
    private var handL: Entity?
    private var flash: ModelEntity?
    private var flash2: ModelEntity?
    private var cellPiece: Entity?
    private var cellRest: SIMD3<Float> = .zero
    private var corePiece: Entity?
    private var arcPiece: Entity?
    private(set) var weapon: Weapon
    private var hold: Hands37.Hold = .foreEnd
    private var basePlace = Transform()
    private var basePlace2 = Transform()

    // motion state
    private var t: Float = 0
    private var recoil: Float = 0
    private var trigger: Float = 0
    private var triggerB: Float = 0
    private var squeeze: Float = 0
    private var flashLeft: Float = 0
    private var flash2Left: Float = 0
    private var inspectU: Float = 0
    private var inspecting = false
    private var dodgeU: Float = 0
    private var dodgeDir: Float = 1
    private var hurt: Float = 0
    private var hurtDir: Float = 1
    private var switchU: Float = 1
    private var sprint: Float = 0
    private var lag = SIMD2<Float>(0, 0)
    private var pendingSwap: (() -> Void)?
    var reduceMotion = false
    var size: Float = 1
    var distance: Float = 1
    /// Settings > Controls > Steady aim (less sway) and Sensitivity (how much the weapon lags behind a fast turn).
    var steady = true
    var sensitivity: Float = 1
    /// Aim-down-sights amount 0...1 (zoom button) and the zoom it goes with (the view is scaled by `zoom`, so the gun
    /// is scaled back by 1 / zoom to keep its size).
    var ads: Float = 0
    var zoom: Float = 1
    static let hipScale: Float = 0.84
    /// True when the skinned (real) arms are in use.
    var skeletal: Bool { arms != nil }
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
        gun = nil; gun2 = nil; arms = nil; arms2 = nil; handR = []; idx0 = nil; idx1 = nil; idx0b = nil; idx1b = nil; handL = nil; flash = nil; flash2 = nil
        cellPiece = nil; corePiece = nil; arcPiece = nil
        guard let built = Models.entity("w_" + w.model, skin: skin) else { return }
        let e = built.0
        mesh = built.1
        place.addChild(e)
        gun = e
        cellPiece = e.findEntity(named: "cell")
        cellRest = cellPiece?.position ?? .zero
        corePiece = e.findEntity(named: "core")
        arcPiece = e.findEntity(named: "arc")
        var m = Hands37.placements[w.model] ?? Self.fallback(w.model, built.1)
        // build 40 (owner: dual pistols were held from below and turned inward): the pistols point forward
        if w.style == .dual { m = Self.toeFix(m, grip: built.1.grip, yaw: -0.42, pitch: -0.14) }
        basePlace = Transform(matrix: m)
        place.transform = basePlace
        flash = makeFlash(on: e, at: built.1.muzzle, color: w.beam)
        let mat = Hands37.glove(model: w.model, tint: glove, simple: simple)
        if let a = Arms38(weapon: w.model, material: mat) {
            e.addChild(a.entity)
            arms = a
        } else {
            attachHands(to: e, model: w.model, mat: mat, support: w.style != .dual, second: false)
        }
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
            var mat2 = mat
            if var p = mat2 as? PhysicallyBasedMaterial { p.faceCulling = .none; mat2 = p }
            if let a2 = Arms38(weapon: w.model, material: mat2, collapseLeft: true) {
                b2.0.addChild(a2.entity)
                arms2 = a2
            } else {
                attachHands(to: b2.0, model: w.model, mat: mat, support: false, second: true)
            }
            // mirrored by a negative scale: draw both faces so nothing shows inside-out
            Self.drawBothSides(b2.0)
        }
    }

    static func drawBothSides(_ e: Entity) {
        if let m = e as? ModelEntity, var mc = m.model {
            mc.materials = mc.materials.map { mat -> RealityKit.Material in
                if var p = mat as? PhysicallyBasedMaterial { p.faceCulling = .none; return p }
                return mat
            }
            m.model = mc
        }
        for c in e.children { drawBothSides(c) }
    }

    /// Turns a placement about its grip point (camera space): yaw < 0 turns the muzzle right, pitch < 0 lowers it.
    static func toeFix(_ m: simd_float4x4, grip: SIMD3<Float>, yaw: Float, pitch: Float) -> simd_float4x4 {
        let gp = m * SIMD4<Float>(grip.x, grip.y, grip.z, 1)
        var t1 = matrix_identity_float4x4
        t1.columns.3 = SIMD4<Float>(gp.x, gp.y, gp.z, 1)
        var t0 = matrix_identity_float4x4
        t0.columns.3 = SIMD4<Float>(-gp.x, -gp.y, -gp.z, 1)
        let r = simd_float4x4(simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0]))
        return t1 * r * t0 * m
    }

    /// A placement when the baked table has no entry (keeps the gun low right, muzzle forward).
    static func fallback(_ model: String, _ m: LMesh) -> simd_float4x4 {
        var tr = Transform()
        tr.scale = SIMD3<Float>(repeating: 0.5)
        tr.translation = SIMD3<Float>(0.12, -0.1, -0.5) - m.grip * 0.5
        tr.rotation = simd_quatf(angle: 0.12, axis: [0, 1, 0])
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

    private func attachHands(to e: Entity, model: String, mat: RealityKit.Material, support: Bool, second: Bool) {
        guard let built = Models.mesh("hg_w_" + model) else { return }
        let m = built.0, res = built.1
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
        recoil = min(1.6, recoil + 0.85 * weapon.kick)
        squeeze = 1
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

    /// `reload` = progress 0...1 of the current cell swap / vent (0 when none); `speed` = how fast the player walks;
    /// `turn` = how fast the camera turns (yaw, pitch rad/s) for the weapon lag.
    func update(dt: Float, reload: Float, speed: Float, overheated: Bool, turn: SIMD2<Float> = .zero) {
        t += dt
        recoil = max(0, recoil - dt * 6)
        trigger = max(0, trigger - dt)
        triggerB = max(0, triggerB - dt)
        squeeze = max(0, squeeze - dt * 5)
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
        // sprint: walking fast lowers and tilts the gun
        let sprintTarget: Float = speed > 1.3 && reload <= 0 && ads < 0.1 ? 1 : 0
        sprint += (sprintTarget - sprint) * min(1, dt * 5)
        // arms: skeletal blend or the static parts
        if let a = arms {
            a.apply(trigger: trigger > 0 ? 1 : 0, reload: reload, t: t, grip: squeeze)
        } else {
            idx0?.isEnabled = trigger <= 0
            idx1?.isEnabled = trigger > 0
        }
        if let a2 = arms2 {
            a2.apply(trigger: triggerB > 0 ? 1 : 0, reload: 0, t: t + 1.3, grip: squeeze)
        } else {
            idx0b?.isEnabled = triggerB <= 0
            idx1b?.isEnabled = triggerB > 0
        }
        if flashLeft > 0 { flashLeft -= dt; flash?.isEnabled = flashLeft > 0; flash?.scale = SIMD3<Float>(repeating: 0.6 + max(0, flashLeft) * 12) }
        if flash2Left > 0 { flash2Left -= dt; flash2?.isEnabled = flash2Left > 0; flash2?.scale = SIMD3<Float>(repeating: 0.6 + max(0, flash2Left) * 12) }
        // energy parts: the cell leaves and seats again during a reload, the core pulses, the arc filaments flicker
        if let c = cellPiece {
            if reload > 0 && reload < 1 && !weapon.overheats {
                let out = Hands37.bump(reload, 0.12, 0.28, 0.5, 0.62)
                c.position = cellRest + SIMD3<Float>(0, -0.11, 0.03) * out
                c.scale = SIMD3<Float>(repeating: max(0.0001, 1 - 0.9 * Hands37.bump(reload, 0.26, 0.34, 0.46, 0.54)))
            } else if c.position != cellRest {
                c.position = cellRest
                c.scale = .one
            }
        }
        if let k = corePiece {
            let p = 1 + 0.22 * min(1, recoil) + 0.04 * sin(t * 5) + (overheated ? 0.12 * sin(t * 30) : 0)
            k.scale = SIMD3<Float>(repeating: p)
        }
        if let a = arcPiece { a.isEnabled = flashLeft > 0 || (sin(t * 23) + sin(t * 37)) > 1.1 }

        let rm: Float = reduceMotion ? 0.2 : 1
        let sway: Float = (steady ? 0.55 : 1) * rm * (1 - 0.8 * ads)
        // idle breathing sway + walk bob
        let bob = min(1, speed / 1.2) * rm * (1 - 0.7 * ads)
        var pos = SIMD3<Float>(sin(t * 1.3) * 0.004 * sway + sin(t * 6.5) * 0.006 * bob,
                               sin(t * 2.1) * 0.003 * sway + abs(sin(t * 6.5)) * 0.007 * bob,
                               (distance - 1) * -0.12)
        var rot = simd_quatf(angle: 0, axis: [0, 0, 1])
        // weapon lag behind fast turns (Sensitivity)
        let lagTarget = SIMD2<Float>(max(-1, min(1, turn.x * 0.06)), max(-1, min(1, turn.y * 0.06))) * sensitivity * rm
        lag += (lagTarget - lag) * min(1, dt * 8)
        pos += SIMD3<Float>(-lag.x * 0.02, -lag.y * 0.015, 0)
        rot = rot * simd_quatf(angle: lag.x * 0.08, axis: [0, 1, 0])
        // recoil: kick back and up (per weapon)
        pos += SIMD3<Float>(0, recoil * 0.008, recoil * 0.03) * (1 - 0.5 * ads)
        rot = rot * simd_quatf(angle: recoil * 0.1 * (1 - 0.5 * ads), axis: [1, 0, 0])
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
        // sprint
        pos += SIMD3<Float>(0.02, -0.05, 0.03) * sprint
        rot = rot * simd_quatf(angle: -0.35 * sprint, axis: [0, 1, 0]) * simd_quatf(angle: 0.25 * sprint, axis: [0, 0, 1])
        // overheated: the gun dips and shakes a little
        if overheated { pos.y -= 0.01; rot = rot * simd_quatf(angle: sin(t * 40) * 0.01, axis: [0, 0, 1]) }
        // build 39 aim down sights (owner: the gun blew up over the screen): the gun moves toward the sight line in the
        // middle and AWAY from the eye, and gets smaller, instead of coming closer
        pos += SIMD3<Float>(-0.055, 0.018, -0.07) * ads
        // switch: drop out of view and come back
        let s = Hands37.switchDrop(switchU)
        pos += SIMD3<Float>(0.02 * s, -0.22 * s, 0.05 * s)
        rot = rot * simd_quatf(angle: -0.7 * s, axis: [1, 0, 0])
        root.position = pos
        root.orientation = rot
        // the SwiftUI zoom enlarges the picture around the screen centre; shrinking x/y (not z) in camera space cancels
        // that exactly for the gun, so it never grows with the zoom (a uniform scale around the eye changes nothing)
        let zc: Float = 1 / max(1, 1 + (zoom - 1) * ads)
        root.scale = SIMD3<Float>(zc, zc, 1)
        // a scoped weapon disappears behind the scope picture while aiming
        root.isEnabled = !(weapon.scoped && ads > 0.6)
        // build 39 (owner: weapon + hands smaller and farther): 0.84 of build 38 at the hip, 0.7 while aiming
        let k39: Float = Self.hipScale * (1 - 0.17 * ads)
        place.scale = basePlace.scale * size * k39
        if let p2 = place2 { p2.scale = basePlace2.scale * size * k39 }
        // static support hand choreography (only without the skinned arms)
        if arms == nil, let hl = handL {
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
