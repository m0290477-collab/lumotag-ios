import Foundation
import RealityKit
import simd

// Build 45 (owner, 2027-01-01 17:10-17:15: "why is the weapon grip like this?", device shot IMG_0414): the Home
// operator held every weapon with crooked, claw-like hands because the build-43 suits had ONE baked pose (a rifle held
// diagonally across the chest) and each weapon was simply rotated onto those baked hands.
//
// The fix at the root: every suit now ships its arm rig (suit45g_<suit>.grip45, exported from the same Blender rig
// that built it): the rest-pose position and bone weights of every arm vertex, the shoulders, elbows, and the real
// palm frame of each glove (wrist centre, finger direction, palm normal, hand length, measured from the glove mesh).
// Every weapon has grip sockets measured from its own mesh: the handle's right side for the right palm and the
// fore-end's left side (or, on a pistol, under the right fist) for the support hand. For the equipped weapon this
// file places the weapon in a ready carry for its class (rifles: stock in the right shoulder pocket; compact blasters
// and pistols: two-handed in front of the chest), solves two-bone IK for both arms to those sockets, turns each
// forearm and wrist so the palms face the grip, curls the fingers around it, and re-skins the suit once (CPU,
// cached). Armour plates move rigidly with one bone (no stretched shards); the under-suit bends smoothly.

enum GripRig45 {
    struct Side {
        var S: SIMD3<Float>          // shoulder (upper-arm head)
        var Er: SIMD3<Float>         // rest elbow
        var wc: SIMD3<Float>         // rest wrist centre (glove mesh)
        var axis: SIMD3<Float>       // rest wrist -> fingertips
        var palm: SIMD3<Float>       // rest palm normal
        var length: Float            // wrist -> fingertips
    }
    struct Rec { var part: Int; var v: Int; var b0: Int; var w0: Float; var b1: Int; var w1: Float; var rest: SIMD3<Float> }
    final class Rig {
        let L: Side, R: Side, recs: [Rec]
        init(L: Side, R: Side, recs: [Rec]) { self.L = L; self.R = R; self.recs = recs }
    }
    enum Carry: String { case pistol, compact, rifle }
    struct Arm {
        var S: SIMD3<Float>, q: simd_float3x3
        var E: SIMD3<Float>, Er: SIMD3<Float>, Rf: simd_float3x3
        var wcr: SIMD3<Float>, Wt: SIMD3<Float>, Rh: simd_float3x3, Gr: simd_float3x3, length: Float
        var reach: Float
    }
    struct Pose {
        var carry: Carry
        var weapon: simd_float4x4          // weapon model space -> suit space
        var L: Arm, R: Arm
        /// world (suit space) grip points the palms were solved to, for tests
        var rightPalm: SIMD3<Float>, leftPalm: SIMD3<Float>
    }

    static let curl: (Float, Float) = (78, 82)   // knuckle / middle joint, degrees toward the palm
    /// Tests only: false renders the build-44 path (baked pose) for before / after frames.
    static var enabled = true

    // MARK: loading

    private static var rigs: [String: Rig] = [:]
    static func rigName(_ suitID: String) -> String { "suit45g_" + Realism42.key(suitID) }

    static func rig(_ suitID: String) -> Rig? {
        let name = rigName(suitID)
        if let r = rigs[name] { return r }
        guard let u = Bundle.main.url(forResource: name, withExtension: "grip45"), let d = try? Data(contentsOf: u),
              let r = parse(d) else { return nil }
        rigs[name] = r
        return r
    }

