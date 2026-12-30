import Combine
import RealityKit
import SwiftUI

extension AppEnv {
    /// RealityKit rendering is skipped in the Simulator (CI has no Metal GPU) and in UI tests; 2D thumbnails are used instead.
    static var no3D: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return uiTest || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #endif
    }
}

/// Studio-lit 3D weapon on a turntable (menus and armory): glossy pedestal with a light ring, soft light shafts,
/// floating dust, key / rim / fill lights. Drag to spin it; a new weapon pops in with a reveal spin.
struct WeaponShowcase: View {
    var blaster: Blaster
    var skin: WeaponSkin?
    /// Inspect: the camera moves in and the weapon turns slowly so its details show.
    var inspect = false
    /// Home screen: the 3D turntable stops (2D picture instead) while a match is on screen, so it never renders
    /// a second 3D scene behind the game.
    var pauseInMatch = false
    /// Build 9: the 3D view is removed (no GPU work) while a sheet covers it or the phone is warm.
    var paused = false
    /// Build 21: a charm hanging from the charm slot; `closeUp` frames the charm (the gun turns around it);
    /// bump `fireTick` to make the weapon kick (the charm swings).
    var charm: Charm? = nil
    var closeUp = false
    var fireTick = 0
    /// Build 29: the Armory stage stays 3D even with Battery saver on, so upgrades (Lv2-Lv5 parts), attachments and
    /// previews always show on the model you picked (the static picture cannot show them).
    var live = false
    @ObservedObject private var activity = AppActivity.shared
    /// The one model key every path uses (3D and picture): the weapon's own gear design.
    static func modelKey(for b: Blaster) -> String { b.gearKey }
    static func useStatic(no3D: Bool, paused: Bool, inMatchPaused: Bool, saver: Bool, inspect: Bool, closeUp: Bool, charm: Bool, live: Bool) -> Bool {
        if no3D || paused || inMatchPaused { return true }
        return saver && !live && !inspect && !closeUp && !charm
    }
    var body: some View {
        ZStack {
            // pedestal glow
            // build 19: flexible (a fixed 320 pt glow pushed narrow panels wider than their frame, e.g. Store › Finishes)
            GeometryReader { g in
                Ellipse().fill(RadialGradient(colors: [(skin?.glow.map { Color(hex: $0) } ?? Theme.cyan).opacity(skin?.isPro == true ? 0.6 : 0.45), .clear],
                                              center: .center, startRadius: 0, endRadius: min(160, g.size.width / 2)))
                    .frame(width: min(320, g.size.width), height: min(70, g.size.height * 0.3))
                    .position(x: g.size.width / 2, y: g.size.height * 0.78)
            }
            // build 25 (battery): while Battery saver applies, menus show the static picture (Inspect / charm close-up stay 3D)
            if Self.useStatic(no3D: AppEnv.no3D, paused: paused, inMatchPaused: pauseInMatch && activity.inMatch, saver: PowerSaver25.now,
                              inspect: inspect, closeUp: closeUp, charm: charm != nil, live: live) {
                // build 29: the picture of THIS weapon's own design (build 28 showed the shared base model here, so the
                // Ishtar Bow appeared as the Marduk Storm blaster while Battery saver was on)
                StageArt29(blaster: blaster, skin: skin)
            } else {
                ShowcaseRepresentable(blaster: blaster, skin: skin, inspect: inspect, charm: charm, closeUp: closeUp, fireTick: fireTick)
            }
        }
        .accessibilityIdentifier("weaponShowcase")
        .accessibilityValue(Self.modelKey(for: blaster))
    }
}

private struct ShowcaseRepresentable: UIViewRepresentable {
    var blaster: Blaster
    var skin: WeaponSkin?
    var inspect = false
    var charm: Charm? = nil
    var closeUp = false
    var fireTick = 0

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ARView {
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        v.environment.background = .color(.clear)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.renderOptions.insert(.disableMotionBlur)
        v.renderOptions.insert(.disableDepthOfField)
        context.coordinator.setup(v)
        context.coordinator.charm = charm
        context.coordinator.closeUp = closeUp
        context.coordinator.lastFireTick = fireTick
        context.coordinator.show(blaster, skin: skin)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        v.addGestureRecognizer(pan)
        return v
    }

    func updateUIView(_ v: ARView, context: Context) {
        context.coordinator.charm = charm
        context.coordinator.closeUp = closeUp
        context.coordinator.show(blaster, skin: skin)
        context.coordinator.inspect = inspect
        if fireTick != context.coordinator.lastFireTick {
            context.coordinator.lastFireTick = fireTick
            context.coordinator.recoilKick()
        }
    }

