import RealityKit
import UIKit

/// The first-person weapon held at the bottom-right of the screen: recoil, muzzle flash, light-cell ejection,
/// reload and switch animations, aim-down-sights and idle sway. Lives on the camera rig (camera space).
final class WeaponRig {
    let root = Entity()                 // camera space
    private let holder = Entity()       // animated pose
    private var model: Entity?
    private var mesh: LMesh?
    private(set) var blaster: Blaster = Blaster.base
    private var skin: WeaponSkin?
    private let flash: ModelEntity
    private let flashLight = PointLight()
    private var flashT: Float = 0
    private var recoil: Float = 0        // 0... kick
    private var recoilVel: Float = 0
    private var reload: Float = -1       // 0...1 while reloading
    private var reloadDur: Float = 1
    private var raise: Float = 1         // 0 = lowered (switching) ... 1 = up
    private var raiseTarget: Float = 1
    private var pendingWeapon: (Blaster, WeaponSkin?)?
    private var adsBlend: Float = 0
    private var time: Float = 0
    private var shells: [(ModelEntity, SIMD3<Float>, Float)] = []
    var aiming = false
    var beamColor: UIColor = UIColor(hex: 0x3DF5FF)
    /// Hide the model (sniper scope view).
    var hidden = false { didSet { holder.isEnabled = !hidden } }

    init() {
        let tex = ModelLibrary.texture("fx_flash")
        if let tex {
            flash = ModelEntity(mesh: .generatePlane(width: 0.12, height: 0.12), materials: [FX.sprite(tex, color: UIColor(hex: 0xFFE6A8), alpha: 1)])
        } else {
            flash = ModelEntity(mesh: .generateSphere(radius: 0.02), materials: [FX.glow(.white)])
        }
        flash.isEnabled = false
        flashLight.light.color = UIColor(hex: 0xFFD9A0)
        flashLight.light.intensity = 0
        flashLight.light.attenuationRadius = 1.2
        root.addChild(holder)
        holder.addChild(flash)
        holder.addChild(flashLight)
    }

    // MARK: weapon

    /// Show a weapon. `animated` lowers the current one first (weapon switch).
    func set(_ b: Blaster, skin: WeaponSkin?, animated: Bool) {
        if animated && model != nil {
            pendingWeapon = (b, skin)
            raiseTarget = 0
            return
        }
        install(b, skin: skin)
    }

    private func install(_ b: Blaster, skin: WeaponSkin?) {
        model?.removeFromParent()
        blaster = b
        self.skin = skin
        reload = -1
        if let built = ModelLibrary.entity(b.model, skin: skin) {
            let e = built.0, m = built.1
            e.scale = SIMD3<Float>(repeating: b.hold.scale)
            holder.addChild(e)
            model = e
            mesh = m
            flash.position = m.muzzle * b.hold.scale + SIMD3<Float>(0, 0, -0.02)
            flashLight.position = flash.position
        } else {
            model = nil
            mesh = nil
        }
        let s: Float = b.cls == .shotgun || b.cls == .launcher ? 1.6 : (b.cls == .pistol ? 0.8 : 1.1)
        flash.scale = SIMD3<Float>(repeating: s)
    }

    /// World-space muzzle point (for tracers).
    func muzzleWorld() -> SIMD3<Float>? {
        guard let model, let mesh, !hidden else { return nil }
        return model.convert(position: mesh.muzzle, to: nil)
    }

    // MARK: actions

    func fire() {
        recoilVel += blaster.recoil * (aiming ? 0.55 : 1)
        flashT = 0.055
        flash.isEnabled = true
        flash.orientation = simd_quatf(angle: Float.random(in: 0...(2 * .pi)), axis: [0, 0, 1])
        let jitter = Float.random(in: 0.8...1.25)
        let base: Float = blaster.cls == .shotgun || blaster.cls == .launcher ? 1.6 : (blaster.cls == .pistol ? 0.8 : 1.1)
        flash.scale = SIMD3<Float>(repeating: base * jitter)
        flashLight.light.intensity = 9000
        if blaster.cls != .launcher { ejectCell() }
    }

