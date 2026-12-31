import RealityKit
import UIKit

/// The first-person weapon (bottom-right of the screen), animated like a real viewmodel:
/// - moving parts: slide / bolt / charging handle / pump / cylinder / hammer / trigger / magazine (from the baked model)
/// - recoil kick + spring recovery, sway that lags behind how you turn the phone, walk bob from how you move it
/// - aim-down-sights that lines the real sights up with the screen centre
/// - reloads per weapon type (magazine drop + new mag, shells into a pump gun, revolver cylinder), with matching sounds
/// - muzzle flash (star + side flames + light), smoke puffs, brass casings flying out of the ejection port.
/// Lives on the camera rig (camera space: +x right, +y up, -z forward).
final class WeaponRig {
    let root = Entity()                 // camera space
    private let holder = Entity()       // animated pose
    private var model: Entity?
    private var mesh: LMesh?
    private var parts: [String: Entity] = [:]
    private var rest: [String: Transform] = [:]
    private(set) var blaster: Blaster = Blaster.base
    private var skin: WeaponSkin?
    weak var core: ArenaCore?

    private let flash: ModelEntity
    private let flame: Entity
    private let flashLight = PointLight()
    private var flashT: Float = 0
    private var time: Float = 0

    // recoil springs (position z, pitch, yaw, roll)
    private var kick = SIMD4<Float>(repeating: 0)
    private var kickVel = SIMD4<Float>(repeating: 0)
    // sway / bob
    private var lastCamQ: simd_quatf?
    private var lastCamPos: SIMD3<Float>?
    private var sway = SIMD2<Float>(0, 0)
    private var speed: Float = 0
    private var bobPhase: Float = 0
    private var shakeAmt: Float = 0

    // part animation clocks (seconds since the event, -1 = idle)
    private var slideT: Float = -1
    private var cycleT: Float = -1      // pump / bolt-action cycle after a shot
    private var triggerT: Float = -1
    private var cylAngle: Float = 0
    private var cylTarget: Float = 0

    // reload
    private var reload: Float = -1       // 0...1 while reloading
    private var reloadDur: Float = 1
    private var reloadEvents: Set<Int> = []
    private var droppedMags: [(Entity, SIMD3<Float>, SIMD3<Float>, Float)] = []

    // switching
    private var raise: Float = 1         // 0 = lowered (switching) ... 1 = up
    private var raiseTarget: Float = 1
    /// Build 29: the draw is a spring (lowered → up with a small settle), not a linear slide.
    private var raiseV: Float = 0
    /// Build 29: gear recoil, its own spring per axis (back, up, pitch, yaw, roll) and the sway velocity.
    private var gk = [Float](repeating: 0, count: 5)
    private var gkV = [Float](repeating: 0, count: 5)
    private var swayV = SIMD2<Float>(0, 0)
    private var pendingWeapon: (Blaster, WeaponSkin?)?
    private var adsBlend: Float = 0

    // gloved first-person arms (children of the weapon model, posed offline per weapon)
    private var hands: Entity?
    private var handL: Entity?
    private var handLMag: Entity?
    private var restHandL: Transform?

    // build 32: gloved arms for the v3 gear (Hands32). They hang under the holder in gear space next to `spin`,
    // which carries the gear itself, so a spinning emote turns the gear between the fingers while the arms stay.
    private let spin = Entity()
    let armsCache = Hands32Cache<Entity>()
    private(set) var arms: Entity?
    private var armL: Entity?
    private var armLRest = Transform.identity
    private var idx0: Entity?
    private var idx1: Entity?
    private(set) var hold32: Hands32.Hold = .foreEnd
    private var triggerHold: Float = 0
    private var simpleArms: Set<ObjectIdentifier> = []
    private var fullArmMats: [ObjectIdentifier: [RealityKit.Material]] = [:]
    private var spinActive = false

    /// Ejected casings: 6 entities built once, hard cap of 6 live; the oldest is recycled when a 7th is needed.
    private struct Casing { let e: ModelEntity; var v: SIMD3<Float>; var spin: SIMD3<Float>; var life: Float; var clink: Bool }
    static let maxCasings = 6
    private var casingFree: [ModelEntity] = []
    private var casings = RecycleRing<Casing>(cap: WeaponRig.maxCasings)
    private var casingCount = 0
    /// The magazine's visible rounds (cached on install, toggled only when the state changes).
    private var ammoParts: [Entity] = []
    private var loadedShown: Bool?

    var aiming = false
    /// Build 8: fitted attachments (built once per weapon + set, re-used on every switch).
    private var attachCache: [String: Entity] = [:]
    private var opticRise: Float = 0
    private var suppressed = false
    private var laser: Entity?
    /// Inspect animation: 0...1 while the weapon is tilted for a look, -1 otherwise.
    private var inspectT: Float = -1
    var beamColor: UIColor = UIColor(hex: 0x3DF5FF)
    /// Hide the model (sniper scope view).
    var hidden = false { didSet { holder.isEnabled = !hidden } }

    init() {
        if let tex = ModelLibrary.texture("fx_flash") {
            flash = ModelEntity(mesh: .generatePlane(width: 0.12, height: 0.12), materials: [FX.sprite(tex, color: UIColor(hex: 0xFFE6A8), alpha: 1)])
        } else {
            flash = ModelEntity(mesh: .generateSphere(radius: 0.02), materials: [FX.glow(.white)])
        }
        flash.isEnabled = false
        flame = Entity()
        if let ft = ModelLibrary.texture("fx_mflame0") {
            // two crossed cards along the barrel, so the flame reads from the side as well as head-on
            for roll: Float in [0, .pi / 2] {
                let card = ModelEntity(mesh: .generatePlane(width: 0.16, depth: 0.07), materials: [FX.sprite(ft, color: UIColor(hex: 0xFFD38A), alpha: 1)])
                card.position = [0, 0, -0.08]
                card.orientation = simd_quatf(angle: roll, axis: [0, 0, 1]) * simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
                flame.addChild(card)
            }
        }
        flame.isEnabled = false
        flashLight.light.color = UIColor(hex: 0xFFC27A)
        flashLight.light.intensity = 0
        flashLight.light.attenuationRadius = 1.6
        flashLight.isEnabled = false
        root.addChild(holder)
        holder.addChild(spin)
        holder.addChild(flash)
        holder.addChild(flame)
        holder.addChild(flashLight)
        for _ in 0..<Self.maxCasings {
            let c = ModelEntity(mesh: FX.box(0.005, 0.005, 0.016, corner: 0.002), materials: [Self.brassMat])
            c.isEnabled = false
            root.addChild(c)
            casingFree.append(c)
        }
    }

