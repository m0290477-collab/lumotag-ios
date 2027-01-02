import Combine
import RealityKit
import SwiftUI
import UIKit

// MARK: - Build 41 player body (owner 20:25 / 20:27 PST)

/// The operator drawn in 2D (store tiles, Look, mini profile, share card, results, snapshots): a front view of the
/// suit with its helmet, glowing trim and (optionally) the equipped weapon held across the chest.
struct SuitFigure: View {
    let spec: SuitSpec
    var weapon: String? = nil
    var skin: String? = nil
    var victory = false
    var body: some View {
        if let id = Suits41.id(for: spec), let card = Art.ui(Realism42.cardName(id)) {
            // build 42: the realistic operator's own lit portrait (rendered from the same 3D model)
            GeometryReader { g in
                ZStack {
                    Ellipse().fill(RadialGradient(colors: [Color(hex: spec.glow).opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: g.size.height * 0.3))
                        .frame(width: g.size.height * 0.5, height: g.size.height * 0.09)
                        .offset(y: g.size.height * 0.44)
                    Image(uiImage: card).resizable().interpolation(.high).scaledToFit()
                        .scaleEffect(victory ? 1.04 : 1)
                        .shadow(color: Color(hex: spec.glow).opacity(victory ? 0.5 : 0.25), radius: victory ? 14 : 6)
                }
                .frame(width: g.size.width, height: g.size.height)
            }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityIdentifier("suitFigure")
        } else {
            figure
        }
    }

    private var figure: some View {
        GeometryReader { g in
            let h = min(g.size.height, g.size.width * 2.2)
            ZStack {
                Ellipse().fill(RadialGradient(colors: [Color(hex: spec.glow).opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: h * 0.3))
                    .frame(width: h * 0.55, height: h * 0.1)
                    .offset(y: h * 0.47)
                Canvas { ctx, size in SuitFigure.draw(ctx, size, spec, victory: victory) }
                    .frame(width: h * 0.5, height: h)
                if let w = weapon {
                    Art.image(Art.thumb(w, skin ?? Catalog.weapon(w).defaultSkin)).resizable().scaledToFit()
                        .frame(width: h * 0.5)
                        .rotationEffect(.degrees(victory ? -60 : -24))
                        .offset(x: victory ? h * 0.08 : -h * 0.02, y: victory ? -h * 0.28 : -h * 0.08)
                        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("suitFigure")
    }

    static func draw(_ ctx: GraphicsContext, _ size: CGSize, _ s: SuitSpec, victory: Bool) {
        let w = size.width, h = size.height
        let armor = Color(hex: s.armor), under = Color(hex: s.under), glow = Color(hex: s.glow)
        let lit = armor.opacity(0.9)
        var sh: CGFloat = 0.5, hip: CGFloat = 0.32, leg: CGFloat = 0.13
        switch s.build {
        case .male: sh = 0.58
        case .female: sh = 0.46; hip = 0.36; leg = 0.12
        case .robot: sh = 0.56; leg = 0.15
        case .heavy: sh = 0.7; hip = 0.42; leg = 0.18
        case .scout: sh = 0.46; hip = 0.3; leg = 0.11
        case .neutral: break
        }
        let cx = w / 2
        func rect(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, _ c: Color, r: CGFloat = 0.02) {
            ctx.fill(Path(roundedRect: CGRect(x: cx + (x - rw / 2) * w, y: y * h, width: rw * w, height: rh * h), cornerRadius: r * w), with: .color(c))
        }
        // legs and boots
        for side: CGFloat in [-1, 1] {
            let x = side * hip * 0.32
            rect(x, 0.52, leg, 0.22, under, r: 0.04)
            rect(x, 0.72, leg * 1.18, 0.22, lit, r: 0.05)
            rect(x, 0.93, leg * 1.35, 0.05, under, r: 0.03)
            rect(x, 0.8, leg * 0.5, 0.012, glow)
        }
        // arms (victory: one arm up)
        for side: CGFloat in [-1, 1] {
            let up = victory && side > 0
            rect(side * sh * 0.56, up ? 0.12 : 0.27, 0.11, 0.24, under, r: 0.04)
            rect(side * sh * 0.56, up ? 0.06 : 0.47, 0.12, 0.08, lit, r: 0.04)
        }
        // torso + shoulders + trim
        rect(0, 0.42, hip, 0.12, under, r: 0.04)
        rect(0, 0.24, sh * 0.9, 0.22, armor, r: 0.06)
        rect(0, 0.24, sh * 0.9, 0.05, armor.opacity(0.7), r: 0.04)
        for side: CGFloat in [-1, 1] { rect(side * sh * 0.52, 0.22, 0.18, 0.07, lit, r: 0.05) }
        rect(0, 0.3, sh * 0.5, 0.014, glow)
        rect(0, 0.33, 0.04, 0.1, glow)
        // neck + helmet
        rect(0, 0.18, 0.1, 0.05, under, r: 0.03)
        switch s.helmet {
        case .visor:
            rect(0, 0.06, 0.26, 0.13, armor, r: 0.09)
            rect(0, 0.1, 0.2, 0.03, glow, r: 0.02)
        case .dome:
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 0.15 * w, y: 0.04 * h, width: 0.3 * w, height: 0.15 * h)), with: .color(armor))
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 0.1 * w, y: 0.075 * h, width: 0.2 * w, height: 0.08 * h)), with: .color(glow.opacity(0.75)))
        case .crest:
            rect(0, 0.06, 0.25, 0.13, armor, r: 0.08)
            rect(0, 0.015, 0.05, 0.07, glow, r: 0.02)
            rect(0, 0.11, 0.19, 0.025, glow, r: 0.02)
        case .mono:
            rect(0, 0.06, 0.28, 0.12, armor, r: 0.04)
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 0.035 * w, y: 0.1 * h, width: 0.07 * w, height: 0.035 * h)), with: .color(glow))
            rect(0.1, 0.02, 0.02, 0.05, under)
        case .horned:
            rect(0, 0.06, 0.26, 0.13, armor, r: 0.09)
            rect(0, 0.1, 0.2, 0.03, glow, r: 0.02)
            for side: CGFloat in [-1, 1] {
                var p = Path()
                p.move(to: CGPoint(x: cx + side * 0.11 * w, y: 0.07 * h))
                p.addLine(to: CGPoint(x: cx + side * 0.2 * w, y: 0.0))
                p.addLine(to: CGPoint(x: cx + side * 0.14 * w, y: 0.08 * h))
                p.closeSubpath()
                ctx.fill(p, with: .color(glow))
            }
        case .hood:
            rect(0, 0.05, 0.32, 0.15, under, r: 0.12)
            rect(0, 0.1, 0.18, 0.03, glow, r: 0.02)
        }
    }
}