    static func parse(_ data: Data) -> Rig? {
        let b = [UInt8](data)
        guard b.count > 16, b[0] == 0x47, b[1] == 0x52, b[2] == 0x34, b[3] == 0x35 else { return nil }   // "GR45"
        func u32(_ o: Int) -> Int { Int(UInt32(b[o]) | UInt32(b[o + 1]) << 8 | UInt32(b[o + 2]) << 16 | UInt32(b[o + 3]) << 24) }
        func f32(_ o: Int) -> Float { Float(bitPattern: UInt32(b[o]) | UInt32(b[o + 1]) << 8 | UInt32(b[o + 2]) << 16 | UInt32(b[o + 3]) << 24) }
        let jl = u32(4)
        guard b.count >= 8 + jl + 4,
              let obj = try? JSONSerialization.jsonObject(with: Data(b[8..<(8 + jl)])) as? [String: [String: Any]] else { return nil }
        func v3(_ a: Any?) -> SIMD3<Float>? {
            guard let a = a as? [Double], a.count == 3 else { return nil }
            return SIMD3<Float>(Float(a[0]), Float(a[1]), Float(a[2]))
        }
        func side(_ k: String) -> Side? {
            guard let s = obj[k], let S = v3(s["S"]), let Er = v3(s["Er"]), let wc = v3(s["wc"]), let ax = v3(s["axis"]),
                  let pm = v3(s["palm"]), let len = s["length"] as? Double else { return nil }
            return Side(S: S, Er: Er, wc: wc, axis: ax, palm: pm, length: Float(len))
        }
        guard let L = side("L"), let R = side("R") else { return nil }
        let n = u32(8 + jl)
        var off = 12 + jl
        guard b.count >= off + n * 36 else { return nil }
        var recs: [Rec] = []
        recs.reserveCapacity(n)
        for _ in 0..<n {
            recs.append(Rec(part: u32(off), v: u32(off + 4), b0: u32(off + 8), w0: f32(off + 12), b1: u32(off + 16), w1: f32(off + 20),
                            rest: SIMD3<Float>(f32(off + 24), f32(off + 28), f32(off + 32))))
            off += 36
        }
        return Rig(L: L, R: R, recs: recs)
    }

    // MARK: math helpers

    static func nz(_ v: SIMD3<Float>) -> SIMD3<Float> { let l = simd_length(v); return l > 1e-9 ? v / l : v }
    static func axisAngle(_ ax: SIMD3<Float>, _ ang: Float) -> simd_float3x3 { simd_float3x3(simd_quatf(angle: ang, axis: nz(ax))) }
    static func rotBetween(_ a0: SIMD3<Float>, _ b0: SIMD3<Float>) -> simd_float3x3 {
        let a = nz(a0), b = nz(b0)
        let c = simd_dot(a, b)
        if c < -0.9999 {
            let ax = abs(a.x) < 0.9 ? simd_cross(a, [1, 0, 0]) : simd_cross(a, [0, 1, 0])
            return axisAngle(ax, .pi)
        }
        return simd_float3x3(simd_quatf(from: a, to: b))
    }
    /// columns: x = y × z, y = finger axis, z = palm normal
    static func handFrame(_ axis: SIMD3<Float>, _ palm: SIMD3<Float>) -> simd_float3x3 {
        let y = nz(axis)
        let z = nz(palm - y * simd_dot(palm, y))
        return simd_float3x3(columns: (simd_cross(y, z), y, z))
    }
    private static func median(_ a: [Float]) -> Float {
        guard !a.isEmpty else { return 0 }
        let s = a.sorted(); return s[s.count / 2]
    }
    private static func percentile(_ a: [Float], _ p: Float) -> Float {
        guard !a.isEmpty else { return 0 }
        let s = a.sorted(); return s[min(s.count - 1, Int(Float(s.count - 1) * p / 100))]
    }

    // MARK: weapon sockets (from the weapon's own mesh)

