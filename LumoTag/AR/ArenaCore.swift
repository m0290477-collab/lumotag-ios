import ARKit
import Combine
import RealityKit
import UIKit

/// Shared AR stage: owns the ARView, the camera (real or preview), the per-frame loop, the first-person
/// weapon and all light effects. In the Simulator, on devices without world tracking, or in UI tests it runs a
/// "preview" stage with a virtual camera you can drag to look around, so menus and effects can still be exercised.
final class ArenaCore: NSObject, ARSessionDelegate {
    let view: ARView
    let isAR: Bool
    let root = AnchorEntity(world: .zero)
    /// Follows the camera; the first-person weapon lives here.
    let camRig: Entity
    let weapon: WeaponRig
    private var camEntity: PerspectiveCamera?
    private var camAnchor: AnchorEntity?
    private(set) var yaw: Float = 0
    private(set) var pitch: Float = 0
    private var sub: Cancellable?
    private var fx: [FXItem] = []
    private(set) var time: Double = 0
    private var floorMarker: Entity?
    private var floorTries = 0
    private var lastFloorTry: Double = -10
    /// Height of the real floor once ARKit found it (preview stage: the grid).
    private(set) var floorY: Float?
    private var shadowFloor: Entity?
    /// Cinematic post-processing (bloom, grade, vignette, grain).
    let post = PostFX()
    /// 1 = normal; < 1 = slow motion (final tag). The held weapon keeps real time.
    var timeScale: Float = 1

    var onFrame: ((Float) -> Void)?
    var onCollabData: ((ARSession.CollaborationData) -> Void)?
    var onAnchorsAdded: (([ARAnchor]) -> Void)?
    var onAnchorsUpdated: (([ARAnchor]) -> Void)?
    var onAnchorsRemoved: (([ARAnchor]) -> Void)?
    var onTracking: ((ARCamera.TrackingState) -> Void)?