// MARK: - Home: the operator holding the equipped weapon (3D on a phone, drawn elsewhere)

struct HomeOperator: View {
    let profile: Profile
    let openArmory: () -> Void
    let openLook: () -> Void
    var body: some View {
        let w = profile.equippedWeapon
        let spec = Suits41.spec(profile.wearing(.suit))
        if WeaponStage.twoD {
            GeometryReader { g in
                ZStack {
                    SuitFigure(spec: spec, weapon: w.id, skin: profile.equippedSkin)
                    // the weapon (chest) opens the Armory; the rest of the body opens Look
                    Color.clear.contentShape(Rectangle()).onTapGesture { Haptics.shared.ui(); openLook() }
                    Color.clear.frame(width: g.size.width * 0.5, height: g.size.height * 0.22).contentShape(Rectangle())
                        .position(x: g.size.width / 2, y: g.size.height * 0.4)
                        .onTapGesture { Haptics.shared.ui(); openArmory() }
                }
            }
        } else {
            OperatorStage3D(spec: spec, suitID: profile.wearing(.suit) ?? "suit.default", weapon: w, skin: profile.equippedSkin,
                            charm: profile.wearing(.charm).flatMap { Cosmetics.item($0) }.flatMap { Cosmetics.isDefault($0.id) ? nil : $0 },
                            onWeapon: openArmory, onBody: openLook)
                .accessibilityIdentifier("home.operator3d")
        }
    }
}