    static func dismantleUIView(_ v: ARView, coordinator: Coordinator) { coordinator.teardown() }

    final class Coordinator: NSObject {
        private let anchor = AnchorEntity(world: .zero)
        private let turn = Entity()
        private let stage = Entity()
        private var current: String = ""
        private var sub: Cancellable?
        private var angle: Float = -0.4
        private var spinVel: Float = 0.55
        private var pop: Float = 1
        private var time: Float = 0
        private var dust: [ModelEntity] = []
        private var cam: PerspectiveCamera?
        private var ringEntity: ModelEntity?
        private var kick: DirectionalLight?
        private var rim: DirectionalLight?
        var inspect = false
        var charm: Charm?
        var closeUp = false
        var lastFireTick = 0
        private var charmPivot: Entity?
        private var swing = CharmPendulum()
        private var lastSpin: Float = 0
        private var recoil: Float = 0
        private var zoomK: Float = 0
        private var closeOffset: Float = 0
        /// Build 16: fit each weapon to the view (it used to be scaled by length only and hung off its grip pivot,
        /// so long guns ran off the left and the pistol came out huge and clipped).
        private weak var view: ARView?
        private var fitted: (entity: Entity, size: SIMD3<Float>, center: SIMD3<Float>)?
        private var fitAspect: Float = 0
        private static let fovY: Float = 28
        private static let camDistance: Float = 1.25

        func setup(_ v: ARView) {
            view = v
            let cam = PerspectiveCamera()
            cam.camera.fieldOfViewInDegrees = Self.fovY
            cam.position = [0, 0.1, Self.camDistance]
            cam.look(at: [0, 0, 0], from: cam.position, relativeTo: nil)
            anchor.addChild(cam)
            self.cam = cam
            // studio lights: warm key from above-front (with shadow), cool rim from behind, magenta kicker, soft fill
            let key = SpotLight()
            key.light.intensity = 90000
            key.light.innerAngleInDegrees = 25
            key.light.outerAngleInDegrees = 55
            key.light.attenuationRadius = 6
            key.light.color = UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
            key.shadow = SpotLightComponent.Shadow()
            key.look(at: [0, 0, 0], from: [0.5, 1.6, 1.0], relativeTo: nil)
            let rim = DirectionalLight()
            rim.light.intensity = 2600
            rim.light.color = UIColor(hex: 0xFFD9A0)   // build 33 warm gold rim (b10 cyan)
            rim.look(at: .zero, from: [-1, 0.5, -0.9], relativeTo: nil)
            let kick = DirectionalLight()
            kick.light.intensity = 900
            kick.light.color = UIColor(hex: 0xFFF4E8)   // build 19: neutral (the magenta kicker made Factory look purple)
            self.kick = kick
            self.rim = rim
            kick.look(at: .zero, from: [1.1, 0.2, -0.7], relativeTo: nil)
            let fill = PointLight()
            fill.light.intensity = 9000
            fill.light.attenuationRadius = 3
            fill.position = [0, -0.25, 0.9]
            anchor.addChild(key); anchor.addChild(rim); anchor.addChild(kick); anchor.addChild(fill)
            buildStage()
            anchor.addChild(stage)
            anchor.addChild(turn)
            v.scene.addAnchor(anchor)
            sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
                self?.tick(Float(e.deltaTime))
            }
        }

        private func buildStage() {
            // glossy dark pedestal disc
            var floor = PhysicallyBasedMaterial()
            floor.baseColor = .init(tint: UIColor(hex: 0x0B0B0D))   // build 33 obsidian
            floor.metallic = .init(floatLiteral: 0.9)
            floor.roughness = .init(floatLiteral: 0.28)
            let disc = ModelEntity(mesh: .generatePlane(width: 0.72, depth: 0.72, cornerRadius: 0.36), materials: [floor])
            disc.position = [0, -0.16, 0]
            stage.addChild(disc)
            if let t = ModelLibrary.texture("fx_ring") {
                let ring = ModelEntity(mesh: .generatePlane(width: 0.76, depth: 0.76), materials: [FX.sprite(t, color: UIColor(hex: 0xD4AF5A), alpha: 0.85)])
                ring.position = [0, -0.158, 0]
                stage.addChild(ring)
                ringEntity = ring
            }
            if let g = ModelLibrary.texture("fx_glow") {
                let pool = ModelEntity(mesh: .generatePlane(width: 1.1, depth: 1.1), materials: [FX.sprite(g, color: UIColor(hex: 0x8A6A2E), alpha: 0.40)])
                pool.position = [0, -0.161, 0]
                stage.addChild(pool)
            }
            // soft light shafts from above
            if let shaft = ModelLibrary.texture("fx_shaft") {
                for (x, tilt, c) in [(-0.32, 0.16, UIColor(hex: 0xFFE2A8)), (0.0, 0.0, UIColor.white), (0.34, -0.18, UIColor(hex: 0xE6C574))] as [(Float, Float, UIColor)] {
                    let s = ModelEntity(mesh: .generatePlane(width: 0.34, height: 1.3), materials: [FX.sprite(shaft, color: c, alpha: 0.16)])
                    s.position = [x, 0.42, -0.35]
                    s.orientation = simd_quatf(angle: tilt, axis: [0, 0, 1])
                    stage.addChild(s)
                }
            }
            // dust motes drifting up through the light
            let mat = FX.glow(.white, alpha: 0.55)
            for _ in 0..<36 {
                let d = ModelEntity(mesh: .generateSphere(radius: Float.random(in: 0.0015...0.004)), materials: [mat])
                d.position = [Float.random(in: -0.6...0.6), Float.random(in: -0.15...0.6), Float.random(in: -0.5...0.3)]
                stage.addChild(d)
                dust.append(d)
            }
        }