    /// Test / diagnostics: casing entities that exist (fixed) and are flying now (never above the cap).
    var casingStats: (built: Int, live: Int) { (casingFree.count + casings.count, casings.count) }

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

    /// Build 25: play-with-friends tints the gear in your team colour and fires without any flash.
    var lightTag = false
    /// Build 25: every mode shows the original sci-fi gear (no real-world-looking firearms); its moving parts.
    private var gearAnim: ArenaGearFactory.Anim?
    /// Build 26: the v3 gear design on screen (placed by Viewmodel26) and its emitter point in gear space.
    private(set) var gearV3: GearDesign?
    private var gearMuzzle = SIMD3<Float>(0, 0, -0.2)
    private var gearFire: Float = 0

    /// The gear, sized to the old weapon's metadata (same grip and sight line, so the hands and the aim stay right).
    private func installGear(_ b: Blaster) -> Bool {
        guard let m = ModelLibrary.mesh(b.model)?.0, let built = ArenaGearFactory.build(model: b.gearKey, team: lightTag ? beamColor : nil, skin: lightTag ? nil : skin) else { return false }
        let e = built.0
        model = e
        mesh = m
        gearAnim = built.1
        ammoParts = []
        loadedShown = nil
        if let g = GearCatalog.design(b.gearKey), let mzz = g.muzzle, mzz.count == 3 {
            // build 26 arsenal v3: own frame in metres, placed by Viewmodel26 (no gloved hands: the gadget floats in
            // your view like a light tool, nothing covers the lower screen)
            gearV3 = g
            gearMuzzle = SIMD3<Float>(mzz[0], mzz[1], mzz[2])
            e.scale = .one
            spin.addChild(e)
            hands = nil; handL = nil; handLMag = nil; restHandL = nil
            attachArms(b.gearKey)
            if !lightTag { mountCharm() }
            flash.position = gearMuzzle + SIMD3<Float>(0, 0, -0.01)
            flame.position = gearMuzzle
            flashLight.position = gearMuzzle + SIMD3<Float>(0, 0.01, -0.03)
            flashLight.light.color = beamColor
            return true
        }
        gearV3 = nil
        detachArms()
        e.scale = SIMD3<Float>(repeating: b.hold.scale)
        holder.addChild(e)
        attachHands(to: e, model: b.model)
        if !lightTag { mountCharm() }
        let mz = m.muzzle * b.hold.scale
        flash.position = mz + SIMD3<Float>(0, 0, -0.02)
        flame.position = mz
        flashLight.position = mz + SIMD3<Float>(0, 0.02, -0.04)
        flashLight.light.color = beamColor
        return true
    }

    private func install(_ b: Blaster, skin: WeaponSkin?) {
        model?.removeFromParent()
        gearAnim = nil
        gearV3 = nil
        do {
            self.skin = skin
            blaster = b
            reload = -1; slideT = -1; cycleT = -1; triggerT = -1
            parts = [:]; rest = [:]
            cylAngle = 0; cylTarget = 0
            flash.isEnabled = false; flame.isEnabled = false; flashLight.isEnabled = false
            if installGear(b) { return }
        }
        blaster = b
        self.skin = skin
        reload = -1
        slideT = -1; cycleT = -1; triggerT = -1
        parts = [:]; rest = [:]
        cylAngle = 0; cylTarget = 0
        // build 19: a Pro set finish keeps its animated shader in matches and tints the muzzle light
        flashLight.light.color = UIColor(hex: ProCatalog.muzzle(forFinish: skin?.id ?? "") ?? 0xFFC27A)
        if let built = ModelLibrary.entity(b.gearKey, skin: skin, shader: skin?.isPro == true) {   // build 11: simple material in matches
            let e = built.0, m = built.1
            e.scale = SIMD3<Float>(repeating: b.hold.scale)
            holder.addChild(e)
            model = e
            mesh = m
            for c in e.children where !c.name.isEmpty {
                parts[c.name] = c
                rest[c.name] = c.transform
            }
            ammoParts = parts.values.compactMap { $0.findEntity(named: "ammo") }
            loadedShown = nil
            attachHands(to: e, model: b.model)
            mountAttachments(b, on: e, mesh: m)
            mountCharm()
            let mz = m.muzzle * b.hold.scale
            flash.position = mz + SIMD3<Float>(0, 0, -0.02)
            flame.position = mz
            flashLight.position = mz + SIMD3<Float>(0, 0.02, -0.04)
        } else {
            model = nil
            mesh = nil
            detachArms()
            hands = nil; handL = nil; handLMag = nil; restHandL = nil
            opticRise = 0; suppressed = false; laser = nil
        }
        let s: Float = b.cls == .shotgun || b.cls == .launcher ? 1.6 : (b.cls == .pistol ? 0.8 : 1.1)
        flash.scale = SIMD3<Float>(repeating: s)
        flame.scale = SIMD3<Float>(repeating: s)
    }

    /// The gloved arms holding this weapon: right hand on the grip, left on the handguard / pump / fore-grip, plus a
    /// second left hand that carries a fresh magazine during reloads.
    private func attachHands(to e: Entity, model: String) {
        hands = nil; handL = nil; handLMag = nil; restHandL = nil
        guard let built = ModelLibrary.entity("hands_" + model) else { return }
        let h = built.0
        h.name = "hands"
        e.addChild(h)
        hands = h
        handL = h.children.first { $0.name == "hand_l" }
        handLMag = h.children.first { $0.name == "hand_lmag" }
        restHandL = handL?.transform
        handLMag?.isEnabled = false
    }

    // MARK: build 32 arms

    /// The gloved arms for a v3 gear: built once per gear per rig (cache) and re-parented on every switch.
    private func attachArms(_ key: String) {
        detachArms()
        hold32 = Hands32.hold(key)
        guard Hands32.available(key), let a = armsCache.get(key, make: { ModelLibrary.entity(Hands32.model(key))?.0 }) else { return }
        a.transform = .identity
        holder.addChild(a)
        arms = a
        armL = a.children.first { $0.name == "hand_l" }
        armLRest = armL?.transform ?? .identity
        idx0 = a.children.first { $0.name == "idx_0" }
        idx1 = a.children.first { $0.name == "idx_1" }
        idx0?.isEnabled = true
        idx1?.isEnabled = false
        triggerHold = 0
        Perf30.handsTris = ModelLibrary.mesh(Hands32.model(key))?.0.triangleCount ?? 0
    }