final class OperatorCoordinator: NSObject {
    weak var view: ARView?
    let pivot = Entity()
    var key = ""
    var yaw: Float = 0.35
    var zoom: Float = 1
    var pinchStart: Float = 1
    var dragging = false
    var sub: Cancellable?
    var onWeapon: (() -> Void)?
    var onBody: (() -> Void)?
    var glowParts: [ModelEntity] = []
    var glowHex: UInt32 = 0x45E6D6
    var pulse = false
    var clock: Float = 0

    /// One box collider around an entity's visual bounds (taps only need a box).
    static func boxCollider(_ e: Entity) {
        let b = e.visualBounds(relativeTo: e)
        let ext = b.extents
        guard ext.x.isFinite, ext.x > 0, ext.y > 0, ext.z > 0 else { e.generateCollisionShapes(recursive: false); return }
        var c = CollisionComponent(shapes: [ShapeResource.generateBox(size: ext).offsetBy(translation: b.center)])
        c.mode = .default
        e.components.set(c)
    }

    func load(_ spec: SuitSpec, suitID: String, weapon w: Weapon, skin: String, charm: Cosmetic?) {
        let k = suitID + "|" + w.id + "." + skin + "|" + (charm?.id ?? "")
        guard k != key else { return }
        key = k
        for c in Array(pivot.children) { c.removeFromParent() }
        glowParts.removeAll()
        // build 42: the realistic operator (its hands are posed on the rifle grips); the old figure only as a fallback
        // b45: the suit's own arm rig holds the weapon by its grip sockets (GripRig45); the b43/b42 baked pose only as fallback
        if let g = GripRig45.operatorEntity(suitID: suitID, weapon: w, skin: Catalog.skin(skin)) {
            let body = g.body
            // b46 (audit M4): one box for taps instead of a collision shape per part
            Self.boxCollider(body)
            pivot.addChild(body)
            pulse = Realism42.pulses(suitID)
            glowParts = body.children.compactMap { $0 as? ModelEntity }.filter { $0.name == "glow" }
            glowHex = Realism42.palette(suitID).glow
            let holder = Entity()
            holder.name = "weaponHolder"
            holder.addChild(g.gun)
            if let c = charm {
                Models41.part(holder, Models41.ball(0.03), Models41.glow(c.c1), g.pose.rightPalm + SIMD3<Float>(0.03, -0.09, 0.02))
            }
            Self.boxCollider(holder)
            pivot.addChild(holder)
            return
        }
        if let real = Realism43.suit(suitID) ?? Realism42.suit(suitID) {   // b43: baked sculpted-armour atlas
            let body = real.0
            let m = real.1
            body.generateCollisionShapes(recursive: true)
            pivot.addChild(body)
            pulse = Realism42.pulses(suitID)
            glowParts = body.children.compactMap { $0 as? ModelEntity }.filter { $0.name == "glow" }
            glowHex = Realism42.palette(suitID).glow
            let holder = Entity()
            holder.name = "weaponHolder"
            if let built = Models.weaponEntity(w, skin: Catalog.skin(skin)) {
                let wm = built.1
                let g0 = wm.grip
                let g1 = wm.gripL ?? (wm.grip + (wm.muzzle - wm.grip) * 0.45)
                let hand0 = m.grip
                let hand1 = m.gripL ?? (m.grip + SIMD3<Float>(0.3, 0, 0.2))
                let from = simd_normalize(g1 - g0), to = simd_normalize(hand1 - hand0)
                var q = simd_quatf(from: from, to: to)
                // roll about the barrel so the gun's top faces up
                let up = q.act([0, 1, 0])
                let want = SIMD3<Float>(0, 1, 0) - to * simd_dot(to, [0, 1, 0])
                let up2 = up - to * simd_dot(to, up)
                if simd_length(want) > 1e-3 && simd_length(up2) > 1e-3 {
                    let a = simd_normalize(up2), b = simd_normalize(want)
                    let ang = acos(max(-1, min(1, simd_dot(a, b))))
                    let sgn: Float = simd_dot(simd_cross(a, b), to) > 0 ? 1 : -1
                    q = simd_quatf(angle: ang * sgn, axis: to) * q
                }
                let gun = built.0
                gun.orientation = q
                gun.position = hand0 - q.act(g0)
                holder.addChild(gun)
                if let c = charm {
                    Models41.part(holder, Models41.ball(0.03), Models41.glow(c.c1), hand0 + SIMD3<Float>(0, -0.09, 0.03))
                }
            }
            holder.generateCollisionShapes(recursive: true)
            pivot.addChild(holder)
            return
        }
        pulse = false
        let body = Models41.operatorBody(spec)
        body.generateCollisionShapes(recursive: true)
        pivot.addChild(body)
        // the weapon across the chest, muzzle up and to the side, its skin facing the camera
        let holder = Entity()
        holder.name = "weaponHolder"
        if let built = Models.weaponEntity(w, skin: Catalog.skin(skin)) {
            let m = built.1
            let ext = m.bboxMax - m.bboxMin
            let center = (m.bboxMax + m.bboxMin) / 2
            let longest = max(ext.x, max(ext.y, ext.z))
            var d = m.muzzle - m.grip
            d.y = 0.15 * d.y
            let dir = simd_length(d) > 0.01 ? simd_normalize(d) : SIMD3<Float>(0, 0, -1)
            let q = Models41.rotZ(-0.45) * Models41.rotY(.pi / 2) * simd_quatf(from: dir, to: [0, 0, -1])
            let scale: Float = 0.78 / max(0.05, longest)
            let gun = built.0
            gun.orientation = q
            gun.position = -q.act(center) * scale
            gun.scale = SIMD3<Float>(repeating: scale)
            holder.addChild(gun)
            let grip = q.act(m.grip - center) * scale
            let fore = q.act((m.gripL ?? (m.grip + (m.muzzle - m.grip) * 0.45)) - center) * scale
            Models41.hand(holder, at: grip, spec: spec)
            Models41.hand(holder, at: fore, spec: spec)
            if let c = charm {
                let hex = c.c1
                Models41.part(holder, Models41.ball(0.035), Models41.glow(hex), grip + SIMD3<Float>(0, -0.1, 0.03))
                Models41.part(holder, Models41.box(0.004, 0.08, 0.004), Models41.metal(0x9AA8B2), grip + SIMD3<Float>(0, -0.05, 0.03))
            }
        }
        holder.position = [0.04, 1.1, 0.26]
        holder.generateCollisionShapes(recursive: true)
        pivot.addChild(holder)
    }