    static var arAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        if ProcessInfo.processInfo.arguments.contains("-uitest") { return false }
        return ARWorldTrackingConfiguration.isSupported
        #endif
    }

    init(preferAR: Bool = true) {
        let ar = preferAR && Self.arAvailable
        isAR = ar
        view = ARView(frame: .zero, cameraMode: ar ? .ar : .nonAR, automaticallyConfigureSession: false)
        if ar {
            let a = AnchorEntity(.camera)
            camRig = a
        } else {
            camRig = Entity()
        }
        weapon = WeaponRig()
        super.init()
        view.renderOptions.insert(.disableMotionBlur)
        view.renderOptions.insert(.disableDepthOfField)
        // people occlusion stays ON: friends standing in front of a beam or drone hide it, like real objects
        view.scene.addAnchor(root)
        if ar, let a = camRig as? AnchorEntity {
            view.scene.addAnchor(a)
        } else {
            setupPreviewStage()
        }
        // soft key light so the held weapon reads well in dim rooms
        let key = DirectionalLight()
        key.light.intensity = 900
        key.light.color = UIColor(white: 1, alpha: 1)
        key.look(at: [0, 0, -1], from: [0.4, 0.8, 0.3], relativeTo: nil)
        camRig.addChild(key)
        camRig.addChild(weapon.root)
        sub = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            self?.tick(Float(e.deltaTime))
        }
        weapon.core = self
        post.attach(to: view)
        if !ar { floorY = Self.previewFloorY }
    }

    deinit { sub?.cancel() }

    // MARK: - Session

    func runAR(collaboration: Bool, images: Set<ARReferenceImage> = []) {
        guard isAR else { return }
        let c = ARWorldTrackingConfiguration()
        c.isCollaborationEnabled = collaboration
        c.planeDetection = collaboration ? [.horizontal, .vertical] : [.horizontal]
        c.environmentTexturing = .automatic
        c.isLightEstimationEnabled = true
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            c.frameSemantics.insert(.personSegmentationWithDepth)
        }
        if !images.isEmpty {
            c.detectionImages = images
            c.maximumNumberOfTrackedImages = min(images.count, 4)
        }
        view.session.delegate = self
        view.session.run(c, options: [.resetTracking, .removeExistingAnchors])
        addCoaching()
    }

    func pause() { if isAR { view.session.pause() } }

    var sessionID: String { view.session.identifier.uuidString }

    func receiveCollab(_ data: Data) {
        guard isAR,
              let cd = try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARSession.CollaborationData.self, from: data)
        else { return }
        view.session.update(with: cd)
    }

    static func encode(_ cd: ARSession.CollaborationData) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: cd, requiringSecureCoding: true)
    }

    private func addCoaching() {
        guard !view.subviews.contains(where: { $0 is ARCoachingOverlayView }) else { return }
        let o = ARCoachingOverlayView()
        o.session = view.session
        o.goal = .tracking
        o.activatesAutomatically = true
        o.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(o)
        NSLayoutConstraint.activate([
            o.leadingAnchor.constraint(equalTo: view.leadingAnchor), o.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            o.topAnchor.constraint(equalTo: view.topAnchor), o.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    func session(_ session: ARSession, didOutputCollaborationData data: ARSession.CollaborationData) {
        onCollabData?(data)
    }
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        DispatchQueue.main.async { self.onAnchorsAdded?(anchors) }
    }
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        DispatchQueue.main.async { self.onAnchorsUpdated?(anchors) }
    }
    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        DispatchQueue.main.async { self.onAnchorsRemoved?(anchors) }
    }
    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        let s = camera.trackingState
        DispatchQueue.main.async { self.onTracking?(s) }
    }

    // MARK: - Preview stage

    static let previewFloorY: Float = -1.4

    private func setupPreviewStage() {
        view.environment.background = .color(UIColor(hex: 0x0A1640))
        let cam = PerspectiveCamera()
        cam.camera.fieldOfViewInDegrees = 34   // vertical FOV close to an iPhone held in landscape
        let a = AnchorEntity(world: SIMD3<Float>(0, 0, 0))
        a.addChild(cam)
        view.scene.addAnchor(a)
        camEntity = cam
        camAnchor = a
        cam.addChild(camRig)
        let light = DirectionalLight()
        light.light.intensity = 2500
        light.look(at: .zero, from: SIMD3<Float>(1, 3, 2), relativeTo: nil)
        root.addChild(light)
        let floorY = Self.previewFloorY
        let lineMat = FX.glow(UIColor(hex: 0x3DF5FF), alpha: 0.28)
        for i in -8...8 {
            let x = Float(i) * 0.75
            let l1 = ModelEntity(mesh: .generateBox(width: 0.012, height: 0.002, depth: 12), materials: [lineMat])
            l1.position = SIMD3<Float>(x, floorY, 0)
            let l2 = ModelEntity(mesh: .generateBox(width: 12, height: 0.002, depth: 0.012), materials: [lineMat])
            l2.position = SIMD3<Float>(0, floorY, x)
            root.addChild(l1); root.addChild(l2)
        }
        var g = SeededRandom(seed: 99)
        let starMat = FX.glow(.white, alpha: 0.8)
        for _ in 0..<70 {
            let s = ModelEntity(mesh: .generateSphere(radius: 0.02), materials: [starMat])
            let th = Float(Double(g.next() % 6283) / 1000)
            let ph = Float(Double(g.next() % 1400) / 1000) - 0.2
            s.position = SIMD3<Float>(cos(th) * cos(ph) * 9, sin(ph) * 9, sin(th) * cos(ph) * 9)
            root.addChild(s)
        }
    }

    /// Drag-to-look for preview mode.
    func look(dx: Float, dy: Float) {
        guard !isAR else { return }
        yaw -= dx * 0.005
        pitch = max(-1.1, min(1.1, pitch - dy * 0.005))
        camEntity?.orientation = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3<Float>(1, 0, 0))
    }

    // MARK: - Camera

    struct Pose { var pos: SIMD3<Float>; var fwd: SIMD3<Float>; var up: SIMD3<Float>; var right: SIMD3<Float> }

    func pose() -> Pose {
        let m: simd_float4x4
        if isAR {
            // the rendering camera: already rotated for the current interface orientation (landscape left/right)
            m = view.cameraTransform.matrix
        } else {
            m = camEntity?.transformMatrix(relativeTo: nil) ?? matrix_identity_float4x4
        }
        let pos = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        let fwd = -simd_normalize(SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        let up = simd_normalize(SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z))
        let right = simd_normalize(SIMD3<Float>(m.columns.0.x, m.columns.0.y, m.columns.0.z))
        return Pose(pos: pos, fwd: fwd, up: up, right: right)
    }

    /// Where tracers leave from: the held weapon's muzzle (falls back to a point below the lens).
    func muzzle(_ p: Pose) -> SIMD3<Float> {
        if let w = weapon.muzzleWorld() { return w }
        return p.pos + p.fwd * 0.3 - p.up * 0.07 + p.right * 0.08
    }

    // MARK: - Loop

    private func tick(_ dt: Float) {
        let d = min(dt, 1.0 / 20)
        let sd = d * max(0.05, timeScale)
        time += Double(sd)
        weapon.update(dt: d, core: self)
        updateFX(sd)
        updateFloorMarker(d)
        post.hurt = max(0, post.hurt - d * 1.8)
        onFrame?(sd)
    }

    // MARK: - Floor marker (AR ground ring where the action is centred)

    func placeFloorMarker(near p: SIMD3<Float>) {
        floorMarker?.removeFromParent()
        let e = Entity()
        if let t = ModelLibrary.texture("fx_floor") {
            let plane = ModelEntity(mesh: .generatePlane(width: 1.4, depth: 1.4), materials: [FX.sprite(t, color: UIColor(hex: 0x3DF5FF), alpha: 0.75)])
            plane.name = "spin"
            e.addChild(plane)
            let glow = ModelEntity(mesh: .generatePlane(width: 2.2, depth: 2.2), materials: [FX.sprite(ModelLibrary.texture("fx_glow") ?? t, color: UIColor(hex: 0x2A6BFF), alpha: 0.35)])
            glow.position.y = -0.002
            e.addChild(glow)
        }
        e.position = SIMD3<Float>(p.x, p.y - 1.35, p.z)
        if !isAR { e.position.y = Self.previewFloorY + 0.003 }
        root.addChild(e)
        floorMarker = e
        floorTries = 0
        lastFloorTry = time
    }

    private func updateFloorMarker(_ dt: Float) {
        guard let m = floorMarker else { return }
        if let s = m.findEntity(named: "spin") {
            s.orientation = s.orientation * simd_quatf(angle: dt * 0.35, axis: [0, 1, 0])
            let k = 1 + 0.04 * sin(Float(time) * 2.4)
            s.scale = SIMD3<Float>(k, 1, k)
        }
        // snap to the real floor once ARKit finds it
        guard isAR, floorTries < 12, time - lastFloorTry > 0.8 else { return }
        lastFloorTry = time
        floorTries += 1
        let b = view.bounds
        guard b.width > 0 else { return }
        let pts = [CGPoint(x: b.midX, y: b.height * 0.85), CGPoint(x: b.midX, y: b.height * 0.65)]
        for pt in pts {
            if let hit = view.raycast(from: pt, allowing: .estimatedPlane, alignment: .horizontal).first {
                let c = hit.worldTransform.columns.3
                if c.y < pose().pos.y - 0.4 {
                    m.position.y = c.y + 0.004
                    floorTries = 99
                    setFloor(c.y)
                    break
                }
            }
        }
    }

    /// Real floor found: an invisible shadow-catcher plane (drones and debris cast soft shadows on your real floor,
    /// explosions light it up) and a soft overhead light that casts those shadows.
    private func setFloor(_ y: Float) {
        floorY = y
        guard isAR, shadowFloor == nil else { return }
        let holder = Entity()
        let plane = ModelEntity(mesh: .generatePlane(width: 14, depth: 14), materials: [OcclusionMaterial(receivesDynamicLighting: true)])
        holder.addChild(plane)
        let sun = DirectionalLight()
        sun.light.intensity = 1400
        sun.light.color = UIColor(white: 1, alpha: 1)
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 6, depthBias: 2)
        sun.look(at: [0, 0, 0], from: [0.6, 4, 0.9], relativeTo: nil)
        holder.addChild(sun)
        let p = pose().pos
        holder.position = SIMD3<Float>(p.x, y + 0.002, p.z)
        root.addChild(holder)
        shadowFloor = holder
    }

    // MARK: - Effects

    /// A short burst of real light (muzzle blasts, explosions) that also lights the room floor and nearby drones.
    func lightFlash(at p: SIMD3<Float>, color: UIColor, intensity: Float = 60000, radius: Float = 3, life: Float = 0.25) {
        let l = PointLight()
        l.light.color = color
        l.light.intensity = intensity
        l.light.attenuationRadius = radius
        l.position = p
        root.addChild(l)
        var item = FXItem(entity: l, velocity: .zero, life: life, maxLife: life, kind: .light)
        item.alpha = intensity
        fx.append(item)
    }

    /// Wreckage: dark metal chunks with hot glowing edges that tumble, fall, bounce on the floor and cool down.
    func debris(at p: SIMD3<Float>, color: UIColor, count: Int = 10, size: Float = 0.05, speed: Float = 1.6) {
        var hull = PhysicallyBasedMaterial()
        hull.baseColor = .init(tint: UIColor(white: 0.16, alpha: 1))
        hull.metallic = .init(floatLiteral: 0.85)
        hull.roughness = .init(floatLiteral: 0.38)
        var hot = PhysicallyBasedMaterial()
        hot.baseColor = .init(tint: UIColor(white: 0.1, alpha: 1))
        hot.emissiveColor = .init(color: color)
        hot.emissiveIntensity = 2.2
        for i in 0..<count {
            let s = size * Float.random(in: 0.45...1.2)
            let e = ModelEntity(mesh: .generateBox(width: s, height: s * Float.random(in: 0.2...0.6), depth: s * Float.random(in: 0.5...1.1), cornerRadius: s * 0.08),
                                materials: [i % 3 == 0 ? hot : hull])
            e.position = p + SIMD3<Float>(Float.random(in: -0.04...0.04), Float.random(in: -0.04...0.04), Float.random(in: -0.04...0.04))
            e.orientation = simd_quatf(angle: Float.random(in: 0...6.28), axis: simd_normalize(SIMD3<Float>(Float.random(in: -1...1), 1, Float.random(in: -1...1))))
            root.addChild(e)
            let dir = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.2...1.2), Float.random(in: -1...1)) + 0.0001)
            let l = Float.random(in: 1.6...2.6)
            var item = FXItem(entity: e, velocity: dir * speed * Float.random(in: 0.5...1.1), life: l, maxLife: l, kind: .debris)
            item.spinAxis = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -1...1), Float.random(in: -1...1)) + 0.0001)
            item.spin = Float.random(in: 4...14)
            fx.append(item)
            if i % 4 == 0 {
                sprite("fx_fire", at: e.position, size: s * 3, color: UIColor(hex: 0xFFB547), alpha: 0.8, life: 0.5, grow: 1.8, velocity: item.velocity * 0.4)
            }
        }
    }

    func beam(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor, width: Float = 0.012, life: Float = 0.1) {
        let len = simd_length(b - a)
        guard len > 0.01 else { return }
        let core = ModelEntity(mesh: .generateBox(width: width * 0.35, height: width * 0.35, depth: len), materials: [FX.glow(.white, alpha: 0.95)])
        let glow = ModelEntity(mesh: .generateBox(width: width, height: width, depth: len), materials: [FX.glow(color, alpha: 0.45)])
        let e = Entity()
        e.addChild(glow); e.addChild(core)
        e.look(at: b, from: (a + b) / 2, relativeTo: nil)
        root.addChild(e)
        fx.append(FXItem(entity: e, velocity: .zero, life: life, maxLife: life, kind: .beam))
    }

    /// A glowing billboard sprite (faces the camera every frame and fades out).
    @discardableResult
    func sprite(_ tex: String, at p: SIMD3<Float>, size: Float, color: UIColor, alpha: Float = 1, life: Float, grow: Float = 1,
                velocity: SIMD3<Float> = .zero, spin: Float = 0) -> Entity? {
        guard let t = ModelLibrary.texture(tex) else { return nil }
        let m = ModelEntity(mesh: .generatePlane(width: size, height: size), materials: [FX.sprite(t, color: color, alpha: alpha)])
        m.position = p
        root.addChild(m)
        var item = FXItem(entity: m, velocity: velocity, life: life, maxLife: life, kind: .sprite)
        item.grow = grow
        item.alpha = alpha
        item.texture = t
        item.color = color
        item.spin = spin
        item.angle = Float.random(in: 0...(2 * .pi))
        fx.append(item)
        return m
    }

    func burst(at p: SIMD3<Float>, color: UIColor, count: Int = 14, speed: Float = 1.4, size: Float = 0.018) {
        let mat = FX.glow(color, alpha: 0.95)
        let white = FX.glow(.white, alpha: 0.95)
        for i in 0..<count {
            let s = ModelEntity(mesh: .generateSphere(radius: size * Float.random(in: 0.6...1.3)), materials: [i % 3 == 0 ? white : mat])
            s.position = p
            let dir = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -1...1), Float.random(in: -1...1)) + 0.0001)
            root.addChild(s)
            let l = Float.random(in: 0.35...0.7)
            fx.append(FXItem(entity: s, velocity: dir * speed * Float.random(in: 0.5...1.2), life: l, maxLife: l, kind: .spark))
        }
        sprite("fx_glow", at: p, size: size * 9, color: color, alpha: 0.8, life: 0.25, grow: 1.8)
    }

    /// Small hit flash where a tracer lands.
    var tagEffect: TagEffect = .spark

    func impact(at p: SIMD3<Float>, color: UIColor) {
        sprite("fx_flash", at: p, size: 0.16, color: .white, alpha: 1, life: 0.08, grow: 1.3)
        sprite("fx_glow", at: p, size: 0.22, color: color, alpha: 0.9, life: 0.18, grow: 1.6)
        switch tagEffect {
        case .spark:
            burst(at: p, color: color, count: 6, speed: 0.9, size: 0.008)
        case .prism:
            for c in [0xFF4FD8, 0x3DF5FF, 0xB6FF3B, 0xFFB547] as [UInt32] { burst(at: p, color: UIColor(hex: c), count: 3, speed: 1.1, size: 0.008) }
        case .nova:
            sprite("fx_ring", at: p, size: 0.18, color: color, alpha: 1, life: 0.3, grow: 3.5)
            burst(at: p, color: color, count: 4, speed: 0.8, size: 0.008)
        case .star:
            sprite("fx_flash", at: p, size: 0.34, color: color, alpha: 1, life: 0.16, grow: 1.8, spin: 3)
            burst(at: p, color: .white, count: 5, speed: 1.2, size: 0.007)
        }
    }

    /// Light explosion: fireball, smoke, shock ring, sparks.
    func explosion(at p: SIMD3<Float>, color: UIColor, big: Bool = false, wreck: Bool = true) {
        let s: Float = big ? 2.2 : 1
        sprite("fx_flash", at: p, size: 0.5 * s, color: .white, alpha: 1, life: 0.12, grow: 1.6)
        for _ in 0..<(big ? 7 : 4) {
            let off = SIMD3<Float>(Float.random(in: -0.08...0.08), Float.random(in: -0.08...0.08), Float.random(in: -0.08...0.08)) * s
            sprite("fx_fire", at: p + off, size: Float.random(in: 0.25...0.4) * s, color: UIColor(hex: 0xFFB547), alpha: 0.95,
                   life: Float.random(in: 0.35...0.55), grow: 2.2, velocity: off * 2, spin: Float.random(in: -2...2))
        }
        for _ in 0..<(big ? 6 : 3) {
            let v = SIMD3<Float>(Float.random(in: -0.15...0.15), Float.random(in: 0.1...0.35), Float.random(in: -0.15...0.15)) * s
            sprite("fx_smoke", at: p, size: 0.3 * s, color: UIColor(white: 0.55, alpha: 1), alpha: 0.55, life: Float.random(in: 0.9...1.4),
                   grow: 2.6, velocity: v, spin: Float.random(in: -1...1))
        }
        sprite("fx_ring", at: p, size: 0.3 * s, color: color, alpha: 0.9, life: 0.35, grow: 4)
        burst(at: p, color: color, count: big ? 34 : 16, speed: big ? 2.4 : 1.5, size: big ? 0.02 : 0.014)
        lightFlash(at: p, color: UIColor(hex: 0xFFB070), intensity: big ? 220000 : 90000, radius: big ? 5 : 3, life: big ? 0.5 : 0.3)
        if wreck { debris(at: p, color: color, count: big ? 18 : 9, size: big ? 0.09 : 0.045, speed: big ? 2.2 : 1.6) }
        let d = simd_distance(p, pose().pos)
        if d < 2.5 { weapon.shake((big ? 1.2 : 0.6) * (1 - d / 2.5)) }
    }

    private func updateFX(_ dt: Float) {
        let cam = pose().pos
        var keep: [FXItem] = []
        keep.reserveCapacity(fx.count)
        for var f in fx {
            f.life -= dt
            if f.life <= 0 { f.entity.removeFromParent(); continue }
            let k = max(0.01, f.life / f.maxLife)
            switch f.kind {
            case .beam:
                f.entity.scale = SIMD3<Float>(k, k, 1)
            case .spark:
                f.entity.position += f.velocity * dt
                f.velocity *= (1 - 2.2 * dt)
                f.velocity.y -= 0.6 * dt
                f.entity.scale = SIMD3<Float>(repeating: k)
            case .shrink:
                f.entity.scale = SIMD3<Float>(repeating: k)
            case .light:
                if let l = f.entity as? PointLight { l.light.intensity = f.alpha * k * k }
            case .debris:
                f.velocity.y -= 3.6 * dt
                f.velocity *= (1 - 0.4 * dt)
                var np = f.entity.position + f.velocity * dt
                if let fy = floorY, np.y < fy + 0.012 {
                    np.y = fy + 0.012
                    f.velocity.y = abs(f.velocity.y) * 0.32
                    f.velocity.x *= 0.6; f.velocity.z *= 0.6
                    f.spin *= 0.5
                }
                f.entity.position = np
                f.entity.orientation = f.entity.orientation * simd_quatf(angle: f.spin * dt, axis: f.spinAxis)
                if k < 0.25 { f.entity.scale = SIMD3<Float>(repeating: max(0.01, k * 4)) }
            case .grow:
                f.entity.scale = SIMD3<Float>(repeating: 1 + (1 - k) * 3)
            case .sprite:
                f.entity.position += f.velocity * dt
                f.velocity *= (1 - 1.5 * dt)
                let p = f.entity.position(relativeTo: nil)
                f.entity.look(at: p + (p - cam), from: p, relativeTo: nil)
                f.angle += f.spin * dt
                f.entity.orientation = f.entity.orientation * simd_quatf(angle: f.angle, axis: [0, 0, 1])
                f.entity.scale = SIMD3<Float>(repeating: 1 + (1 - k) * (f.grow - 1))
                if let t = f.texture, let m = f.entity as? ModelEntity {
                    m.model?.materials = [FX.sprite(t, color: f.color, alpha: f.alpha * k)]
                }
            }
            keep.append(f)
        }
        fx = keep
    }

    /// Ray vs sphere: distance along the ray, or nil.
    static func rayHit(origin o: SIMD3<Float>, dir d: SIMD3<Float>, center c: SIMD3<Float>, radius r: Float, maxDist: Float = 30) -> Float? {
        let oc = c - o
        let t = simd_dot(oc, d)
        guard t > 0.05, t < maxDist else { return nil }
        let perp2 = simd_length_squared(oc) - t * t
        return perp2 <= r * r ? t : nil
    }

    /// Random direction inside a cone around `d` (radians).
    static func jitter(_ d: SIMD3<Float>, up: SIMD3<Float>, right: SIMD3<Float>, cone: Float) -> SIMD3<Float> {
        guard cone > 0 else { return d }
        let a = Float.random(in: 0...(2 * .pi)), r = cone * sqrt(Float.random(in: 0...1))
        return simd_normalize(d + right * (cos(a) * r) + up * (sin(a) * r))
    }
}