    private func detachArms() {
        if let l = armL { l.transform = armLRest }
        idx0?.isEnabled = true
        idx1?.isEnabled = false
        arms?.removeFromParent()
        arms = nil; armL = nil; idx0 = nil; idx1 = nil
        spin.transform = .identity
        spinActive = false
    }

    /// The support arm during a reload (gear-space offset + roll about the wrist, Hands32.supportOffset).
    private func moveSupport(_ u: Float) {
        guard let l = armL else { return }
        let (o, r) = Hands32.supportOffset(hold32, u)
        var t = armLRest
        t.translation = armLRest.translation + o
        t.rotation = armLRest.rotation * simd_quatf(angle: r, axis: [0, 0, 1])
        l.transform = t
    }

    private func resetSupport() { if let l = armL { l.transform = armLRest } }

    /// Lowest effects level (hot phone / battery saver): the arms switch to one albedo-only material; back when it recovers.
    private func setArmsSimple(_ simple: Bool) {
        guard let a = arms else { return }
        let id = ObjectIdentifier(a)
        guard simple != simpleArms.contains(id) else { return }
        if simple { simpleArms.insert(id) } else { simpleArms.remove(id) }
        func walk(_ e: Entity) {
            if let m = e as? ModelEntity {
                let mid = ObjectIdentifier(m)
                if simple {
                    if fullArmMats[mid] == nil { fullArmMats[mid] = m.model?.materials }
                    m.model?.materials = [Hands32.simpleMaterial]
                } else if let full = fullArmMats[mid] {
                    m.model?.materials = full
                }
            }
            for c in e.children { walk(c) }
        }
        walk(a)
    }

    /// Test / diagnostics: arms on screen for this weapon, how many arm sets were built this rig, the support arm present.
    var armsStats: (shown: Bool, built: Int, support: Bool) { (arms != nil, armsCache.builds, armL != nil) }

    private func mountAttachments(_ b: Blaster, on e: Entity, mesh m: LMesh) {
        opticRise = b.attachments.map(AttachmentFactory.opticRise).max() ?? 0
        suppressed = b.attachments.contains(.suppressor)
        laser = nil
        guard !b.attachments.isEmpty else { return }
        let key = b.model + "|" + b.attachments.map(\.rawValue).joined(separator: ",")
        let g = attachCache[key] ?? AttachmentFactory.build(b.attachments, mesh: m)
        attachCache[key] = g
        g.removeFromParent()
        e.addChild(g)
        laser = g.findEntity(named: "laserBeam")
        // extended magazine: the weapon's own magazine part is lengthened downwards
        if b.attachments.contains(.extMag), let mag = parts["magazine"], var r = rest["magazine"] {
            r.scale = SIMD3<Float>(r.scale.x * 1.08, r.scale.y * 1.45, r.scale.z * 1.05)
            rest["magazine"] = r
            mag.transform = r
        }
    }

    // MARK: build 21: the equipped charm hangs from the weapon's charm slot (matches and Try it)

    private var charmRoot: Entity?
    private var charmPivot: Entity?
    private var charmSwing = CharmPendulum()
    private var lastHolderPos = SIMD3<Float>(repeating: 0)
    var charm: Charm? { didSet { if oldValue?.id != charm?.id { mountCharm() } } }
    /// Build 22: Try it shows the charm larger on the gun so a Pro set's charm reads in the range.
    var charmScale: Float = 1 { didSet { charmRoot?.scale = SIMD3<Float>(repeating: charmScale) } }

    private func mountCharm() {
        charmRoot?.removeFromParent(); charmRoot = nil; charmPivot = nil
        guard let c = charm, let e = model, let m = mesh else { return }
        var bmin = m.bboxMin, bmax = m.bboxMax
        if let g = gearV3 { (bmin, bmax) = Viewmodel26.bounds(g) }   // build 26: the v3 gear's own frame
        let len = max(0.05, bmax.z - bmin.z)
        let built = CharmModel.build(c, radius: CharmMount.radius(length: len))
        built.root.position = CharmMount.point(min: bmin, max: bmax)
        built.root.scale = SIMD3<Float>(repeating: charmScale)
        e.addChild(built.root)
        charmRoot = built.root
        charmPivot = built.pivot
        charmSwing = CharmPendulum()
    }

    /// Swing from the weapon's own motion (sway, recoil, reload) every frame.
    private func swingCharm(_ dt: Float) {
        guard let p = charmPivot, dt > 0 else { return }
        let hp = holder.position
        let v = (hp - lastHolderPos) / dt
        lastHolderPos = hp
        charmSwing.step(dt: dt, push: SIMD2<Float>(-v.x * 0.9, v.z * 0.9) * dt * 6)
        p.orientation = simd_quatf(angle: charmSwing.side, axis: [0, 0, 1]) * simd_quatf(angle: charmSwing.fore, axis: [1, 0, 0])
    }

    /// Builds a weapon's attachments ahead of play (loading screen), so a weapon switch only re-parents them.
    func prebuild(_ b: Blaster) {
        guard !b.attachments.isEmpty, let built = ModelLibrary.mesh(b.model) else { return }
        let key = b.model + "|" + b.attachments.map(\.rawValue).joined(separator: ",")
        if attachCache[key] == nil { attachCache[key] = AttachmentFactory.build(b.attachments, mesh: built.0) }
    }

    /// Tilt the weapon to the side for a look, then back (~2.2 s).
    func inspect() { if inspectT < 0 && reload < 0 { inspectT = 0; sound("foley_draw", 0.5) } }
    // build 28: emotes (emote wheel)
    private var emoteT: Float = -1
    private var emote: Emote28 = .twirl
    var emoting: Bool { emoteT >= 0 }
    func play(emote e: Emote28) {
        guard reload < 0, emoteT < 0 else { return }
        emote = e; emoteT = 0; inspectT = -1
        sound(e == .powerGlow ? "foley_charge" : "foley_draw", 0.6)
    }

    private func resetHands() {
        if let h = handL, let r = restHandL { h.transform = r; h.isEnabled = true }
        handLMag?.isEnabled = false
    }