    func tick(_ dt: Float) {
        clock += dt
        if !dragging { yaw += dt * 0.25 }
        // legendary / mythic suits: their light seams breathe
        if pulse, !glowParts.isEmpty, Int(clock * 20) % 2 == 0 {
            let k = 2.2 + 1.6 * (0.5 + 0.5 * sin(clock * 2.4))
            let mat = Realism42.emissive(glowHex, k)
            for g in glowParts { g.model?.materials = [mat] }
        }
        pivot.scale = SIMD3<Float>(repeating: zoom)
        pivot.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
    }

    @objc func pan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: g.view)
        g.setTranslation(.zero, in: g.view)
        switch g.state {
        case .began, .changed: dragging = true; yaw += Float(t.x) * 0.012
        default: dragging = false
        }
    }
    @objc func pinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began: pinchStart = zoom; dragging = true
        case .changed: zoom = max(0.75, min(1.7, pinchStart * Float(g.scale)))
        default: dragging = false
        }
    }
    @objc func tap(_ g: UITapGestureRecognizer) {
        guard let v = view else { return }
        var e = v.entity(at: g.location(in: v))
        while let x = e {
            if x.name == "weaponHolder" { onWeapon?(); return }
            if x.name == "body" { onBody?(); return }
            e = x.parent
        }
    }
}