    static func points(_ m: LMesh) -> [SIMD3<Float>] {
        var out: [SIMD3<Float>] = []
        for p in m.parts { let o = p.piece != nil ? p.pivot : .zero; for v in p.positions { out.append(v + o) } }
        return out
    }
    static func carry(_ m: LMesh) -> Carry {
        let gl = m.gripL ?? SIMD3<Float>(0, 0, -0.2)
        if gl.z > 0 { return .pistol }
        return m.bboxMax.z < 0.2 ? .compact : .rifle
    }
    /// Right palm line on the handle's right side; (contact point, handle half width, handle bottom)
    static func handleSocket(_ V: [SIMD3<Float>], grip: SIMD3<Float>) -> (SIMD3<Float>, Float, Float) {
        let sel = V.filter { $0.y < grip.y - 0.012 && $0.y > grip.y - 0.055 && abs($0.z - grip.z) < 0.06 && abs($0.x) < 0.06 }
        guard sel.count >= 4 else { return (SIMD3<Float>(0.012, grip.y - 0.03, grip.z), 0.03, grip.y - 0.06) }
        let cx = median(sel.map { $0.x }), cz = median(sel.map { $0.z })
        let hw = percentile(sel.map { abs($0.x - cx) }, 95)
        let col = V.filter { abs($0.z - cz) < 0.04 && abs($0.x) < 0.06 }
        let bottom = col.map { $0.y }.min() ?? (grip.y - 0.06)
        return (SIMD3<Float>(cx + hw, grip.y - 0.03, cz), hw, bottom)
    }
    /// The fore-end's left side at z (support palm contact).
    static func sideAt(_ V: [SIMD3<Float>], z: Float, fallbackY: Float) -> SIMD3<Float> {
        let sel = V.filter { abs($0.z - z) < 0.025 && abs($0.x) < 0.08 }
        guard sel.count >= 3 else { return SIMD3<Float>(-0.03, fallbackY, z) }
        let y0 = sel.map { $0.y }.min()!, y1 = sel.map { $0.y }.max()!
        let ym = y0 + 0.35 * (y1 - y0)
        let band = sel.filter { abs($0.y - ym) < 0.02 }
        let use = band.count > 2 ? band : sel
        return SIMD3<Float>(use.map { $0.x }.min()!, ym, z)
    }

    // MARK: solve