    func startReload(duration: Double) {
        reload = 0
        reloadDur = Float(max(0.3, duration))
    }

    func cancelReload() { reload = -1 }

    /// A little glowing "light cell" pops out of the ejection port (laser-tag stand-in for a shell casing).
    private func ejectCell() {
        guard let mesh else { return }
        let s = blaster.hold.scale
        let port = SIMD3<Float>(mesh.bboxMax.x * s, mesh.bboxMax.y * s * 0.6, (mesh.bboxMin.z * 0.15 + mesh.bboxMax.z * 0.1) * s)
        let c = ModelEntity(mesh: .generateBox(width: 0.006, height: 0.006, depth: 0.016, cornerRadius: 0.002),
                            materials: [FX.glow(beamColor, alpha: 0.95)])
        c.position = holder.position + port
        root.addChild(c)
        let v = SIMD3<Float>(Float.random(in: 0.35...0.55), Float.random(in: 0.35...0.6), Float.random(in: -0.05...0.1))
        shells.append((c, v, 0.45))
        if shells.count > 12 { shells.first?.0.removeFromParent(); shells.removeFirst() }
    }

    // MARK: per frame

    func update(dt: Float, core: ArenaCore) {
        time += dt
        // switch: lower, swap, raise
        let rs: Float = 7
        if raise < raiseTarget { raise = min(raiseTarget, raise + dt * rs) }
        if raise > raiseTarget { raise = max(raiseTarget, raise - dt * rs) }
        if raise <= 0.001, let p = pendingWeapon {
            pendingWeapon = nil
            install(p.0, skin: p.1)
            raiseTarget = 1
        }
        // recoil spring
        recoil += recoilVel * dt * 22
        recoilVel *= max(0, 1 - dt * 18)
        recoil *= max(0, 1 - dt * 9)
        // flash
        if flashT > 0 {
            flashT -= dt
            if flashT <= 0 { flash.isEnabled = false; flashLight.light.intensity = 0 }
        }
        // reload
        var dip: Float = 0, roll: Float = 0, tilt: Float = 0
        if reload >= 0 {
            reload += dt / reloadDur
            let k = sin(min(1, reload) * .pi)
            dip = k * 0.07
            roll = k * 0.55
            tilt = k * 0.35
            if reload >= 1 { reload = -1 }
        }
        adsBlend += ((aiming ? 1 : 0) - adsBlend) * min(1, dt * 12)

        let h = blaster.hold
        let hip = h.position
        var ads = SIMD3<Float>(0, h.y * 0.55, h.z + 0.04)
        if let mesh { ads.y = -(mesh.muzzle.y * h.scale) - 0.028 }
        var p = hip + (ads - hip) * adsBlend
        // idle sway (breathing) + recoil push back
        let sway = (1 - adsBlend * 0.8)
        p.x += sin(time * 1.3) * 0.0025 * sway
        p.y += sin(time * 2.1) * 0.002 * sway - dip - (1 - raise) * 0.16
        p.z += recoil * 0.03
        holder.position = p
        let yaw = -0.07 * (1 - adsBlend)
        let pitch = 0.05 * (1 - adsBlend) + recoil * 0.22 + tilt - (1 - raise) * 0.5
        holder.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: roll, axis: [0, 0, 1])

        // ejected cells (camera space)
        var keep: [(ModelEntity, SIMD3<Float>, Float)] = []
        for var s in shells {
            s.2 -= dt
            if s.2 <= 0 { s.0.removeFromParent(); continue }
            s.1.y -= 2.4 * dt
            s.0.position += s.1 * dt
            s.0.orientation = s.0.orientation * simd_quatf(angle: dt * 14, axis: [1, 0.3, 0])
            keep.append(s)
        }
        shells = keep
    }
}