struct OperatorStage3D: UIViewRepresentable {
    let spec: SuitSpec
    let suitID: String
    let weapon: Weapon
    let skin: String
    let charm: Cosmetic?
    let onWeapon: () -> Void
    let onBody: () -> Void

    func makeCoordinator() -> OperatorCoordinator { OperatorCoordinator() }

    func makeUIView(context: Context) -> ARView {
        let c = context.coordinator
        c.onWeapon = onWeapon
        c.onBody = onBody
        return Self.buildView(c, spec: spec, suitID: suitID, weapon: weapon, skin: skin, charm: charm)
    }

    /// The Home stage (also used by the build 42 render snapshots).
    static func buildView(_ c: OperatorCoordinator, spec: SuitSpec, suitID: String, weapon: Weapon, skin: String, charm: Cosmetic?) -> ARView {
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        v.environment.background = .color(.clear)
        v.backgroundColor = .clear
        v.isOpaque = false
        let anchor = AnchorEntity(world: .zero)
        let cam = PerspectiveCamera()
        // b43 (owner IMG_0385: "so far away you can't tell what it is"): the camera frames the whole operator tightly,
        // head to boots filling the stage, and a front fill light makes dark suits read
        cam.camera.fieldOfViewInDegrees = 30
        cam.look(at: [0, 0.9, 0], from: [0, 1.05, 3.45], relativeTo: nil)
        anchor.addChild(cam)
        Realism42.applyEnvironment("env42_studio", to: v, exponent: 0.9)
        let fill = DirectionalLight()
        fill.light.intensity = 1_300
        fill.light.color = UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
        fill.look(at: [0, 1, 0], from: [-1.4, 1.3, 3.0], relativeTo: nil)
        anchor.addChild(fill)
        let key = DirectionalLight()
        key.light.intensity = 2_200
        key.shadow = DirectionalLightComponent.Shadow(maximumDistance: 6, depthBias: 2)
        key.look(at: [0, 1, 0], from: [1.2, 2.4, 2.4], relativeTo: nil)
        anchor.addChild(key)
        let rim = DirectionalLight()
        rim.light.intensity = 1_500
        rim.light.color = UIColor(red: 0.7, green: 0.85, blue: 1, alpha: 1)
        rim.look(at: [0, 1, 0], from: [-1.6, 1.6, -1.8], relativeTo: nil)
        anchor.addChild(rim)
        let glow = PointLight()
        glow.light.intensity = 7_000
        glow.light.attenuationRadius = 3
        glow.light.color = UIColor(red: CGFloat(weapon.beam.x), green: CGFloat(weapon.beam.y), blue: CGFloat(weapon.beam.z), alpha: 1)
        glow.position = [0, 1.2, 1.0]
        anchor.addChild(glow)
        anchor.addChild(c.pivot)
        v.scene.addAnchor(anchor)
        v.addGestureRecognizer(UIPanGestureRecognizer(target: c, action: #selector(OperatorCoordinator.pan(_:))))
        v.addGestureRecognizer(UIPinchGestureRecognizer(target: c, action: #selector(OperatorCoordinator.pinch(_:))))
        v.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(OperatorCoordinator.tap(_:))))
        c.view = v
        c.sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak c] e in c?.tick(Float(e.deltaTime)) }
        c.load(spec, suitID: suitID, weapon: weapon, skin: skin, charm: charm)
        return v
    }

    func updateUIView(_ v: ARView, context: Context) {
        let c = context.coordinator
        c.onWeapon = onWeapon
        c.onBody = onBody
        c.load(spec, suitID: suitID, weapon: weapon, skin: skin, charm: charm)
    }

    static func dismantleUIView(_ v: ARView, coordinator: OperatorCoordinator) {
        coordinator.sub?.cancel()
        coordinator.sub = nil
        v.scene.anchors.removeAll()
        // b46 (audit H7): leaving the screen frees suit maps
        Realism42.screenExit()
    }
}