        private func refit(force: Bool = false) {
            guard let f = fitted, let v = view, v.bounds.height > 1 else { return }
            let a = Float(v.bounds.width / v.bounds.height)
            guard force || abs(a - fitAspect) > 0.02 else { return }
            fitAspect = a
            // farthest the drifting camera gets (+5 cm) minus a little for the swing toward it
            // build 22: the close-up frames the whole gun AND its hanging charm (build 21 zoomed 2.4x and cropped the gun)
            let k = closeUp ? CloseUpFit.scale(size: f.size, fovY: Self.fovY, distance: Self.camDistance + 0.05, aspect: a)
                            : ShowcaseFit.scale(size: f.size, fovY: Self.fovY, distance: Self.camDistance - 0.05, aspect: a)
            f.entity.scale = SIMD3<Float>(repeating: k)
            f.entity.position = -f.center * k
        }

        private func tick(_ dt: Float) {
            time += dt
            refit()
            zoomK += ((inspect ? 1 : 0) - zoomK) * min(1, dt * 4)
            if !closeUp && !inspect { spinVel += (0.55 - spinVel) * min(1, dt * 1.5) }
            if inspect && !closeUp {
                // build 27: Inspect holds a 3/4 hero angle (no camera pull-in); a drag turns it and it settles back
                spinVel *= max(0, 1 - dt * 2.5)
                angle += dt * spinVel
                let hero = Self.heroAngle + (MotionRule.current ? 0 : 0.18 * sin(time * 0.5))
                let twoPi = 2 * Float.pi
                var d = (hero - angle).truncatingRemainder(dividingBy: twoPi)
                if d > .pi { d -= twoPi } else if d < -.pi { d += twoPi }
                if abs(spinVel) < 0.6 { angle += d * min(1, dt * 1.6) }
            } else if closeUp {
                // build 22: keep the charm side toward the camera: a gentle sway around the side view; a drag turns
                // it and it settles back
                spinVel *= max(0, 1 - dt * 2.2)
                closeOffset += dt * spinVel
                closeOffset += (0 - closeOffset) * min(1, dt * 0.8)
                angle = .pi + closeOffset + (MotionRule.current ? 0 : 0.42 * sin(time * 0.45))
            } else if !inspect {
                angle += dt * spinVel
            }
            pop += (1 - pop) * min(1, dt * 7)
            // build 21: charm swing from the turn (spin speed changes) and from recoil kicks
            recoil += (0 - recoil) * min(1, dt * 9)
            if let p = charmPivot {
                let acc = (spinVel - lastSpin) / max(0.001, dt)
                swing.step(dt: dt, push: SIMD2<Float>(acc * 0.012 * dt + spinVel * 0.02 * dt * 6, 0))
                p.orientation = simd_quatf(angle: swing.side, axis: [0, 0, 1]) * simd_quatf(angle: swing.fore, axis: [1, 0, 0])
            }
            lastSpin = spinVel
            let wobble = 1 + (1 - pop) * 0.15 * sin(time * 30)
            turn.orientation = simd_quatf(angle: angle - .pi / 2, axis: [0, 1, 0]) * simd_quatf(angle: 0.08 + zoomK * 0.35 * sin(time * 0.6), axis: [1, 0, 0])
            turn.position.y = sin(angle * 1.7) * 0.012 + recoil * 0.02
            turn.scale = SIMD3<Float>(repeating: pop * wobble)
            for d in dust {
                d.position.y += dt * 0.03
                d.position.x += sin(time + d.position.z * 9) * dt * 0.01
                if d.position.y > 0.65 { d.position.y = -0.15 }
            }
            ringEntity?.orientation = simd_quatf(angle: time * 0.4, axis: [0, 1, 0])
            // slow camera drift
            if let cam {
                let p = SIMD3<Float>(sin(time * 0.21) * 0.05 * (1 - zoomK), 0.1 + sin(time * 0.17) * 0.02 + zoomK * 0.06, 1.25 - zoomK * Self.inspectPull)
                cam.look(at: [0, -0.01, 0], from: p, relativeTo: nil)
            }
        }