    private var length: Float { guard let mesh else { return 0.5 }; return mesh.bboxMax.z - mesh.bboxMin.z }
    private var arch: String { mesh?.arch ?? "mag" }

    /// World-space muzzle point (for tracers).
    func muzzleWorld() -> SIMD3<Float>? {
        guard let model, !hidden else { return nil }
        if gearV3 != nil { return model.convert(position: gearMuzzle, to: core?.root) }
        guard let mesh else { return nil }
        return model.convert(position: mesh.muzzle, to: core?.root)
    }

    /// Show / hide the visible rounds (empty magazine).
    func setLoaded(_ loaded: Bool) {
        guard loadedShown != loaded else { return }
        loadedShown = loaded
        for a in ammoParts { a.isEnabled = loaded }
    }

    /// Extra jolt (explosions near you, getting tagged).
    func shake(_ k: Float) { shakeAmt = min(1.5, shakeAmt + MotionRule.weaponShake(k, reduced: MotionRule.current)) }

    // MARK: actions

    func fire() {
        if gearAnim != nil {
            // build 25: energy gear: a light kick, the core and rings flare; a short emitter glow in robot modes
            // (no flash in play-with-friends); never flame, smoke or casings
            let k = blaster.recoil * (aiming ? 0.4 : 0.7)
            kickVel += SIMD4<Float>(0.6 * k, 1.6 * k, Float.random(in: -0.3...0.3) * k, 0)
            // build 29: per-weapon kick (position + rotation) on its own springs; less when aiming
            let rp = Recoil29.profile(blaster)
            let ak: Float = aiming ? 0.45 : 1
            let side: Float = Bool.random() ? 1 : -1
            let imp: [Float] = [rp.back, rp.up, rp.pitch, rp.yaw * side, rp.roll * side]
            for i in 0..<5 { gkV[i] += imp[i] * ak * 16 }
            gearFire = 1
            // build 32: the index finger squeezes the trigger for a moment
            if idx1 != nil {
                triggerHold = Hands32.triggerTime
                idx0?.isEnabled = false
                idx1?.isEnabled = true
            }
            // energy bloom at the emitter in the weapon's own colour (pooled sprite; skipped when the phone is busy)
            if !lightTag, let core, core.perf.level >= 1, let mw = muzzleWorld() {
                let p = core.pose()
                let c = UIColor(hex: GearCatalog.design(blaster.gearKey)?.accent ?? 0x3DF5FF)
                core.sprite("fx_glow", at: mw + p.fwd * 0.015, size: 0.07, color: c, alpha: 0.55, life: 0.12, grow: 2.6)
            }
            inspectT = -1
            charmSwing.foreV += 3
            if !lightTag {
                flashT = 0.04
                flash.isEnabled = true
                flash.scale = SIMD3<Float>(repeating: 0.6)
            }
            return
        }
        charmSwing.foreV += 5
        charmSwing.sideV += Float.random(in: -2...2)
        let k = blaster.recoil * (aiming ? 0.55 : 1)
        kickVel += SIMD4<Float>(0.9 * k, 2.6 * k, Float.random(in: -0.6...0.6) * k, Float.random(in: -0.8...0.8) * k)
        flashT = 0.05
        flash.isEnabled = true
        flame.isEnabled = true
        flash.orientation = simd_quatf(angle: Float.random(in: 0...(2 * .pi)), axis: [0, 0, 1])
        flame.orientation = simd_quatf(angle: Float.random(in: -0.4...0.4), axis: [0, 0, 1])
        let jitter = Float.random(in: 0.8...1.25)
        let base: Float = blaster.cls == .shotgun || blaster.cls == .launcher ? 1.6 : (blaster.cls == .pistol ? 0.8 : 1.1)
        let sup: Float = suppressed ? 0.4 : 1
        flash.scale = SIMD3<Float>(repeating: base * jitter * sup)
        flame.scale = SIMD3<Float>(repeating: base * Float.random(in: 0.85...1.2) * sup)
        inspectT = -1
        // one muzzle light, reused; off entirely when the phone is busy or warm (and with a suppressor)
        let lit = (core?.perf.level ?? 2) >= 1 && !suppressed
        flashLight.isEnabled = lit
        flashLight.light.intensity = lit ? 14000 * jitter : 0
        slideT = 0
        triggerT = 0
        if parts["cylinder"] != nil { cylTarget += .pi / 3 }
        switch arch {
        case "pump": cycleT = 0       // pump after each shot, casing comes out at the back stroke
        case "bolt": cycleT = 0
        case "revolver", "cylinder": break
        default: ejectCasing()
        }
        // build 20: a faint heat haze at the muzzle (a soft, almost clear sprite; the camera image is never distorted)
        if let core, core.perf.level >= 1, let mw = muzzleWorld() {
            let p = core.pose()
            core.sprite("fx_glow", at: mw + p.fwd * 0.02, size: 0.05, color: UIColor(hex: 0xFFE2C0), alpha: 0.12, life: 0.22, grow: 2.2,
                        velocity: p.up * 0.05)
        }
        if let core, core.perf.level >= 1 || casingCount % 2 == 0, let mw = muzzleWorld() {
            let p = core.pose()
            core.sprite("fx_smoke", at: mw + p.fwd * 0.03, size: blaster.cls == .shotgun || blaster.cls == .launcher ? 0.12 : 0.06,
                        color: UIColor(white: 0.85, alpha: 1), alpha: 0.28, life: Float.random(in: 0.7...1.1), grow: 3.2,
                        velocity: p.up * 0.12 + p.fwd * 0.15, spin: Float.random(in: -1...1))
        }
    }

    func startReload(duration: Double) {
        Haptics.shared.reloadStart()   // build 35: unlatch click in the hand
        reload = 0
        reloadDur = Float(max(0.3, duration))
        reloadEvents = []
    }

    func cancelReload() {
        reload = -1
        resetParts()
    }

    private func resetParts() {
        for (k, e) in parts { if let t = rest[k] { e.transform = t } }
        parts["magazine"]?.isEnabled = true
        resetHands()
        resetSupport()
    }

