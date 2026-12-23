import ARKit
import Combine
import RealityKit
import UIKit

/// Shared AR stage: owns the ARView, the camera (real or preview), the per-frame loop, and light effects.
/// In the Simulator, on devices without world tracking, or in UI tests it runs a "preview" stage with a
/// virtual camera you can drag to look around, so menus and effects can still be exercised.
final class ArenaCore: NSObject, ARSessionDelegate {
    let view: ARView
    let isAR: Bool
    let root = AnchorEntity(world: .zero)
    private var camEntity: PerspectiveCamera?
    private var camAnchor: AnchorEntity?
    private(set) var yaw: Float = 0
    private(set) var pitch: Float = 0
    private var sub: Cancellable?
    private var fx: [FXItem] = []
    private(set) var time: Double = 0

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
        super.init()
        view.renderOptions.insert(.disableMotionBlur)
        view.renderOptions.insert(.disableDepthOfField)
        view.renderOptions.insert(.disablePersonOcclusion)
        view.scene.addAnchor(root)
        if !ar { setupPreviewStage() }
        sub = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            self?.tick(Float(e.deltaTime))
        }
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

    private func setupPreviewStage() {
        view.environment.background = .color(UIColor(hex: 0x07081A))
        let cam = PerspectiveCamera()
        cam.camera.fieldOfViewInDegrees = 62
        let a = AnchorEntity(world: SIMD3<Float>(0, 0, 0))
        a.addChild(cam)
        view.scene.addAnchor(a)
        camEntity = cam
        camAnchor = a
        // light + glowing floor grid so the virtual room reads as a space
        let light = DirectionalLight()
        light.light.intensity = 2500
        light.look(at: .zero, from: SIMD3<Float>(1, 3, 2), relativeTo: nil)
        root.addChild(light)
        let floorY: Float = -1.4
        let lineMat = FX.glow(UIColor(hex: 0x3DF5FF), alpha: 0.28)
        for i in -8...8 {
            let x = Float(i) * 0.75
            let l1 = ModelEntity(mesh: .generateBox(width: 0.012, height: 0.002, depth: 12), materials: [lineMat])
            l1.position = SIMD3<Float>(x, floorY, 0)
            let l2 = ModelEntity(mesh: .generateBox(width: 12, height: 0.002, depth: 0.012), materials: [lineMat])
            l2.position = SIMD3<Float>(0, floorY, x)
            root.addChild(l1); root.addChild(l2)
        }
        // distant star specks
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

    /// Drag-to-look for preview mode (degrees per point).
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
            m = view.session.currentFrame?.camera.transform ?? matrix_identity_float4x4
        } else {
            m = camEntity?.transformMatrix(relativeTo: nil) ?? matrix_identity_float4x4
        }
        let pos = SIMD3<Float>(m.columns.3.x, m.columns.3.y, m.columns.3.z)
        let fwd = -simd_normalize(SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        let up = simd_normalize(SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z))
        let right = simd_normalize(SIMD3<Float>(m.columns.0.x, m.columns.0.y, m.columns.0.z))
        return Pose(pos: pos, fwd: fwd, up: up, right: right)
    }

    /// Where beams leave from: a little below and to the side of the lens, like a held emitter.
    func muzzle(_ p: Pose) -> SIMD3<Float> { p.pos + p.fwd * 0.18 - p.up * 0.09 + p.right * 0.05 }

    // MARK: - Loop + effects

    private func tick(_ dt: Float) {
        let d = min(dt, 1.0 / 20)
        time += Double(d)
        updateFX(d)
        onFrame?(d)
    }

    func beam(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor, width: Float = 0.012, life: Float = 0.14) {
        let len = simd_length(b - a)
        guard len > 0.01 else { return }
        let core = ModelEntity(mesh: .generateBox(width: width * 0.45, height: width * 0.45, depth: len), materials: [FX.glow(.white, alpha: 0.95)])
        let glow = ModelEntity(mesh: .generateBox(width: width, height: width, depth: len), materials: [FX.glow(color, alpha: 0.55)])
        let e = Entity()
        e.addChild(glow); e.addChild(core)
        e.look(at: b, from: (a + b) / 2, relativeTo: nil)
        root.addChild(e)
        fx.append(FXItem(entity: e, velocity: .zero, life: life, maxLife: life, kind: .beam))
        // muzzle flash
        let flash = ModelEntity(mesh: .generateSphere(radius: width * 2.2), materials: [FX.glow(color, alpha: 0.8)])
        flash.position = a
        root.addChild(flash)
        fx.append(FXItem(entity: flash, velocity: .zero, life: 0.08, maxLife: 0.08, kind: .shrink))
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
        let ring = ModelEntity(mesh: .generateSphere(radius: size * 4), materials: [FX.glow(color, alpha: 0.35)])
        ring.position = p
        root.addChild(ring)
        fx.append(FXItem(entity: ring, velocity: .zero, life: 0.3, maxLife: 0.3, kind: .grow))
    }

    private func updateFX(_ dt: Float) {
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
            case .grow:
                f.entity.scale = SIMD3<Float>(repeating: 1 + (1 - k) * 3)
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
}

struct FXItem {
    enum Kind { case beam, spark, shrink, grow }
    let entity: Entity
    var velocity: SIMD3<Float>
    var life: Float
    let maxLife: Float
    let kind: Kind
}

enum FX {
    static func glow(_ c: UIColor, alpha: CGFloat = 1) -> UnlitMaterial {
        var m = UnlitMaterial(color: c.withAlphaComponent(1))
        if alpha < 0.999 { m.blending = .transparent(opacity: .init(scale: Float(alpha))) }
        return m
    }

    static func metal(_ c: UIColor = UIColor(hex: 0x1B1E2E)) -> SimpleMaterial {
        SimpleMaterial(color: c, roughness: 0.25, isMetallic: true)
    }
}