struct FXItem {
    enum Kind { case beam, spark, shrink, grow, sprite, light, debris }
    let entity: Entity
    var velocity: SIMD3<Float>
    var life: Float
    let maxLife: Float
    let kind: Kind
    var grow: Float = 1
    var alpha: Float = 1
    var texture: TextureResource? = nil
    var color: UIColor = .white
    var spin: Float = 0
    var angle: Float = 0
    var spinAxis = SIMD3<Float>(0, 1, 0)
}

enum FX {
    static func glow(_ c: UIColor, alpha: CGFloat = 1) -> UnlitMaterial {
        var m = UnlitMaterial(color: c.withAlphaComponent(1))
        if alpha < 0.999 { m.blending = .transparent(opacity: .init(scale: Float(alpha))) }
        return m
    }

    /// Soft glowing sprite: white-on-transparent texture tinted with `color`.
    static func sprite(_ t: TextureResource, color: UIColor, alpha: Float) -> UnlitMaterial {
        var m = UnlitMaterial()
        m.color = PhysicallyBasedMaterial.BaseColor(tint: color.withAlphaComponent(1), texture: MaterialParameters.Texture(t))
        m.blending = .transparent(opacity: PhysicallyBasedMaterial.Opacity(scale: max(0, min(1, alpha)), texture: MaterialParameters.Texture(t)))
        return m
    }

    static func metal(_ c: UIColor = UIColor(hex: 0x1B1E2E)) -> SimpleMaterial {
        SimpleMaterial(color: c, roughness: 0.25, isMetallic: true)
    }
}