    /// A brass casing (or a red shotgun shell) pops out of the ejection port.
    private func ejectCasing() {
        guard gearV3 == nil, let mesh else { return }   // build 26: light gear has no brass
        let s = blaster.hold.scale
        let port = (mesh.eject ?? SIMD3<Float>(mesh.bboxMax.x * 0.5, mesh.bboxMax.y * 0.5, mesh.bboxMin.z * 0.1)) * s
        let shell = blaster.cls == .shotgun
        let len: Float = shell ? 0.024 : (blaster.cls == .pistol || blaster.cls == .smg ? 0.009 : 0.016)
        let rad: Float = shell ? 0.0045 : (blaster.cls == .sniper ? 0.0035 : 0.0025)
        let mat = shell ? Self.shellMat : Self.brassMat
        // reuse a parked casing, or recycle the oldest one still flying (hard cap)
        let c: ModelEntity
        if let f = casingFree.popLast() { c = f } else if let old = casings.items.first { c = old.e } else { return }
        c.model?.mesh = FX.box(rad * 2, rad * 2, len, corner: rad * 0.9)   // cached mesh per size
        c.model?.materials = [mat]
        c.position = holder.convert(position: port, to: root)
        c.orientation = holder.orientation * simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        c.isEnabled = true
        let v = SIMD3<Float>(Float.random(in: 0.5...0.8), Float.random(in: 0.45...0.75), Float.random(in: 0.0...0.15))
        let spin = SIMD3<Float>(Float.random(in: 8...18), Float.random(in: -6...6), Float.random(in: 10...22))
        casingCount += 1
        casings.push(Casing(e: c, v: v, spin: spin, life: 0.55, clink: casingCount % 3 == 0))
    }