    static func solve(_ rig: Rig, weapon m: LMesh) -> Pose {
        let V = points(m)
        let grip = m.grip
        let cls = carry(m)
        let mx = m.bboxMax
        let SR = rig.R.S, SL = rig.L.S
        let (pitchD, yawD): (Float, Float) = cls == .rifle ? (16, 6) : (cls == .compact ? (10, 8) : (6, 5))
        let pitch = pitchD * .pi / 180, yaw = yawD * .pi / 180
        let f = SIMD3<Float>(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
        let r = nz(simd_cross(f, [0, 1, 0])), u = simd_cross(r, f)
        let R = simd_float3x3(columns: (r, u, -f))
        let T: SIMD3<Float>
        switch cls {
        case .rifle:
            let stock = SIMD3<Float>(0, 0.5 * (grip.y + mx.y) + 0.01, mx.z)
            T = SR + SIMD3<Float>(0.075, -0.085, 0.085) - R * stock
        case .compact: T = SR + SIMD3<Float>(0.13, -0.29, 0.38) - R * grip
        case .pistol: T = SR + SIMD3<Float>(0.16, -0.25, 0.42) - R * grip
        }
        func W(_ p: SIMD3<Float>) -> SIMD3<Float> { R * p + T }
        let (pc, hw, bottom) = handleSocket(V, grip: grip)
        // right hand: palm on the handle's right side, metacarpals forward and a little down, fingers wrap the front
        let aR = nz(SIMD3<Float>(0, -0.30, -0.95)), pR = SIMD3<Float>(-1, 0, 0)
        let tR = (pc + SIMD3<Float>(0.004, 0, 0), aR, pR, 0.36 * rig.R.length, Float(0.012))
        let tL: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Float, Float)
        if cls == .pistol {
            // support hand cups under the right fist
            let cont = SIMD3<Float>(pc.x - hw, bottom - 0.002, pc.z - 0.005)
            tL = (cont, nz(SIMD3<Float>(0.75, 0, -0.66)), SIMD3<Float>(0, 1, 0), 0.34 * rig.L.length, 0.012)
        } else {
            // support hand on the fore-end's left side (C-grip), slid back along the fore-end until the arm reaches it
            let gz = (m.gripL ?? SIMD3<Float>(0, 0, grip.z - 0.25)).z
            let aL = nz(SIMD3<Float>(0.2, -0.42, -0.88)), pL = SIMD3<Float>(1.0, 0.2, 0)
            let lu = simd_length(rig.L.Er - SL), lf = simd_length(rig.L.wc - rig.L.Er)
            var cont = sideAt(V, z: gz, fallbackY: grip.y - 0.02)
            for k in 0..<14 {
                let z = gz + (grip.z - 0.11 - gz) * Float(k) / 13
                cont = sideAt(V, z: z, fallbackY: grip.y - 0.02)
                let wl = W(cont) - R * aL * (0.33 * rig.L.length) - R * pL * 0.012
                if simd_length(wl - SL) < 0.95 * (lu + lf) { break }
            }
            tL = (cont, aL, pL, 0.33 * rig.L.length, 0.012)
        }
        let poleR = nz(SIMD3<Float>(-0.55, -0.8, -0.2)), poleL = nz(SIMD3<Float>(0.5, -0.85, 0))
        func arm(_ s: Side, _ t: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Float, Float), pole: SIMD3<Float>) -> Arm {
            let ay = nz(R * t.1), pz = nz(R * t.2)
            let Hn = handFrame(ay, pz)
            let Wt = W(t.0) - ay * t.3 - pz * t.4
            let S = s.S, Er = s.Er, wcr = s.wc
            let Gr = handFrame(s.axis, s.palm)
            let a = simd_length(Er - S), b = simd_length(wcr - Er)
            let d = simd_length(Wt - S)
            let d2 = min(max(d, abs(a - b) + 1e-3), a + b - 1e-3)
            let n = nz(Wt - S), Wt2 = S + n * d2
            let x = (a * a - b * b + d2 * d2) / (2 * d2), h = sqrt(max(a * a - x * x, 0))
            let pv = nz(pole - n * simd_dot(pole, n))
            let E = S + n * x + pv * h
            let q = rotBetween(Er - S, E - S)
            let fa = nz(Wt2 - E)
            var Rf = rotBetween(q * (wcr - Er), fa) * q
            var cp = Rf * Gr.columns.2; cp = nz(cp - fa * simd_dot(cp, fa))
            let tp = nz(pz - fa * simd_dot(pz, fa))
            var ang = atan2(simd_dot(simd_cross(cp, tp), fa), simd_dot(cp, tp))
            ang = max(-1.75, min(1.75, ang))
            Rf = axisAngle(fa, ang * 0.6) * Rf
            let Rh = Hn * Gr.transpose
            return Arm(S: S, q: q, E: E, Er: Er, Rf: Rf, wcr: wcr, Wt: Wt2, Rh: Rh, Gr: Gr, length: s.length, reach: d / (a + b))
        }
        let armR = arm(rig.R, tR, pole: poleR), armL = arm(rig.L, tL, pole: poleL)
        var M = matrix_identity_float4x4
        M.columns.0 = SIMD4<Float>(R.columns.0, 0); M.columns.1 = SIMD4<Float>(R.columns.1, 0); M.columns.2 = SIMD4<Float>(R.columns.2, 0)
        M.columns.3 = SIMD4<Float>(T, 1)
        return Pose(carry: cls, weapon: M, L: armL, R: armR, rightPalm: W(tR.0), leftPalm: W(tL.0))
    }

    /// Curls the fingers toward the palm (hand-local: x, u along the fingers, z toward the palm).
    static func curlLocal(_ l: SIMD3<Float>, _ L: Float) -> SIMD3<Float> {
        var o = l
        let uk = 0.52 * L, um = uk + 0.42 * (L - uk)
        for (u0, deg) in [(um, curl.1), (uk, curl.0)] {
            guard l.y > u0 - 0.006 else { continue }
            var t = max(0, min(1, (o.y - u0) / 0.012 + 0.5)); t = t * t * (3 - 2 * t)
            let a = deg * .pi / 180 * t
            let y = o.y - u0, z = o.z
            o.y = u0 + y * cos(a) - z * sin(a)
            o.z = y * sin(a) + z * cos(a)
        }
        return o
    }

    /// The suit's parts re-skinned for the pose (positions + normals); untouched vertices stay as shipped.
    static func skin(_ rig: Rig, suit m: LMesh, pose: Pose) -> [LMesh.Part] {
        var parts = m.parts
        for rc in rig.recs {
            guard rc.part < parts.count, rc.v < parts[rc.part].positions.count else { continue }
            let rest = rc.rest
            var acc = SIMD3<Float>.zero
            var wsum: Float = 0
            var dom = matrix_identity_float3x3
            for (bi, w, first) in [(rc.b0, rc.w0, true), (rc.b1, rc.w1, false)] where w > 0 {
                let a = bi < 5 ? pose.L : pose.R
                let k = bi % 5
                let p: SIMD3<Float>, rot: simd_float3x3
                switch k {
                case 0: p = a.S + a.q * (rest - a.S); rot = a.q
                case 1: p = a.E + a.Rf * (rest - a.Er); rot = a.Rf
                default:
                    let loc = curlLocal(a.Gr.transpose * (rest - a.wcr), a.length)
                    p = a.Wt + a.Rh * (a.Gr * loc); rot = a.Rh
                }
                acc += w * p; wsum += w
                if first { dom = rot }
            }
            let st = max(0, min(1, 1 - wsum))
            acc += st * rest
            parts[rc.part].positions[rc.v] = acc
            let n0 = parts[rc.part].normals[rc.v]
            parts[rc.part].normals[rc.v] = nz(n0 * st + (1 - st) * (dom * n0))
        }
        return parts
    }

    // MARK: entity

    private static var built: [String: ([MeshResource], [String], Pose)] = [:]
    private static var builtOrder: [String] = []

    /// The Home operator holding the weapon: the re-skinned suit ("body") and the weapon placed in its hands, or nil
    /// when this suit has no grip rig (then the caller keeps the older path).
    static func operatorEntity(suitID: String, weapon w: Weapon, skin: Skin?) -> (body: Entity, gun: Entity, pose: Pose)? {
        guard enabled, let rig = rig(suitID), let gunBuilt = Models.weaponEntity(w, skin: skin) else { return nil }
        let key = suitID + "|" + gunBuilt.1.id
        if built[key] == nil {
            guard let suit = try? LMesh.load(Realism43.suitModel(suitID)) else { return nil }
            let pose = solve(rig, weapon: gunBuilt.1)
            let parts = GripRig45.skin(rig, suit: suit, pose: pose)
            var out: [MeshResource] = []
            for p in parts {
                var d = MeshDescriptor(name: p.name)
                d.positions = MeshBuffers.Positions(p.positions)
                d.normals = MeshBuffers.Normals(p.normals)
                if p.uvs.count == p.positions.count { d.textureCoordinates = MeshBuffers.TextureCoordinates(p.uvs) }
                d.primitives = .triangles(p.indices)
                guard let r = try? MeshResource.generate(from: [d]) else { return nil }
                out.append(r)
            }
            built[key] = (out, suit.parts.map { $0.role }, pose); builtOrder.append(key)
            if builtOrder.count > 4 { built.removeValue(forKey: builtOrder.removeFirst()) }
        }
        guard let entry = built[key] else { return nil }
        let (meshes, roles, pose) = entry
        let pal = Realism42.palette(suitID)
        let root = Entity()
        root.name = "body"
        var mats: [String: RealityKit.Material] = [:]
        for (i, role) in roles.enumerated() where i < meshes.count {
            let mat: RealityKit.Material = mats[role] ?? (role == "skin" ? (Realism43.suitSkin(suitID) as RealityKit.Material) : Realism42.suitMaterial(role: role, pal))
            mats[role] = mat
            let e = ModelEntity(mesh: meshes[i], materials: [mat])
            e.name = role
            root.addChild(e)
        }
        let gun = gunBuilt.0
        gun.transform = Transform(matrix: pose.weapon)
        return (root, gun, pose)
    }

    static func purge() { built.removeAll(); builtOrder.removeAll(); rigs.removeAll() }
}