        /// Build 27: Inspect keeps the camera where it is (owner: the 0.7 m pull-in cut the weapon off) and turns the
        /// weapon to a 3/4 view instead.
        static let inspectPull: Float = 0
        static let heroAngle: Float = .pi + 0.62

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let v = Float(g.velocity(in: g.view).x)
            if g.state == .changed { spinVel = max(-9, min(9, v / 140)) }
        }

        /// Fire: the gun kicks up and the charm swings.
        func recoilKick() {
            recoil = 1
            swing.foreV += 6
            swing.sideV += Float.random(in: -2.5...2.5)
        }

        func show(_ b: Blaster, skin: WeaponSkin?) {
            let key = b.id + "|" + (skin?.id ?? "") + "|" + b.attachments.map(\.rawValue).joined(separator: ",") + "|" + (charm?.id ?? "") + (closeUp ? "|c" : "") + "|t\(UpgradeLook28.tunes[b.id] ?? 0)"
            guard key != current else { return }
            let first = current.isEmpty
            current = key
            for c in Array(turn.children) { c.removeFromParent() }
            // build 19: Pro set finishes get their own studio colours (rim + ring), free ones neutral light
            if let s = skin, s.isPro, let g = s.glow {
                rim?.light.color = UIColor(hex: g); rim?.light.intensity = 4200
                kick?.light.color = UIColor(hex: s.colorC); kick?.light.intensity = 1600
                if let t = ModelLibrary.texture("fx_ring") { ringEntity?.model?.materials = [FX.sprite(t, color: UIColor(hex: g), alpha: 0.95)] }
            } else {
                rim?.light.color = UIColor(hex: 0xFFD9A0); rim?.light.intensity = 2600
                kick?.light.color = UIColor(hex: 0xFFF4E8); kick?.light.intensity = 900
                if let t = ModelLibrary.texture("fx_ring") { ringEntity?.model?.materials = [FX.sprite(t, color: UIColor(hex: 0xD4AF5A), alpha: 0.85)] }
            }
            guard let built = ModelLibrary.entity(WeaponShowcase.modelKey(for: b), skin: skin) else { return }
            let m = built.1
            // build 21: the charm on its slot; a close-up centres the view on it (the gun turns around the charm)
            charmPivot = nil
            var centre = (m.bboxMax + m.bboxMin) / 2
            var fitSize = m.bboxMax - m.bboxMin
            if let c = charm {
                let len = max(0.05, m.bboxMax.z - m.bboxMin.z)
                let r = CharmMount.radius(length: len)
                let ch = CharmModel.build(c, radius: r)
                let slot = CharmMount.point(min: m.bboxMin, max: m.bboxMax)
                ch.root.position = slot
                built.0.addChild(ch.root)
                charmPivot = ch.pivot
                swing = CharmPendulum()
                if closeUp {
                    ch.root.scale = SIMD3<Float>(repeating: CloseUpFit.charmScale)
                    let box = CloseUpFit.box(gunMin: m.bboxMin, gunMax: m.bboxMax, slot: slot, radius: r)
                    centre = (box.0 + box.1) / 2
                    fitSize = box.1 - box.0
                }
            }
            // centred on its own bounding box and sized to fit the view (refit when the view's shape changes)
            fitted = (built.0, fitSize, centre)
            fitAspect = 0
            refit(force: true)
            if fitAspect == 0 {
                let len = max(0.05, m.bboxMax.z - m.bboxMin.z)
                built.0.scale = SIMD3<Float>(repeating: 0.78 / len)
                built.0.position = -(m.bboxMax + m.bboxMin) / 2 * (0.78 / len)
            }
            if !b.attachments.isEmpty { built.0.addChild(AttachmentFactory.build(b.attachments, mesh: m)) }
            if b.attachments.contains(.extMag), let mag = built.0.children.first(where: { $0.name == "magazine" }) {
                mag.scale = SIMD3<Float>(mag.scale.x * 1.08, mag.scale.y * 1.45, mag.scale.z * 1.05)
            }
            turn.addChild(built.0)
            if !first {
                // reveal: pop in with a quick spin
                pop = 0.55
                spinVel = 7
                SFX.shared.play(.whoosh, volume: 0.5)
            }
        }

        func teardown() { sub?.cancel() }
    }
}