    private static let shellMat: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(red: 0.62, green: 0.08, blue: 0.06, alpha: 1))
        m.metallic = .init(floatLiteral: 0.2)
        m.roughness = .init(floatLiteral: 0.5)
        return m
    }()
    private static let brassMat: PhysicallyBasedMaterial = {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: UIColor(red: 0.86, green: 0.66, blue: 0.32, alpha: 1))
        m.metallic = .init(floatLiteral: 1)
        m.roughness = .init(floatLiteral: 0.28)
        return m
    }()

    private func dropMagazine() {
        guard let mag = parts["magazine"] else { return }
        let clone = mag.clone(recursive: true)
        clone.transform = Transform(matrix: mag.transformMatrix(relativeTo: root))
        clone.scale = SIMD3<Float>(repeating: blaster.hold.scale)
        root.addChild(clone)
        droppedMags.append((clone, SIMD3<Float>(Float.random(in: -0.05...0.05), -0.15, 0.05), SIMD3<Float>(Float.random(in: -3...3), 0, Float.random(in: -4...4)), 0.9))
        mag.isEnabled = false
    }

    private func sound(_ name: String, _ v: Float = 0.9) { SFX.shared.play(named: name, volume: v) }

    // MARK: per frame

    func update(dt: Float, core: ArenaCore) {
        time += dt
        swingCharm(dt)
        // switch: lower, swap, raise
        // build 29: lowering stays quick, the draw comes up on a soft spring
        if raiseTarget < raise {
            raise = max(raiseTarget, raise - dt * 7); raiseV = 0
        } else if raise < raiseTarget {
            let r = Recoil29.spring(raise, raiseV, target: raiseTarget, omega: 11, dt: dt)
            raise = min(1, r.0); raiseV = r.1
            if raiseTarget - raise < 0.002 { raise = raiseTarget; raiseV = 0 }
        }
        if raise <= 0.001, let p = pendingWeapon {
            pendingWeapon = nil
            install(p.0, skin: p.1)
            raiseTarget = 1
            sound("foley_draw", 0.7)
        }

        // camera motion -> sway (lag behind turns) and walk bob
        let pose = core.pose()
        let camQ = simd_quatf(simd_float3x3(columns: (pose.right, pose.up, -pose.fwd)))
        var angVel = SIMD3<Float>(0, 0, 0)
        if let lq = lastCamQ, dt > 0 {
            let dq = lq.inverse * camQ
            let ang = dq.angle > .pi ? dq.angle - 2 * .pi : dq.angle
            if abs(ang) > 1e-5 { angVel = dq.axis * ang / dt }
        }
        lastCamQ = camQ
        if let lp = lastCamPos, dt > 0 {
            let v = (pose.pos - lp) / dt
            let hs = min(2.5, sqrt(v.x * v.x + v.z * v.z))
            speed += (hs - speed) * min(1, dt * 6)
        }
        lastCamPos = pose.pos
        let swayTarget = SIMD2<Float>(max(-1, min(1, -angVel.y * 0.035)), max(-1, min(1, -angVel.x * 0.035)))
        // build 29: sway follows on a spring (lags, then settles) instead of a straight blend
        let sx = Recoil29.spring(sway.x, swayV.x, target: swayTarget.x, omega: 9, dt: dt)
        let sy = Recoil29.spring(sway.y, swayV.y, target: swayTarget.y, omega: 9, dt: dt)
        sway = SIMD2<Float>(sx.0, sy.0); swayV = SIMD2<Float>(sx.1, sy.1)
        // gear recoil springs (fast kick out, smooth return)
        for i in 0..<5 {
            let r = Recoil29.spring(gk[i], gkV[i], target: 0, omega: 16, dt: dt)
            gk[i] = r.0; gkV[i] = r.1
        }
        let moving = min(1, speed / 1.1)
        bobPhase += dt * (4 + 7 * moving)

        // recoil springs
        let stiff: Float = 240, damp: Float = 24
        kickVel += (-kick * stiff - kickVel * damp) * dt
        kick += kickVel * dt
        shakeAmt = max(0, shakeAmt - dt * 3)

        // flash
        if flashT > 0 {
            flashT -= dt
            flashLight.light.intensity *= 0.6
            if flashT <= 0 { flash.isEnabled = false; flame.isEnabled = false; flashLight.light.intensity = 0; flashLight.isEnabled = false }
        }

        animateParts(dt)
        if let g = gearAnim {
            gearFire = max(0, gearFire - dt * 5)
            g.step(dt, firing: gearFire)
        }
        if arms != nil {
            if triggerHold > 0 {
                triggerHold -= dt
                if triggerHold <= 0 { idx0?.isEnabled = true; idx1?.isEnabled = false }
            }
            setArmsSimple(core.perf.level == 0)
        }

        // reload pose
        var dip: Float = 0, roll: Float = 0, tilt: Float = 0, side: Float = 0
        var p28 = ReloadPose28.zero
        if reload >= 0 {
            reload += dt / reloadDur
            if gearV3 != nil {
                // build 28: every weapon has its own reload choreography and foley (Reload28)
                let st = Reload28.style(for: blaster.id), v = Reload28.variant(blaster.id)
                let u = min(1, reload)
                if arms != nil {
                    // build 32: the hands do the reload (support hand fetches and seats a cell); the gear only tilts,
                    // with each weapon's own foley re-timed to the hands
                    p28 = Hands32.reloadPose(hold32, u, sign: v.sign, amp: v.amp)
                    let cues = Reload28.cues(st), times = Hands32.cueTimes(count: cues.count)
                    for (i, c) in cues.enumerated() { once(200 + i, at: times[i], u) { sound(c.1, c.2) } }
                    moveSupport(u)
                } else {
                    p28 = Reload28.pose(st, u, sign: v.sign, amp: v.amp)
                    for (i, c) in Reload28.cues(st).enumerated() { once(200 + i, at: c.0, u) { sound(c.1, c.2) } }
                }
            } else {
                let k = smooth(min(1, reload) < 0.5 ? min(1, reload * 5) : min(1, (1 - reload) * 5))
                switch arch {
                case "pump":
                    dip = k * 0.03; roll = k * -0.35; tilt = k * 0.12; side = -k * 0.02
                case "revolver", "cylinder":
                    dip = k * 0.02; roll = k * 0.6; tilt = k * 0.25; side = -k * 0.03
                default:
                    dip = k * 0.045; roll = k * 0.45; tilt = k * 0.3
                }
                animateReload(min(1, reload))
            }
            if reload >= 1 {
                reload = -1; resetParts(); Haptics.shared.reloadDone()
                if gearV3 != nil { gearFire = 1; SFX.shared.play(.perk, volume: 0.25) }   // build 28: "ready" glow
            }
        }
        // build 28: emote animation (emote wheel); never while reloading
        var spinPose: ReloadPose28?
        if emoteT >= 0 {
            if reload >= 0 { emoteT = -1 } else {
                emoteT += dt / Float(max(0.3, emote.duration))
                if emoteT >= 1 { emoteT = -1 } else {
                    let e = emote.pose(emoteT)
                    if arms != nil && Hands32.spinsGear(emote) {
                        spinPose = e                       // build 32: the gear spins between the fingers
                    } else {
                        p28.dx += e.dx; p28.dy += e.dy; p28.dz += e.dz; p28.yaw += e.yaw; p28.pitch += e.pitch; p28.roll += e.roll
                    }
                    p28.glow = max(p28.glow, e.glow)
                }
            }
        }
        if p28.glow > 0, let g = gearAnim { g.step(0, firing: p28.glow) }
        adsBlend += ((aiming ? 1 : 0) - adsBlend) * min(1, dt * 11)

        if let g = gearV3 {
            // build 26: one screen-space rule for every weapon (Viewmodel26): low-right, consistent size, never over
            // the crosshair; aiming slides it a little inward only
            let a = smooth(adsBlend)
            let size = Float(GameConfig.settings.weaponSize / ViewmodelFit.defaultSize)
            let vb = core.view.bounds
            let aspect = vb.width > 1 && vb.height > 1 ? Float(vb.width / vb.height) : Viewmodel26.screenAspect
            let pl = Viewmodel26.place(g, aspect: aspect, ads: a, size: size)
            if abs(holder.scale.x - pl.scale) > 0.0005 { holder.scale = SIMD3<Float>(repeating: pl.scale) }
            var p = pl.translation
            let free = 1 - a * 0.6
            p.x += (sin(time * 1.3) * 0.0016 + sin(bobPhase) * 0.005 * moving) * free + sway.x * 0.012 * free + side
            p.y += (sin(time * 2.1) * 0.0013 - abs(cos(bobPhase)) * 0.004 * moving) * free - sway.y * 0.01 * free - dip - (1 - raise) * 0.17
            p.z += kick.x * 0.02 + gk[0]
            p.y += gk[1]
            // build 29: aiming raises the gear a little toward the line of sight and brings it closer
            p.y += a * 0.012; p.z -= a * 0.008
            // breathing: slow rise and fall, stronger at rest, calmer when aiming
            p.y += sin(time * 1.05) * 0.0012 * (1 - a * 0.7)
            if shakeAmt > 0 {
                p.x += Float.random(in: -1...1) * 0.003 * shakeAmt
                p.y += Float.random(in: -1...1) * 0.003 * shakeAmt
            }
            var iYaw: Float = 0, iRoll: Float = 0, iPitch: Float = 0
            if inspectT >= 0 {
                inspectT += dt / 2.2
                if inspectT >= 1 || aiming { inspectT = -1 } else {
                        let e = smooth(min(1, inspectT * 4)) * smooth(min(1, (1 - inspectT) * 4))
                        let sweep = sin(inspectT * .pi * 2) * 0.35
                        iYaw = e * (0.85 + sweep)
                        iRoll = -e * 0.55
                        iPitch = e * 0.18
                        p.x -= e * 0.05
                        p.y += e * 0.025
                        p.z += e * 0.06
                }
            }
            laser?.isEnabled = false
            p.x += p28.dx; p.y += p28.dy; p.z += p28.dz
            holder.position = p
            let draw = 1 - raise
            let yaw = sway.x * 0.1 * free + kick.z * 0.02 + gk[3] + iYaw + p28.yaw + draw * 0.25
            let pitch = kick.y * 0.03 + gk[2] + tilt + iPitch - draw * 0.55 + sway.y * 0.06 * free + p28.pitch
            let rollAll = roll + iRoll + kick.w * 0.02 + gk[4] + sin(bobPhase * 0.5) * 0.015 * moving * free - sway.x * 0.08 * free + p28.roll - draw * 0.35
            holder.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: rollAll, axis: [0, 0, 1]) * pl.rotation
            if let sp = spinPose {
                // camera-space emote offset into the holder's own (scaled, turned) frame
                let s = max(0.01, holder.scale.x)
                spin.position = holder.orientation.inverse.act(SIMD3<Float>(sp.dx, sp.dy, sp.dz)) / s
                spin.orientation = simd_quatf(angle: sp.yaw, axis: [0, 1, 0]) * simd_quatf(angle: sp.pitch, axis: [1, 0, 0]) * simd_quatf(angle: sp.roll, axis: [0, 0, 1])
                spinActive = true
            } else if spinActive {
                spin.transform = .identity
                spinActive = false
            }
        } else {
            let h = blaster.hold
            // build 10: smaller, lower and further by default; Settings › HUD sets size and reach (weapon FOV)
            let vmSize = Float(GameConfig.settings.weaponSize)
            let vmReach = Float(GameConfig.settings.weaponReach)
            // build 16: smaller and a little lower at hip; full size when aimed so the sights stay on the crosshair
            let shown = ViewmodelFit.scale(size: vmSize, adsBlend: smooth(adsBlend))
            if abs(holder.scale.x - shown) > 0.0005 { holder.scale = SIMD3<Float>(repeating: shown) }
            var hip = ViewmodelFit.hip(h.position, reach: vmReach)
            hip.y -= ViewmodelFit.hipExtraDrop
            hip.x *= ViewmodelFit.hipInward   // build 24: a little in from the right edge (whole receiver + hand in frame)
            var ads = SIMD3<Float>(0, h.y * 0.55, h.z + 0.05)
            if let mesh {
                // line of sight over the front sight, eye behind the rear sight area (stock runs past the camera,
                // like a cheek weld); handguns are held out in front
                let sight = mesh.sight ?? SIMD3<Float>(mesh.muzzle.x, mesh.muzzle.y + 0.02, mesh.bboxMax.z * 0.4)
                let k = h.scale * vmSize
                ads.x = -sight.x * k
                ads.y = -(sight.y + opticRise) * k - 0.003
                if blaster.cls == .pistol {
                    ads.z = -mesh.bboxMax.z * k - 0.14
                } else {
                    ads.z = -sight.z * k - 0.12
                }
            }
            let a = smooth(adsBlend)
            var p = hip + (ads - hip) * a
            let free = 1 - a * 0.85
            // breathing idle + walk bob + sway + recoil push-back
            p.x += (sin(time * 1.3) * 0.0022 + sin(bobPhase) * 0.007 * moving) * free + sway.x * 0.018 * free + side
            p.y += (sin(time * 2.1) * 0.0018 - abs(cos(bobPhase)) * 0.006 * moving) * free - sway.y * 0.014 * free - dip - (1 - raise) * 0.17
            p.z += kick.x * 0.028
            if shakeAmt > 0 {
                p.x += Float.random(in: -1...1) * 0.004 * shakeAmt
                p.y += Float.random(in: -1...1) * 0.004 * shakeAmt
            }
            var iYaw: Float = 0, iRoll: Float = 0, iPitch: Float = 0
            if inspectT >= 0 {
                inspectT += dt / 2.2
                if inspectT >= 1 || aiming { inspectT = -1 } else {
                    let e = smooth(min(1, inspectT * 4)) * smooth(min(1, (1 - inspectT) * 4))
                    let sweep = sin(inspectT * .pi * 2) * 0.35
                    iYaw = e * (0.85 + sweep)
                    iRoll = -e * 0.55
                    iPitch = e * 0.18
                    p.x -= e * 0.05
                    p.y += e * 0.025
                    p.z += e * 0.06
                }
            }
            laser?.isEnabled = !hidden && reload < 0 && inspectT < 0
            holder.position = p
            let yaw = ViewmodelFit.hipYaw * (1 - a) + sway.x * 0.12 * free + kick.z * 0.02 + iYaw
            let pitch = 0.045 * (1 - a) + kick.y * 0.03 + tilt + iPitch - (1 - raise) * 0.55 + sway.y * 0.08 * free
            let rollAll = roll + iRoll + kick.w * 0.02 + sin(bobPhase * 0.5) * 0.02 * moving * free - sway.x * 0.1 * free
            holder.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: rollAll, axis: [0, 0, 1])
        }

        // ejected casings (camera space)
        if casings.count > 0 {
            var parked: [ModelEntity] = []
            casings.retain { c in
                c.life -= dt
                if c.life <= 0 { c.e.isEnabled = false; parked.append(c.e); return false }
                if c.clink && c.life < 0.12 && c.life + dt >= 0.12 { SFX.shared.play(.casing, volume: 0.35) }
                c.v.y -= 3.2 * dt
                c.e.position += c.v * dt
                c.e.orientation = c.e.orientation * simd_quatf(angle: simd_length(c.spin) * dt, axis: simd_normalize(c.spin))
                return true
            }
            if !parked.isEmpty { casingFree.append(contentsOf: parked) }
        }
        // dropped magazines fall out of view
        var mags: [(Entity, SIMD3<Float>, SIMD3<Float>, Float)] = []
        for var m in droppedMags {
            m.3 -= dt
            if m.3 <= 0 { m.0.removeFromParent(); continue }
            m.1.y -= 2.8 * dt
            m.0.position += m.1 * dt
            m.0.orientation = m.0.orientation * simd_quatf(angle: simd_length(m.2) * dt + 1e-4, axis: simd_normalize(m.2 + SIMD3<Float>(0, 0.001, 0)))
            mags.append(m)
        }
        droppedMags = mags
    }

    private func smooth(_ x: Float) -> Float { let t = max(0, min(1, x)); return t * t * (3 - 2 * t) }

    private func offset(_ role: String, dz: Float = 0, dy: Float = 0, dx: Float = 0, rot: simd_quatf? = nil) {
        guard let e = parts[role], let r = rest[role] else { return }
        var t = r
        t.translation = r.translation + SIMD3<Float>(dx, dy, dz)
        if let rot { t.rotation = r.rotation * rot }
        e.transform = t
        // the support hand rides the pump
        if role == "pump", let h = handL, let rh = restHandL {
            var th = rh
            th.translation = rh.translation + SIMD3<Float>(dx, dy, dz)
            h.transform = th
        }
    }

    /// Per-shot mechanics: slide / bolt carrier slams back, trigger, hammer, revolver cylinder, pump or bolt cycle.
    private func animateParts(_ dt: Float) {
        let L = length
        if slideT >= 0 {
            slideT += dt
            let d: Float = 0.075
            let k: Float = slideT < d * 0.35 ? slideT / (d * 0.35) : max(0, 1 - (slideT - d * 0.35) / (d * 0.65))
            if reload < 0 {
                offset("slide", dz: k * L * 0.13)
                if arch == "mag" { offset("bolt", dz: k * L * 0.09) }
            }
            if slideT > d { slideT = -1; if reload < 0 { offset("slide"); if arch == "mag" { offset("bolt") } } }
        }
        if triggerT >= 0 {
            triggerT += dt
            let k = max(0, 1 - triggerT / 0.12)
            offset("trigger", rot: simd_quatf(angle: 0.35 * k, axis: [1, 0, 0]))
            offset("hammer", rot: simd_quatf(angle: -0.5 * (1 - k), axis: [1, 0, 0]))
            if triggerT > 0.12 { triggerT = -1; offset("trigger"); offset("hammer") }
        }
        if abs(cylTarget - cylAngle) > 0.0001 {
            cylAngle += (cylTarget - cylAngle) * min(1, dt * 22)
            if reload < 0 { offset("cylinder", rot: simd_quatf(angle: cylAngle, axis: [0, 0, 1])) }
        }
        if cycleT >= 0 && reload < 0 {
            cycleT += dt
            if arch == "pump" {
                // pump back then forward, starting just after the shot
                let s: Float = 0.2, d: Float = 0.34
                if cycleT > s {
                    let u = (cycleT - s) / d
                    let k = u < 0.5 ? smooth(u * 2) : smooth((1 - u) * 2)
                    offset("pump", dz: k * L * 0.1)
                    offset("bolt", dz: k * L * 0.07)
                    if u >= 0.45 && !reloadEvents.contains(900) { reloadEvents.insert(900); ejectCasing() }
                    if !reloadEvents.contains(901) { reloadEvents.insert(901); sound("foley_pump", 0.85) }
                    if u >= 1 { cycleT = -1; offset("pump"); offset("bolt"); reloadEvents.remove(900); reloadEvents.remove(901) }
                }
            } else if arch == "bolt" {
                let s: Float = 0.32, d: Float = 0.55
                if cycleT > s {
                    let u = (cycleT - s) / d
                    let k = u < 0.5 ? smooth(u * 2) : smooth((1 - u) * 2)
                    offset("bolt", dz: k * L * 0.11, rot: simd_quatf(angle: -0.9 * min(1, k * 3), axis: [0, 0, 1]))
                    if u >= 0.45 && !reloadEvents.contains(900) { reloadEvents.insert(900); ejectCasing() }
                    if !reloadEvents.contains(901) { reloadEvents.insert(901); sound("foley_bolt", 0.85) }
                    if u >= 1 { cycleT = -1; offset("bolt"); reloadEvents.remove(900); reloadEvents.remove(901) }
                }
            } else {
                cycleT = -1
            }
        }
    }

    private func once(_ id: Int, at t: Float, _ u: Float, _ action: () -> Void) {
        if u >= t && !reloadEvents.contains(id) { reloadEvents.insert(id); action() }
    }

    /// Reload choreography (u = 0...1 of the reload time).
    private func animateReload(_ u: Float) {
        let L = length
        switch arch {
        case "pump":
            // feed shells into the tube, then rack
            for i in 0..<4 {
                let t0 = 0.18 + Float(i) * 0.14
                once(10 + i, at: t0, u) { sound("foley_shell", 0.8) }
            }
            if u > 0.78 {
                let k = u < 0.86 ? smooth((u - 0.78) / 0.08) : smooth((0.94 - u) / 0.08)
                offset("pump", dz: max(0, k) * L * 0.1)
                once(20, at: 0.78, u) { sound("foley_pump", 0.9) }
            }
        case "revolver", "cylinder":
            // swing the cylinder out, dump, reload, close
            let out = u < 0.2 ? smooth(u / 0.2) : (u > 0.8 ? smooth((1 - u) / 0.2) : 1)
            let spin = u * 9
            offset("cylinder", dx: -out * L * 0.09, rot: simd_quatf(angle: cylAngle + spin, axis: [0, 0, 1]))
            offset("crane", dx: -out * L * 0.09)
            offset("barrel_hinge", rot: simd_quatf(angle: out * 0.45, axis: [1, 0, 0]))
            once(30, at: 0.12, u) { sound("foley_open", 0.8) }
            once(31, at: 0.4, u) { sound("foley_shell", 0.8) }
            once(32, at: 0.55, u) { sound("foley_shell", 0.8) }
            once(33, at: 0.82, u) { sound("foley_close", 0.9) }
        default:
            // magazine out (falls away), new one in, then rack the slide / charging handle / bolt
            once(40, at: 0.14, u) { dropMagazine(); sound("foley_mag_out", 0.9) }
            // support hand: drops away to fetch a magazine, brings it up into the well, then returns to the handguard
            if let h = handL, let rh = restHandL {
                let away: Float = u < 0.28 ? smooth(u / 0.28) : (u < 0.64 ? 1 : 1 - smooth((u - 0.64) / 0.22))
                var th = rh
                th.translation = rh.translation + SIMD3<Float>(-0.04, -0.26, 0.10) * away
                th.rotation = rh.rotation * simd_quatf(angle: 0.5 * away, axis: [0, 0, 1])
                h.transform = th
                h.isEnabled = !(handLMag != nil && u >= 0.3 && u < 0.64)
            }
            if let mag = parts["magazine"], let r = rest["magazine"] {
                let start: Float = handLMag != nil ? 0.3 : 0.42
                if u >= start {
                    mag.isEnabled = true
                    let k = smooth((u - start) / (0.62 - start))
                    var t = r
                    t.translation = r.translation + SIMD3<Float>(0, -(1 - k) * L * 0.36, (1 - k) * L * 0.05)
                    mag.transform = t
                    if let hm = handLMag {
                        hm.isEnabled = u < 0.64
                        hm.transform = t          // same pivot as the magazine: the glove holds it
                    }
                }
            }
            once(41, at: 0.6, u) { sound("foley_mag_in", 0.95) }
            if u > 0.72 && u < 0.92 {
                let w = (u - 0.72) / 0.2
                let k = w < 0.45 ? smooth(w / 0.45) : smooth((1 - w) / 0.55)
                offset("slide", dz: k * L * 0.13)
                offset("charging_handle", dz: k * L * 0.12)
                offset("bolt", dz: k * L * 0.1, rot: arch == "bolt" ? simd_quatf(angle: -0.9 * min(1, k * 3), axis: [0, 0, 1]) : nil)
            }
            once(42, at: 0.73, u) { sound(arch == "pistol" ? "foley_slide" : (arch == "bolt" ? "foley_bolt" : "foley_charge"), 0.95) }
        }
    }
}
