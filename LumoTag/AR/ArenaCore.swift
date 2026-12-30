import ARKit
import AVFoundation
import Combine
import RealityKit
import UIKit

/// Shared AR stage: owns the ARView, the camera (real or preview), the per-frame loop, the first-person
/// weapon and all light effects. In the Simulator, on devices without world tracking, or in UI tests it runs a
/// "preview" stage with a virtual camera you can drag to look around, so menus and effects can still be exercised.
final class ArenaCore: NSObject, ARSessionDelegate {
    let view: ARView
    let isAR: Bool
    /// World anchor; `root` (all match content) hangs under it so the sniper scope can magnify virtual content by
    /// transforming `root` alone (the camera image itself is never scaled).
    let stage = AnchorEntity(world: .zero)
    let root = Entity()
    private let zoomA = Entity()   // camera pose with a squash along its view axis
    private let zoomB = Entity()   // inverse camera pose
    /// Sniper scope: magnified camera crop inside the lens (AR only), built lazily.
    private(set) var lens: ScopeLens?
    /// > 1 while scoped: virtual content is magnified around the view axis to match the lens.
    private(set) var virtualZoom: Float = 1
    private var zoomTarget: Float = 1
    /// Solo turns this on (all its content lives under `root`); party keeps beacons on their own anchors.
    var virtualZoomEnabled = false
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
    /// Cheap blob shadows under drones (a soft dark disc on the real floor; no shadow-map rendering).
    private var blobs: [(target: Entity, blob: ModelEntity, size: Float)] = []
    /// Cinematic state (slow motion / hurt). Never post-processes the camera image.
    let post = PostFX()
    /// Frame-time / thermal guard: lowers effects automatically when the phone is busy or warm.
    let perf = PerfGuard()
    /// Build 16: the AR view's shape for the HUD (side bars).
    let stageLayout = StageLayout()
    private var config: ARWorldTrackingConfiguration?
    /// Build 8: shots mark the real room (decals, debris, camera-textured breaks).
    private(set) lazy var room = RoomDamage(core: self)
    private var roomReady = false
    /// Build 8: the entry gate enemies come out of.
    private(set) lazy var portal = PortalFX()
    /// Steady aim (Settings › Controls): a smoothed aim direction for shots.
    private var steadyFwd: SIMD3<Float>?
    var aimingDownSights = false
    private var running = false
    private var failRetries = 0
    private var lightsLive = 0

    /// Settings › Game › People occlusion (off by default; heavy). Only used where the iPhone supports it.
    static var occlusionWanted = false
    static var occlusionSupported: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth)
        #endif
    }

    /// One ARView for the whole app life (AR mode): created once, reused by every match, so the camera never has
    /// to be torn down and rebuilt between screens.
    private static var sharedARView: ARView?
    /// The arena that currently owns the camera session (a stale screen can never pause a newer match).
    private static weak var owner: ArenaCore?
    /// 1 = normal; < 1 = slow motion (final tag). The held weapon keeps real time.
    var timeScale: Float = 1

    var onFrame: ((Float) -> Void)?
    var onCollabData: ((ARSession.CollaborationData) -> Void)?
    var onAnchorsAdded: (([ARAnchor]) -> Void)?
    var onAnchorsUpdated: (([ARAnchor]) -> Void)?
    var onAnchorsRemoved: (([ARAnchor]) -> Void)?
    var onTracking: ((ARCamera.TrackingState) -> Void)?
    /// Build 14: the camera was interrupted (a call, Control Centre, another app took the camera). Solo pauses.
    var onInterrupted: (() -> Void)?
    /// Build 14: the camera cannot run. `true` = camera permission is off; `false` = it kept failing after retries.
    var onSessionProblem: ((Bool) -> Void)?

    /// LiDAR room mesh with classes (iPhone Pro models).
    static var sceneMeshSupported: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification)
        #endif
    }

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
        view = Self.makeView(ar: ar)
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
        // no synthetic noise added to virtual content (it read as a grainy / soft camera)
        view.renderOptions.insert(.disableCameraGrain)
        // drones have cheap blob shadows; RealityKit's automatic grounding shadows would add a shadow pass
        view.renderOptions.insert(.disableGroundingShadows)
        view.renderOptions.remove(.disableHDR)
        // build 16: Battery saver renders without HDR
        if PowerSaver25.now { view.renderOptions.insert(.disableHDR) }
        stage.addChild(zoomA)
        zoomA.addChild(zoomB)
        zoomB.addChild(root)
        view.scene.addAnchor(stage)
        if ar, let a = camRig as? AnchorEntity {
            view.scene.addAnchor(a)
        } else {
            setupPreviewStage()
        }
        // soft key light so the held weapon reads well in dim rooms
        let key = DirectionalLight()
        // build 30: softer, slightly warm key so the room's own light (environment texturing) dominates
        key.light.intensity = Realism30.keyLight
        key.light.color = UIColor(red: 1, green: 0.96, blue: 0.9, alpha: 1)
        key.look(at: [0, 0, -1], from: [0.4, 0.8, 0.3], relativeTo: nil)
        camRig.addChild(key)
        camRig.addChild(weapon.root)
        sub = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            self?.tick(Float(e.deltaTime))
        }
        weapon.core = self
        perf.presetCap = GameConfig.caps.maxLevel
        perf.expect30 = GameConfig.frameRate == 30
        perf.onLevel = { [weak self] l in self?.levelChanged(l) }
        DroneFactory.dynamicLights = perf.level >= 2
        if !ar { floorY = Self.previewFloorY }
    }

    deinit { sub?.cancel() }

    private static func makeView(ar: Bool) -> ARView {
        guard ar else { return ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false) }
        let v: ARView
        if let s = sharedARView {
            v = s
            for a in Array(v.scene.anchors) { v.scene.removeAnchor(a) }
            for sv in v.subviews where sv is ARCoachingOverlayView { sv.removeFromSuperview() }
        } else {
            v = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
            sharedARView = v
        }
        v.environment.background = .cameraFeed()
        return v
    }

    // MARK: - Session

    func runAR(collaboration: Bool, images: Set<ARReferenceImage> = []) {
        guard isAR, !running else { return }   // never re-run a live session (that blanks the camera)
        let c = ARWorldTrackingConfiguration()
        c.isCollaborationEnabled = collaboration
        c.planeDetection = collaboration ? [.horizontal, .vertical] : [.horizontal]
        // environment reflections for the metal weapons only while the phone is cool and at full effects; dropped
        // (and kept off for the match) once PerfGuard steps down
        // build 30: real-room reflections + light estimation are what make the gear and drones sit IN the room
        // (owner: "cartoon / virtual"); kept on in Battery saver while the phone is cool, dropped when hot or at the
        // lowest effects level
        c.environmentTexturing = Realism30.wantsEnvironment(level: perf.level, hot: perf.isHot) ? .automatic : .none
        c.isLightEstimationEnabled = true
        c.isAutoFocusEnabled = true
        // build 16: 30 fps by default (60 = Performance), always 30 when the phone is warm or Battery saver is on
        let saver = PowerSaver25.now
        let slow = perf.wantsLowPowerCamera || GameConfig.frameRate == 30 || saver
        if let f = Self.bestVideoFormat(lowPower: slow, saver: saver) { c.videoFormat = f; lowPowerVideo = slow }
        perf.expect30 = c.videoFormat.framesPerSecond <= 30
        applyViewAspect(c.videoFormat)
        applyRenderScale()
        // the first seconds of a camera start are slow by nature: no level changes (they reconfigure the session)
        perf.settle(3.5)
        StartupLog.mark("camera run \(Int(c.videoFormat.imageResolution.width))x\(Int(c.videoFormat.imageResolution.height))@\(c.videoFormat.framesPerSecond)")
        // room damage: LiDAR room mesh (collision only, no occlusion / physics pass) when the preset allows
        // build 11: only when an optional room feature asks for it (cover / treasure); marks use plane ray casts
        let mesh = GameConfig.wantsRoomMesh && GameConfig.caps.sceneMesh && Self.sceneMeshSupported && !perf.isHot && !collaboration
        if mesh {
            c.sceneReconstruction = .meshWithClassification
            view.environment.sceneUnderstanding.options = [.collision]
        } else {
            view.environment.sceneUnderstanding.options = []
        }
        room.setMeshActive(mesh)
        if occlusionOn { c.frameSemantics.insert(.personSegmentationWithDepth) }
        if !images.isEmpty {
            c.detectionImages = images
            c.maximumNumberOfTrackedImages = min(images.count, 4)
        }
        config = c
        running = true
        failRetries = 0
        Self.owner = self
        view.session.delegate = self
        view.session.run(c, options: [.resetTracking, .removeExistingAnchors])
        enforceNoZoom()
    }

    /// Camera format with the widest field of view that still runs at 60 fps (build 15: CameraFit.pick — the
    /// full-sensor 4:3 picture from the 1x wide camera, at most 1920 wide; 4K runs at 30 fps and heats the phone).
    /// `lowPower` (phone hot): a 30 fps format of the same shape. In AR the renderer follows the camera frame
    /// rate, so this halves GPU/CPU work while the iPhone cools down.
    static func bestVideoFormat(lowPower: Bool = false, saver: Bool = false) -> ARConfiguration.VideoFormat? {
        let all = ARWorldTrackingConfiguration.supportedVideoFormats
        let fs = all.map { f in
            CameraFit.Format(width: f.imageResolution.width, height: f.imageResolution.height, fps: f.framesPerSecond,
                             wideCamera: f.captureDeviceType == .builtInWideAngleCamera)
        }
        guard let i = CameraFit.pick(fs, lowPower: lowPower, saver: saver) else { return nil }
        return all[i]
    }

    /// Build 15: Settings › Graphics › Camera view (default Wide). Applied when the camera starts.
    static var cameraView: CameraView = .wide
    /// Width / height the AR view takes inside its screen, per AR view (nil = fill). Read by ARContainer.
    private(set) static var viewAspects: [ObjectIdentifier: CGFloat] = [:]
    static func viewAspect(for v: UIView) -> CGFloat? { viewAspects[ObjectIdentifier(v)] }

    /// Sizes the AR view to the camera picture (no crop zoom). The camera image itself is never scaled.
    private func applyViewAspect(_ f: ARConfiguration.VideoFormat?) {
        let key = ObjectIdentifier(view)
        if isAR, let f {
            let w = max(f.imageResolution.width, f.imageResolution.height)
            let h = min(f.imageResolution.width, f.imageResolution.height)
            Self.viewAspects[key] = CameraFit.aspect(Self.cameraView, camera: w / max(1, h))
        } else {
            Self.viewAspects[key] = nil
        }
        let a = Self.viewAspects[key]
        if stageLayout.aspect != a { stageLayout.aspect = a }
        view.superview?.setNeedsLayout()
        cameraInfoPending = isAR
    }
    /// Measured once per camera start for the FPS meter: picture size + horizontal field of view.
    private var cameraInfoPending = false
    private func measureCamera() {
        guard cameraInfoPending, let fr = view.session.currentFrame else { return }
        cameraInfoPending = false
        let res = fr.camera.imageResolution
        let fov = CameraFit.horizontalFOV(imageWidth: Float(res.width), fx: fr.camera.intrinsics.columns.0.x)
        let a = Self.viewAspect(for: view) ?? (view.bounds.height > 0 ? view.bounds.width / view.bounds.height : 0)
        let shown = Int((CameraFit.shownHeight(viewAspect: a, camera: res.width / max(1, res.height)) * 100).rounded())
        let z = enforceNoZoom()
        perf.cameraInfo = "\(Int(res.width))×\(Int(res.height)) · \(Int(fov.rounded()))° · \(shown)% · " + String(format: "%.1fx", z)
    }

    /// Build 25: the AR camera device must run at its minimum zoom (1.0 = the true 1x wide lens, no digital crop).
    /// ARKit normally leaves it there; this makes sure nothing (a previous session, the system) left it zoomed.
    /// Returns the zoom factor in use. The camera image itself is still never scaled by the app.
    @discardableResult
    func enforceNoZoom() -> Double {
        guard isAR, let dev = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera else { return 1 }
        let lo = Double(dev.minAvailableVideoZoomFactor), hi = Double(dev.maxAvailableVideoZoomFactor)
        let want = CameraZoom25.target(minAvailable: lo, maxAvailable: hi)
        if CameraZoom25.isZoomed(current: Double(dev.videoZoomFactor), minAvailable: lo) {
            do {
                try dev.lockForConfiguration()
                dev.videoZoomFactor = CGFloat(want)
                dev.unlockForConfiguration()
            } catch {}
        }
        return Double(dev.videoZoomFactor)
    }

    private var occlusionOn: Bool { Self.occlusionWanted && Self.occlusionSupported && perf.level >= 1 && !PowerSaver25.now }

    /// Build 16: render resolution. Battery saver 0.8; warm phone 0.9, hot 0.8 (PerfGuard.thermalRenderScale).
    /// Only AR (the preview stage stays native). Never below 0.75 so the camera picture stays clear.
    private func applyRenderScale() {
        guard isAR else { return }
        let native = view.traitCollection.displayScale > 0 ? view.traitCollection.displayScale : 3
        // build 25: always native (a lower scale made the camera picture itself soft — audit C4)
        let want = native * CGFloat(Camera25.renderScale)
        if abs(view.contentScaleFactor - want) > 0.01 { view.contentScaleFactor = want }
    }

    private var lowPowerVideo = false

    private func setDecorLights(_ on: Bool, in e: Entity) {
        for c in e.children {
            if c.name == "dynLight" { c.isEnabled = on } else if !c.children.isEmpty { setDecorLights(on, in: c) }
        }
    }

    /// Effects level / thermal state changed: lighten the AR session without resetting tracking (people occlusion
    /// paused, environment texturing off, 30 fps camera when the phone is hot, HDR off at the lowest level).
    private func levelChanged(_ level: Int) {
        DroneFactory.dynamicLights = level >= 2
        setDecorLights(level >= 2, in: root)
        if level == 0 || PowerSaver25.now { view.renderOptions.insert(.disableHDR) } else if !perf.isHot { view.renderOptions.remove(.disableHDR) }
        applyRenderScale()
        guard isAR, running, Self.owner === self, let c = config else { return }
        var changed = false
        if Self.occlusionWanted && Self.occlusionSupported {
            let has = c.frameSemantics.contains(.personSegmentationWithDepth)
            if has != occlusionOn {
                if occlusionOn { c.frameSemantics.insert(.personSegmentationWithDepth) } else { c.frameSemantics.remove(.personSegmentationWithDepth) }
                changed = true
            }
        }
        if !Realism30.wantsEnvironment(level: level, hot: perf.isHot), c.environmentTexturing != .none { c.environmentTexturing = .none; changed = true }
        // hot phone: stop rebuilding the room mesh (shots fall back to plane raycasts)
        if (level == 0 || perf.isHot), !c.sceneReconstruction.isEmpty {
            c.sceneReconstruction = []
            view.environment.sceneUnderstanding.options = []
            room.setMeshActive(false)
            changed = true
        }
        // build 16: warm (fair) already drops a 60 fps Performance camera to 30 fps (same picture shape)
        if perf.wantsLowPowerCamera && !lowPowerVideo,
           let f = Self.bestVideoFormat(lowPower: true, saver: PowerSaver25.now), f.framesPerSecond < c.videoFormat.framesPerSecond {
            c.videoFormat = f
            lowPowerVideo = true
            perf.expect30 = true
            changed = true
            applyViewAspect(f)
        }
        if changed { view.session.run(c) }   // no reset options: tracking carries on
    }

    func pause() {
        guard isAR, running else { return }
        running = false
        if Self.owner === self {
            view.session.pause()
            Self.owner = nil
        }
    }

    /// Back on screen after a pause: continue the same session (no reset, so the camera simply comes back).
    func resume() {
        guard isAR, !running, let c = config else { return }
        running = true
        Self.owner = self
        view.session.delegate = self
        view.session.run(c)
    }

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

    func session(_ session: ARSession, didOutputCollaborationData data: ARSession.CollaborationData) {
        onCollabData?(data)
    }
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        if room.meshActive { DispatchQueue.main.async { self.room.meshAnchors(anchors) } }
        guard onAnchorsAdded != nil else { return }
        DispatchQueue.main.async { self.onAnchorsAdded?(anchors) }
    }
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        if room.meshActive { DispatchQueue.main.async { self.room.meshAnchors(anchors) } }
        guard onAnchorsUpdated != nil else { return }
        DispatchQueue.main.async { self.onAnchorsUpdated?(anchors) }
    }
    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        if room.meshActive { DispatchQueue.main.async { self.room.meshAnchors(anchors, removed: true) } }
        guard onAnchorsRemoved != nil else { return }
        DispatchQueue.main.async { self.onAnchorsRemoved?(anchors) }
    }
    /// The camera session failed (e.g. a sensor hiccup): restart it a few times instead of leaving a black screen.
    func session(_ session: ARSession, didFailWithError error: Error) {
        let denied = (error as? ARError)?.code == .cameraUnauthorized
        DispatchQueue.main.async { [weak self] in
            guard let self, Self.owner === self, self.running, let c = self.config else { return }
            // build 14: permission off = retrying can never work; tell the screen instead of a frozen camera
            if denied { self.onSessionProblem?(true); return }
            guard self.failRetries < 3 else { self.onSessionProblem?(false); return }
            self.failRetries += 1
            self.onTracking?(.notAvailable)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.running, Self.owner === self else { return }
                self.view.session.run(c, options: [.resetTracking, .removeExistingAnchors])
            }
        }
    }
    /// Interruptions (a call, Control Centre, another app using the camera): ARKit resumes the same session by
    /// itself; we only show the "tracking limited" hint until tracking is back.
    func sessionWasInterrupted(_ session: ARSession) {
        DispatchQueue.main.async { self.onTracking?(.notAvailable); self.onInterrupted?() }
    }
    /// Build 23: after the app was away, ARKit tries to find the same room again instead of starting a new world.
    func sessionShouldAttemptRelocalization(_ session: ARSession) -> Bool { true }
    func sessionInterruptionEnded(_ session: ARSession) {
        // the same session carries on by itself; the player resumes from the pause card when ready
        DispatchQueue.main.async { self.failRetries = 0 }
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

    /// Aim-down-sights zoom. In AR the camera image is never scaled (a digital zoom is what made the feed soft in
    /// builds 3-4); only the preview stage narrows its virtual lens.
    func setZoom(_ z: Double) {
        guard !isAR else { camEntity?.camera.fieldOfViewInDegrees = 34; return }
        camEntity?.camera.fieldOfViewInDegrees = 34 / Float(max(1, z))
    }

    /// Sniper scope on/off. AR: a lens in the middle shows a magnified crop of the camera frame (Metal, outside the
    /// lens the feed is untouched) and virtual content is magnified by the same factor. Preview: narrower lens.
    func setScope(_ on: Bool, zoom: Double) {
        if !isAR { setZoom(on ? zoom : 1); return }
        if on {
            if lens == nil { lens = ScopeLens() ; if let l = lens { camRig.addChild(l.entity) } }
            lens?.zoom = Float(max(1, zoom))
            lens?.active = true
            zoomTarget = virtualZoomEnabled ? Float(max(1, zoom)) : 1
        } else {
            lens?.active = false
            zoomTarget = 1
        }
    }

    /// Where a content point shows on screen (accounts for the scope magnification).
    func project(_ p: SIMD3<Float>) -> CGPoint? {
        view.project(root.convert(position: p, to: nil))
    }

    private func updateScope(_ dt: Float) {
        if abs(virtualZoom - zoomTarget) > 0.001 {
            virtualZoom += (zoomTarget - virtualZoom) * min(1, dt * 14)
            if abs(virtualZoom - zoomTarget) < 0.01 { virtualZoom = zoomTarget }
        }
        if virtualZoom > 1.001 {
            // squash along the view axis around the camera: x/z grows by the zoom factor, the view ray stays the same
            let c = view.cameraTransform.matrix
            var a = Transform(matrix: c)
            a.scale = SIMD3<Float>(1, 1, 1 / virtualZoom)
            zoomA.transform = a
            zoomB.transform = Transform(matrix: c.inverse)
        } else if zoomA.transform.scale.z != 1 || zoomA.transform.translation != .zero {
            zoomA.transform = .identity
            zoomB.transform = .identity
        }
        if let l = lens, l.active, isAR, let frame = view.session.currentFrame {
            l.update(frame: frame, view: view)
        }
    }

    /// Drag-to-look for preview mode.
    func look(dx: Float, dy: Float) {
        guard !isAR else { return }
        // build 23: Settings › Controls look / ADS sensitivity and invert now apply (preview stage drag)
        let st = GameConfig.settings
        let sens: Float = Float(st.lookSensitivity) * (aimingDownSights ? Float(st.adsSensitivity) : 1)
        let inv: Float = st.invertLook ? -1 : 1
        yaw -= dx * 0.005 * sens
        pitch = max(-1.1, min(1.1, pitch - dy * 0.005 * sens * inv))
        camEntity?.orientation = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3<Float>(1, 0, 0))
    }

    /// Build 22: Try-it auto-aim turns the preview camera smoothly toward a point (the locked drone).
    func aim(at p: SIMD3<Float>, dt: Float, rate: Float = 2.6) {
        guard !isAR, let cam = camEntity else { return }
        let from = cam.position(relativeTo: nil)
        let t = AimMath.yawPitch(from: from, to: p)
        yaw = AimMath.approach(yaw, t.yaw, rate: rate, dt: dt)
        pitch = max(-1.1, min(1.1, AimMath.approach(pitch, t.pitch, rate: rate, dt: dt)))
        cam.orientation = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3<Float>(1, 0, 0))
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

    /// The pose shots use: with Steady aim on, the aim direction follows the phone through a short low-pass filter
    /// (hand shake is smoothed out; the sensitivity sliders set how fast it follows).
    func aimPose() -> Pose {
        var p = pose()
        if let f = steadyFwd, AimRay25.useSteady(settingOn: GameConfig.settings.steadyAim, aiming: aimingDownSights) {
            p.fwd = f
        }
        return p
    }

    private func updateSteady(_ dt: Float) {
        guard GameConfig.settings.steadyAim else { steadyFwd = nil; return }
        let f = pose().fwd
        guard let s = steadyFwd else { steadyFwd = f; return }
        // build 9: one honest "smoothing" slider (strong = slower follow = steadier)
        let k = min(1, dt * (6 + 40 * Float(1 - GameConfig.settings.steadyStrength)))
        steadyFwd = simd_normalize(s + (f - s) * k)
    }

    /// Where tracers leave from: the held weapon's muzzle (falls back to a point below the lens).
    func muzzle(_ p: Pose) -> SIMD3<Float> {
        if let w = weapon.muzzleWorld() { return w }
        return p.pos + p.fwd * 0.3 - p.up * 0.07 + p.right * 0.08
    }

    // MARK: - Loop

    private func tick(_ dt: Float) {
        perf.tick(Double(dt))
        if liveWait != nil { checkLive() }
        if warmRack != nil { stepWarm() }
        if cameraInfoPending { measureCamera() }
        let d = min(dt, 1.0 / 20)
        let sd = d * max(0.05, timeScale)
        time += Double(sd)
        weapon.update(dt: d, core: self)
        updateScope(d)
        updateFX(sd)
        updateFloorMarker(d)
        updateBlobs()
        updateSteady(d)
        if roomReady { room.update(dt: sd); portal.update(dt: d, arena: self) }
        post.hurt = max(0, post.hurt - d * 1.8)
        onFrame?(sd)
    }

    // MARK: - Portal

    /// Build 10: the gate opens ONLY on a real wall at least 2 m away (found by the room probes; LiDAR mesh or an
    /// estimated vertical plane). No wall = no gate (enemies materialise in open space instead). Never on a near
    /// surface such as a windscreen. Returns its centre (content root), or nil.
    @discardableResult
    func openPortal(_ p: Pose, arena: RoomArena?) -> SIMD3<Float>? {
        guard isAR, let a = arena else { return nil }
        let facing = atan2(p.fwd.z, p.fwd.x)
        guard let i = a.portalWall(facing: facing) else { return nil }
        let ang = a.probes[i].angle
        let dir = SIMD3<Float>(cos(ang), 0, sin(ang))
        guard let hit = room.raycast(origin: p.pos, dir: dir, maxDist: RoomArena.range),
              PortalRules.allowed(distance: hit.distance, kindIsWall: hit.kind == .wall, normalY: hit.normal.y) else { return nil }
        var center = hit.position + hit.normal * 0.03
        let r: Float = hit.distance > 3 ? 0.72 : 0.6
        // build 16: the Ishtar gate stands on the real floor (its centre is half its height up)
        let half = PortalFX.gateSize.y / 2 * r / 0.62
        if let fy = floorY { center.y = fy + half + 0.01 } else { center.y = max(p.pos.y - 1.35 + half, min(center.y, p.pos.y)) }
        let c = root.convert(position: center, from: nil)
        let n = simd_normalize(root.convert(direction: hit.normal, from: nil))
        portal.open(at: c, normal: n, radius: r)
        lightFlash(at: c + n * 0.3, color: UIColor(hex: 0xE2B04A), intensity: 60000, radius: 3, life: 0.6)
        sprite("fx_glow", at: portal.center + n * 0.05, size: 0.7, color: UIColor(hex: 0xE2B04A), alpha: 1, life: 0.5, grow: 2)
        return c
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

    /// Real floor found. (Builds 3-4 added a 14 m shadow-catcher plane plus a shadow-casting light here; shadow
    /// maps every frame were expensive, so drones now get cheap blob shadows instead.)
    private func setFloor(_ y: Float) {
        floorY = y
        // solo only needs the floor once: stop continuous plane detection (it costs CPU every camera frame)
        if isAR, running, Self.owner === self, let c = config, !c.isCollaborationEnabled, (c.detectionImages ?? []).isEmpty, !c.planeDetection.isEmpty {
            c.planeDetection = []
            view.session.run(c)
        }
    }

    /// A soft dark disc that follows `target` on the floor (fades out when it flies high).
    func addBlobShadow(under target: Entity, size: Float) {
        guard !PowerSaver25.now, let t = ModelLibrary.texture("fx_glow") else { return }
        let b = ModelEntity(mesh: FX.planeXZ(), materials: [FX.sprite(t, color: .black, alpha: 0.5)])
        b.scale = SIMD3<Float>(size, 1, size)
        b.isEnabled = false
        root.addChild(b)
        blobs.append((target, b, size))
    }

    private func updateBlobs() {
        guard !blobs.isEmpty else { return }
        guard let fy = floorY else { return }
        blobs.removeAll { item in
            if item.target.parent == nil { item.blob.removeFromParent(); return true }
            return false
        }
        for item in blobs {
            let p = item.target.position(relativeTo: root)
            let h = p.y - fy
            guard h > 0.05, h < 3 else { item.blob.isEnabled = false; continue }
            item.blob.isEnabled = true
            let k = item.size * (1 + h * 0.25)
            item.blob.position = SIMD3<Float>(p.x, fy + 0.004, p.z)
            item.blob.scale = SIMD3<Float>(k, 1, k)
        }
    }

    // MARK: - Effects
    // Build 7: every effect entity comes from a fixed pool that is created on the loading screen and lives (disabled)
    // under `root` for the whole match. A shot only re-enables pooled entities and swaps in cached materials: no
    // entity, mesh, material or light is created during play, and nothing is added to / removed from the scene graph.

    private var fxRoom: Int { perf.maxFX - fx.count }
    private func scaled(_ n: Int) -> Int { max(1, Int((Float(n) * perf.particleScale * GameConfig.caps.effects).rounded())) }

    private static func pooled(_ mesh: MeshResource) -> ModelEntity {
        let m = ModelEntity(mesh: mesh, materials: [])
        m.isEnabled = false
        return m
    }
    private lazy var spritePool = Pool<ModelEntity>(capacity: 140) { [unowned self] in self.parked(Self.pooled(FX.unitPlane)) }
    private lazy var sparkPool = Pool<ModelEntity>(capacity: 110) { [unowned self] in self.parked(Self.pooled(FX.unitSphere)) }
    private lazy var boxPool = Pool<ModelEntity>(capacity: 50) { [unowned self] in self.parked(Self.pooled(FX.unitBox)) }
    private lazy var beamPool = Pool<Entity>(capacity: 24) { [unowned self] in
        let e = Entity()
        e.addChild(Self.pooled(FX.unitBox))   // glow
        e.addChild(Self.pooled(FX.unitBox))   // core
        e.children.forEach { $0.isEnabled = true }
        e.isEnabled = false
        return self.parked(e)
    }
    /// Explosion / pickup light flashes: at most 2 real lights ever exist (muzzle flash has its own single light).
    private lazy var lightPool = Pool<PointLight>(capacity: 2) { [unowned self] in
        let l = PointLight()
        l.light.intensity = 0
        l.isEnabled = false
        return self.parked(l)
    }

    private func parked<E: Entity>(_ e: E) -> E { root.addChild(e); return e }

    /// Creates every pooled effect entity ahead of play (loading screen / match start).
    func prewarmFX(colors: [UIColor] = []) { for step in prewarmSteps(colors: colors) { step() } }

    /// Build 16: the same warm-up as small steps, so the loading screen can run one per frame (no long stall).
    func prewarmSteps(colors: [UIColor] = []) -> [() -> Void] {
        [
            { [weak self] in self?.prewarmMaterials(colors) },
            { [weak self] in guard let self, !self.roomReady else { return }; self.room.prewarm(); self.root.addChild(self.portal.root); self.roomReady = true },
            { [weak self] in self?.spritePool.prewarm(45) },
            { [weak self] in self?.spritePool.prewarm(90) },
            { [weak self] in self?.sparkPool.prewarm(70) },
            { [weak self] in self?.boxPool.prewarm(30); self?.beamPool.prewarm(12); self?.lightPool.prewarm(2) },
        ]
    }

    private func prewarmMaterials(_ colors: [UIColor]) {
        FX.warm()
        // fade materials for the effects every shot uses (impact flash/glow, muzzle smoke, tracer glow)
        let tint = colors + [.white, UIColor(white: 0.85, alpha: 1), UIColor(hex: 0xFFB547)]
        for c in tint {
            _ = FX.glow(c, alpha: 0.45); _ = FX.glow(c, alpha: 0.95)
            for name in ["fx_flash", "fx_glow", "fx_smoke"] {
                guard let t = ModelLibrary.texture(name) else { continue }
                for i in 0...12 { _ = FX.sprite(t, color: c, alpha: Float(i) / 12) }
            }
        }
    }

    // MARK: - Build 16 start-up: wait for the camera, then draw every effect material once behind the curtain

    private var liveFrames = 0
    private var liveWait: (need: Int, done: () -> Void)?
    private var warmRack: Entity?
    private var warmFramesLeft = 0
    private var warmDone: (() -> Void)?

    /// Calls `done` once the camera has delivered `frames` frames (or after `timeout` seconds, whatever comes first).
    func whenCameraLive(frames: Int = 8, timeout: Double = 3, _ done: @escaping () -> Void) {
        liveFrames = 0
        var fired = false
        let once: () -> Void = { if !fired { fired = true; done() } }
        liveWait = (frames, once)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
            guard let self, self.liveWait != nil else { return }
            self.liveWait = nil
            StartupLog.mark("camera wait timed out")
            once()
        }
    }

    private func checkLive() {
        guard let w = liveWait else { return }
        if !isAR || view.session.currentFrame != nil { liveFrames += 1 }
        if liveFrames >= w.need { liveWait = nil; StartupLog.mark("camera live"); w.done() }
    }

    /// RealityKit builds a material's GPU pipeline the first time it draws it. Pooled effects are disabled until the
    /// first shot / explosion / spawn, so that build used to land mid-match (a hitch). This draws one small copy of
    /// every effect material, the portal, the given models (drones, orbs) and a point light for a few frames, 1.4 m in
    /// front of the camera while the loading curtain still covers the screen, then removes them.
    func warmRender(models: [Entity], _ done: @escaping () -> Void) {
        let rack = Entity()
        rack.position = [0, 0, -1.4]
        var items: [Entity] = []
        let unit = FX.unitPlane
        for name in ModelLibrary.fxTextures {
            guard let t = ModelLibrary.texture(name) else { continue }
            items.append(ModelEntity(mesh: unit, materials: [FX.sprite(t, color: .white, alpha: 0.5)]))
            items.append(ModelEntity(mesh: unit, materials: [FX.sprite(t, color: .white, alpha: 1)]))
        }
        items.append(ModelEntity(mesh: FX.unitSphere, materials: [FX.glow(.white, alpha: 0.95)]))
        items.append(ModelEntity(mesh: FX.unitSphere, materials: [FX.glow(.white, alpha: 1)]))
        items.append(ModelEntity(mesh: FX.unitBox, materials: [Self.hullMat]))
        items.append(ModelEntity(mesh: FX.unitBox, materials: [hotMat(UIColor(hex: 0xFFB547))]))
        let gate = portal.root.clone(recursive: true)
        gate.isEnabled = true
        gate.transform = .identity
        items.append(gate)
        for m in models { items.append(m) }
        let cols = 8
        for (i, e) in items.enumerated() {
            let holder = Entity()
            holder.position = [Float(i % cols) * 0.05 - 0.175, Float(i / cols) * 0.05 - 0.1, 0]
            let b = e.visualBounds(relativeTo: nil)
            let ext = max(0.001, max(b.extents.x, max(b.extents.y, b.extents.z)))
            e.scale = e.scale * (0.04 / ext)
            holder.addChild(e)
            rack.addChild(holder)
        }
        let l = PointLight()
        l.light.intensity = 200
        l.light.attenuationRadius = 0.5
        l.position = [0, 0, 0.2]
        rack.addChild(l)
        camRig.addChild(rack)
        warmRack = rack
        warmFramesLeft = 4
        warmDone = done
        StartupLog.mark("warm render \(items.count) items")
        // never keep the curtain up if frames stop (e.g. the view left the screen)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.warmRack === rack else { return }
            self.warmFramesLeft = 0
            self.stepWarm()
        }
    }

    private func stepWarm() {
        guard let rack = warmRack else { return }
        warmFramesLeft -= 1
        guard warmFramesLeft <= 0 else { return }
        rack.removeFromParent()
        warmRack = nil
        let d = warmDone
        warmDone = nil
        StartupLog.mark("warm render done")
        d?()
    }

    /// Test / diagnostics: how many effect objects were ever created (must stay flat during sustained fire).
    var fxCreated: Int { spritePool.created + sparkPool.created + boxPool.created + beamPool.created + lightPool.created }

    private func recycle(_ f: FXItem) {
        guard let kind = f.pool else { f.entity.removeFromParent(); return }
        f.entity.isEnabled = false
        switch kind {
        case .sprite: if let m = f.entity as? ModelEntity { spritePool.release(m) }
        case .spark: if let m = f.entity as? ModelEntity { sparkPool.release(m) }
        case .box: if let m = f.entity as? ModelEntity { boxPool.release(m) }
        case .beam: beamPool.release(f.entity)
        case .light:
            if let l = f.entity as? PointLight { l.light.intensity = 0; lightPool.release(l) }
            lightsLive = max(0, lightsLive - 1)
        }
    }

    /// A short burst of real light (explosions, pickups) that also lights nearby drones. Pooled; skipped when hot.
    func lightFlash(at p: SIMD3<Float>, color: UIColor, intensity: Float = 60000, radius: Float = 3, life: Float = 0.25) {
        guard lightsLive < perf.maxLights, let l = lightPool.acquire() else { return }
        l.light.color = color
        l.light.intensity = intensity
        l.light.attenuationRadius = radius
        l.position = p
        l.isEnabled = true
        lightsLive += 1
        var item = FXItem(entity: l, velocity: .zero, life: life, maxLife: life, kind: .light)
        item.alpha = intensity
        item.pool = .light
        fx.append(item)
    }

    private static let hullMat: PhysicallyBasedMaterial = {
        var hull = PhysicallyBasedMaterial()
        hull.baseColor = .init(tint: UIColor(white: 0.16, alpha: 1))
        hull.metallic = .init(floatLiteral: 0.85)
        hull.roughness = .init(floatLiteral: 0.38)
        return hull
    }()
    private var hotMats: [UInt32: PhysicallyBasedMaterial] = [:]
    private func hotMat(_ color: UIColor) -> PhysicallyBasedMaterial {
        let key = color.rgbKey
        if let m = hotMats[key] { return m }
        var hot = PhysicallyBasedMaterial()
        hot.baseColor = .init(tint: UIColor(white: 0.1, alpha: 1))
        hot.emissiveColor = .init(color: color)
        hot.emissiveIntensity = 2.2
        hotMats[key] = hot
        return hot
    }

    /// Wreckage: dark metal chunks with hot glowing edges that tumble, fall, bounce on the floor and cool down.
    /// Simple kinematic motion (no physics bodies).
    func debris(at p: SIMD3<Float>, color: UIColor, count: Int = 10, size: Float = 0.05, speed: Float = 1.6) {
        let n = min(scaled(count), max(0, fxRoom))
        guard n > 0 else { return }
        let hot = hotMat(color)
        for i in 0..<n {
            guard let e = boxPool.acquire() else { break }
            let s = size * Float.random(in: 0.45...1.2)
            e.model?.materials = [i % 3 == 0 ? hot : Self.hullMat]
            let base = SIMD3<Float>(s, s * Float.random(in: 0.2...0.6), s * Float.random(in: 0.5...1.1))
            e.scale = base
            e.position = p + SIMD3<Float>(Float.random(in: -0.04...0.04), Float.random(in: -0.04...0.04), Float.random(in: -0.04...0.04))
            e.orientation = simd_quatf(angle: Float.random(in: 0...6.28), axis: simd_normalize(SIMD3<Float>(Float.random(in: -1...1), 1, Float.random(in: -1...1))))
            e.isEnabled = true
            let dir = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.2...1.2), Float.random(in: -1...1)) + 0.0001)
            let l = Float.random(in: 1.6...2.6)
            var item = FXItem(entity: e, velocity: dir * speed * Float.random(in: 0.5...1.1), life: l, maxLife: l, kind: .debris)
            item.base = base
            item.spinAxis = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -1...1), Float.random(in: -1...1)) + 0.0001)
            item.spin = Float.random(in: 4...14)
            item.pool = .box
            fx.append(item)
            if i % 4 == 0 && perf.level >= 1 {
                sprite("fx_fire", at: e.position, size: s * 3, color: UIColor(hex: 0xFFB547), alpha: 0.8, life: 0.5, grow: 1.8, velocity: item.velocity * 0.4)
            }
        }
    }

    // build 11: room debris (plaster chunks, glass shards) removed: shots only leave a small scorch mark.

    /// Build 20: a realistic energy shot instead of a flat cartoon line: a thin white-hot core with a faint,
    /// desaturated halo, a very short life (~60 ms) and a dim afterimage that fades over ~0.2 s.
    func beam(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor, width: Float = 0.012, life: Float = 0.06) {
        if ballistic { tracerRound(from: a, to: b, color: color); return }
        let len = simd_length(b - a)
        guard len > 0.01, fxRoom > 0, let e = beamPool.acquire() else { return }
        let hot = ShotLook.halo(color)
        let kids = e.children
        if kids.count >= 2, let glow = kids[0] as? ModelEntity, let core = kids[1] as? ModelEntity {
            glow.model?.materials = [FX.glow(hot, alpha: ShotLook.haloAlpha)]
            glow.scale = SIMD3<Float>(width * ShotLook.haloWidth, width * ShotLook.haloWidth, len)
            core.model?.materials = [FX.glow(.white, alpha: 1)]
            core.scale = SIMD3<Float>(width * ShotLook.coreWidth, width * ShotLook.coreWidth, len)
        }
        e.scale = .one
        e.look(at: b, from: (a + b) / 2, relativeTo: root)
        e.isEnabled = true
        var item = FXItem(entity: e, velocity: .zero, life: life, maxLife: life, kind: .beam)
        item.pool = .beam
        fx.append(item)
        // afterimage: the ionised trail the eye keeps for a moment (skipped when the phone is busy or warm)
        if perf.level >= 1, fxRoom > 2, let g = beamPool.acquire() {
            let gk = g.children
            if gk.count >= 2, let glow = gk[0] as? ModelEntity, let core = gk[1] as? ModelEntity {
                glow.model?.materials = [FX.glow(hot, alpha: 0.1)]
                glow.scale = SIMD3<Float>(width * 0.9, width * 0.9, len)
                core.model?.materials = [FX.glow(hot, alpha: 0.18)]
                core.scale = SIMD3<Float>(width * 0.25, width * 0.25, len)
            }
            g.scale = .one
            g.look(at: b, from: (a + b) / 2, relativeTo: root)
            g.isEnabled = true
            var it = FXItem(entity: g, velocity: .zero, life: ShotLook.afterimage, maxLife: ShotLook.afterimage, kind: .beam)
            it.pool = .beam
            fx.append(it)
        }
    }

    /// Build 20: solo modes vs virtual drones use a ballistic look (agreed with the owner): a short bright tracer
    /// streak that flies fast from the muzzle to the hit point. Party / online (real people) never sets this.
    var ballistic = false

    /// Build 21: Try it slows the round down so you can watch it travel (1 = real speed).
    var tracerSpeedScale: Float = 1
    /// Build 21: Try it shows hit effects bigger (the drones are a few metres away).
    var impactScale: Float = 1

    /// Build 21: the round carries the equipped tracer colour (build 20 drew every round orange, so tracers did
    /// not show in solo). A thin hot core tinted by the colour plus a coloured glow.
    func tracerRound(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor = UIColor(hex: 0xFFB45A)) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.05, fxRoom > 0, let e = beamPool.acquire() else { return }
        let dir = d / len
        let streak = min(ShotLook.tracerLength * (tracerSpeedScale < 1 ? 1.4 : 1), len)
        let kids = e.children
        if kids.count >= 2, let glow = kids[0] as? ModelEntity, let core = kids[1] as? ModelEntity {
            glow.model?.materials = [FX.glow(color, alpha: 0.55)]
            glow.scale = SIMD3<Float>(0.009, 0.009, streak)
            core.model?.materials = [FX.glow(ShotLook.hotCore(color), alpha: 1)]
            core.scale = SIMD3<Float>(0.0028, 0.0028, streak)
        }
        e.scale = .one
        let start = a + dir * (streak / 2)
        e.look(at: start + dir, from: start, relativeTo: root)
        e.isEnabled = true
        let speed = ShotLook.tracerSpeed * max(0.05, tracerSpeedScale)
        let t = max(0.016, (len - streak) / speed)
        var item = FXItem(entity: e, velocity: dir * speed, life: t, maxLife: t, kind: .tracer)
        item.pool = .beam
        fx.append(item)
    }

    /// Seconds a round takes to reach a point `len` metres away (Try it waits for it before the hit).
    func roundTime(_ len: Float) -> Double {
        Double(max(0.016, (len - ShotLook.tracerLength) / (ShotLook.tracerSpeed * max(0.05, tracerSpeedScale))))
    }

    /// Build 20: hot metal sparks that fall and bounce off the floor (white-hot to orange, never flat saturated).
    func hotSparks(at p: SIMD3<Float>, normal n: SIMD3<Float>? = nil, count: Int = 8, speed: Float = 1.6) {
        let k = min(scaled(count), max(0, fxRoom))
        guard k > 0 else { return }
        let mats = [FX.glow(.white, alpha: 1), FX.glow(UIColor(hex: 0xFFD9A0), alpha: 1), FX.glow(UIColor(hex: 0xFF9A3C), alpha: 0.95)]
        for i in 0..<k {
            guard let s = sparkPool.acquire() else { break }
            s.model?.materials = [mats[i % mats.count]]
            let r = Float.random(in: 0.0025...0.005)
            s.scale = SIMD3<Float>(r, r, r)
            s.position = p
            s.isEnabled = true
            var dir = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.2...1), Float.random(in: -1...1)) + 0.0001)
            if let n { dir = simd_normalize(dir + n * 1.2) }
            let l = Float.random(in: 0.45...0.9)
            var item = FXItem(entity: s, velocity: dir * speed * Float.random(in: 0.5...1.2), life: l, maxLife: l, kind: .spark)
            item.base = SIMD3<Float>(repeating: r)
            item.pool = .spark
            item.spin = 1   // marker: falls with real gravity and bounces (build 20)
            fx.append(item)
        }
    }

    /// Build 20 (solo ballistic): plaster dust puff + a few sparks + a brief flicker where a round hits the room.
    func dustPuff(at p: SIMD3<Float>, normal n: SIMD3<Float>) {
        sprite("fx_flash", at: p + n * 0.01, size: 0.05, color: UIColor(hex: 0xFFE6C0), alpha: 0.9, life: 0.04, grow: 1.1)
        for k in 0..<(perf.level >= 2 ? 3 : 1) {
            sprite("fx_smoke", at: p + n * (0.02 + 0.015 * Float(k)), size: 0.06, color: UIColor(white: 0.78, alpha: 1), alpha: 0.4, life: 0.8 + 0.2 * Float(k),
                   grow: 2.8, velocity: n * 0.25 + SIMD3<Float>(0, 0.05, 0), spin: Float.random(in: -1...1))
        }
        hotSparks(at: p + n * 0.01, normal: n, count: perf.level >= 2 ? 5 : 2, speed: 1.2)
        lightFlash(at: p + n * 0.12, color: UIColor(hex: 0xFFC890), intensity: 5000, radius: 1, life: 0.08)
    }

    /// Build 20: what a shot does where it lands on a real surface: sparks that bounce, a glowing scorch that
    /// cools over ~2 s, a small smoke wisp and a brief light flicker on the wall.
    func surfaceHit(at p: SIMD3<Float>, normal n: SIMD3<Float>, color: UIColor) {
        hotSparks(at: p + n * 0.01, normal: n, count: perf.level >= 2 ? 9 : 4, speed: 1.4)
        sprite("fx_glow", at: p + n * 0.006, size: 0.05, color: UIColor(hex: 0xFF7A2A), alpha: 0.85, life: ShotLook.scorchCool, grow: 0.7)
        sprite("fx_flash", at: p + n * 0.01, size: 0.07, color: .white, alpha: 0.9, life: 0.05, grow: 1.2)
        if perf.level >= 1 {
            sprite("fx_smoke", at: p + n * 0.03, size: 0.05, color: UIColor(white: 0.7, alpha: 1), alpha: 0.22, life: 0.9, grow: 2.6,
                   velocity: n * 0.08 + SIMD3<Float>(0, 0.1, 0), spin: Float.random(in: -1...1))
        }
        lightFlash(at: p + n * 0.15, color: UIColor(hex: 0xFFC08A).blended(with: color, 0.25), intensity: 7000, radius: 1.2, life: 0.12)
    }

    /// A glowing billboard sprite (faces the camera every frame and fades out). Pooled.
    @discardableResult
    func sprite(_ tex: String, at p: SIMD3<Float>, size: Float, color: UIColor, alpha: Float = 1, life: Float, grow: Float = 1,
                velocity: SIMD3<Float> = .zero, spin: Float = 0) -> Entity? {
        guard fxRoom > 0, let t = ModelLibrary.texture(tex), let m = spritePool.acquire() else { return nil }
        let a0 = FX.alphaStep(alpha)
        m.model?.materials = [FX.sprite(t, color: color, alpha: a0)]
        m.position = p
        m.scale = SIMD3<Float>(repeating: size)
        m.isEnabled = true
        var item = FXItem(entity: m, velocity: velocity, life: life, maxLife: life, kind: .sprite)
        item.grow = grow
        item.alpha = alpha
        item.texture = t
        item.color = color
        item.spin = spin
        item.angle = Float.random(in: 0...(2 * .pi))
        item.base = SIMD3<Float>(repeating: size)
        item.shownAlpha = a0
        item.pool = .sprite
        fx.append(item)
        return m
    }

    func burst(at p: SIMD3<Float>, color: UIColor, count: Int = 14, speed: Float = 1.4, size: Float = 0.018) {
        let n = min(scaled(count), max(0, fxRoom))
        let mat = FX.glow(color, alpha: 0.95)
        let white = FX.glow(.white, alpha: 0.95)
        for i in 0..<n {
            guard let s = sparkPool.acquire() else { break }
            s.model?.materials = [i % 3 == 0 ? white : mat]
            let r = size * Float.random(in: 0.6...1.3)
            s.scale = SIMD3<Float>(repeating: r)
            s.position = p
            s.isEnabled = true
            let dir = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -1...1), Float.random(in: -1...1)) + 0.0001)
            let l = Float.random(in: 0.35...0.7)
            var item = FXItem(entity: s, velocity: dir * speed * Float.random(in: 0.5...1.2), life: l, maxLife: l, kind: .spark)
            item.base = SIMD3<Float>(repeating: r)
            item.pool = .spark
            fx.append(item)
        }
        sprite("fx_glow", at: p, size: size * 9, color: color, alpha: 0.8, life: 0.25, grow: 1.8)
    }

    /// Small hit flash where a tracer lands.
    var tagEffect: TagEffect = .spark
    /// Build 19: a Pro hit effect (paid look only) replaces the free style when set.
    var proEffect: ProPack?

    /// Build 25: hit on a real person in play-with-friends: a soft light flash and ring in the team colour on the
    /// vest area. No sparks, no particles thrown, nothing that reads as a wound.
    func vestFlash(at p: SIMD3<Float>, color: UIColor) {
        sprite("fx_glow", at: p, size: 0.32, color: color, alpha: 0.85, life: 0.22, grow: 1.4)
        sprite("fx_flash", at: p, size: 0.16, color: .white, alpha: 0.7, life: 0.06, grow: 1.2)
        sprite("fx_ring", at: p, size: 0.2, color: color, alpha: 0.7, life: 0.3, grow: 2.2)
    }

    func impact(at p: SIMD3<Float>, color: UIColor) {
        sprite("fx_flash", at: p, size: 0.1 * impactScale, color: .white, alpha: 1, life: 0.05, grow: 1.15)
        sprite("fx_glow", at: p, size: 0.14 * impactScale, color: ShotLook.halo(color), alpha: 0.6, life: 0.14, grow: 1.3)
        // build 20: hit on a drone = hot metal sparks that bounce + a quick shield ripple
        hotSparks(at: p, count: perf.level >= 2 ? 7 : 3, speed: 1.8 * impactScale)
        sprite("fx_ring", at: p, size: 0.12 * impactScale, color: ShotLook.halo(color), alpha: 0.5, life: 0.22, grow: 2.4)
        if let pe = proEffect {
            let b = UIColor(hex: pe.b), c = UIColor(hex: pe.c)
            sprite("fx_ring", at: p, size: 0.16 * impactScale, color: b, alpha: 1, life: 0.34, grow: 3.8)
            sprite("fx_flash", at: p, size: 0.3 * impactScale, color: c, alpha: 0.9, life: 0.2, grow: 2.0, spin: 4)
            burst(at: p, color: b, count: 6, speed: 1.1 * impactScale, size: 0.009 * impactScale)
            burst(at: p, color: c, count: 4, speed: 0.7 * impactScale, size: 0.007 * impactScale)
            return
        }
        switch tagEffect {
        case .spark:
            burst(at: p, color: color, count: 6, speed: 0.9 * impactScale, size: 0.008 * impactScale)
        case .prism:
            for c in Self.prismColors { burst(at: p, color: c, count: 3, speed: 1.1 * impactScale, size: 0.008 * impactScale) }
        case .nova:
            sprite("fx_ring", at: p, size: 0.18 * impactScale, color: color, alpha: 1, life: 0.3, grow: 3.5)
            burst(at: p, color: color, count: 4, speed: 0.8 * impactScale, size: 0.008 * impactScale)
        case .star:
            sprite("fx_flash", at: p, size: 0.34 * impactScale, color: color, alpha: 1, life: 0.16, grow: 1.8, spin: 3)
            burst(at: p, color: .white, count: 5, speed: 1.2 * impactScale, size: 0.007 * impactScale)
        }
    }
    private static let prismColors: [UIColor] = ([0xFF4FD8, 0x3DF5FF, 0xB6FF3B, 0xFFB547] as [UInt32]).map { UIColor(hex: $0) }

    /// Destruction: the drone's own parts (rotors, gimbal, arms, then the hull) break off and tumble to the floor
    /// as debris, cooling down. Pieces are re-parented to the content root keeping where they were.
    func wreck(_ pieces: [Entity], at p: SIMD3<Float>, power: Float = 1) {
        for (i, piece) in pieces.enumerated() {
            guard fxRoom > 0 else { piece.removeFromParent(); continue }
            let m = piece.transformMatrix(relativeTo: root)
            piece.removeFromParent()
            root.addChild(piece)
            piece.setTransformMatrix(m, relativeTo: root)
            let out = piece.position - p
            let dir = simd_normalize(SIMD3<Float>(out.x, 0, out.z) + SIMD3<Float>(Float.random(in: -0.4...0.4), 0, Float.random(in: -0.4...0.4)) + 0.0001)
            let hull = i == pieces.count - 1
            let v = dir * Float.random(in: 0.5...1.4) * power * (hull ? 0.35 : 1) + SIMD3<Float>(0, Float.random(in: 0.6...1.6) * power * (hull ? 0.5 : 1), 0)
            var item = FXItem(entity: piece, velocity: v, life: hull ? 2.2 : 1.7, maxLife: hull ? 2.2 : 1.7, kind: .debris)
            item.base = piece.scale
            item.spin = Float.random(in: 4...12) * (hull ? 0.35 : 1)
            item.spinAxis = simd_normalize(SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -1...1), Float.random(in: -1...1)) + 0.0001)
            fx.append(item)
            if hull && perf.level >= 1 {
                // a smoke trail from the falling hull
                for k in 0..<(perf.level >= 2 ? 3 : 1) {
                    sprite("fx_smoke", at: piece.position + SIMD3<Float>(0, 0.05 * Float(k), 0), size: 0.18, color: UIColor(white: 0.25, alpha: 1), alpha: 0.5,
                           life: 1.2 + Float(k) * 0.3, grow: 2.4, velocity: v * 0.3 + SIMD3<Float>(0, 0.25, 0), spin: Float.random(in: -1...1))
                }
            }
        }
    }

    /// Light explosion: fireball, smoke, shock ring, sparks.
    func explosion(at p: SIMD3<Float>, color: UIColor, big: Bool = false, wreck: Bool = true) {
        let s: Float = big ? 2.2 : 1
        sprite("fx_flash", at: p, size: 0.5 * s, color: .white, alpha: 1, life: 0.12, grow: 1.6)
        for _ in 0..<scaled(big ? 7 : 4) {
            let off = SIMD3<Float>(Float.random(in: -0.08...0.08), Float.random(in: -0.08...0.08), Float.random(in: -0.08...0.08)) * s
            sprite("fx_fire", at: p + off, size: Float.random(in: 0.25...0.4) * s, color: UIColor(hex: 0xFFB547), alpha: 0.95,
                   life: Float.random(in: 0.35...0.55), grow: 2.2, velocity: off * 2, spin: Float.random(in: -2...2))
        }
        for _ in 0..<scaled(big ? 6 : 3) {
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
        guard !fx.isEmpty else { return }
        let cam = pose().pos
        var w = 0
        for i in fx.indices {
            var f = fx[i]
            f.life -= dt
            if f.life <= 0 {
                recycle(f)
                continue
            }
            let k = max(0.01, f.life / f.maxLife)
            switch f.kind {
            case .beam:
                f.entity.scale = SIMD3<Float>(k, k, 1)
            case .tracer:
                f.entity.position += f.velocity * dt
            case .spark:
                if f.spin >= 1 {
                    // build 20: hot sparks: real gravity, air drag and a bounce on the floor
                    f.velocity.y -= 4.2 * dt
                    f.velocity *= (1 - 0.9 * dt)
                    var np = f.entity.position + f.velocity * dt
                    if let fy = floorY, np.y < fy + 0.004 {
                        np.y = fy + 0.004
                        f.velocity.y = abs(f.velocity.y) * 0.38
                        f.velocity.x *= 0.7; f.velocity.z *= 0.7
                    }
                    f.entity.position = np
                    f.entity.scale = f.base * max(0.15, k)
                } else {
                    f.entity.position += f.velocity * dt
                    f.velocity *= (1 - 2.2 * dt)
                    f.velocity.y -= 0.6 * dt
                    f.entity.scale = f.base * k
                }
            case .shrink:
                f.entity.scale = f.base * k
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
                if k < 0.25 { f.entity.scale = f.base * max(0.01, k * 4) }
            case .grow:
                f.entity.scale = f.base * (1 + (1 - k) * 3)
            case .sprite:
                f.entity.position += f.velocity * dt
                f.velocity *= (1 - 1.5 * dt)
                let p = f.entity.position
                f.angle += f.spin * dt
                // billboard: face the camera (one look-at, then the sprite's own spin)
                f.entity.look(at: p + (p - cam), from: p, relativeTo: f.entity.parent)
                f.entity.orientation = f.entity.orientation * simd_quatf(angle: f.angle, axis: [0, 0, 1])
                f.entity.scale = f.base * (1 + (1 - k) * (f.grow - 1))
                // swap to the next cached fade material only when the fade moved a visible step
                let a = FX.alphaStep(f.alpha * k, steps: 12)
                if abs(a - f.shownAlpha) > 0.001, let t = f.texture, let m = f.entity as? ModelEntity {
                    f.shownAlpha = a
                    m.model?.materials = [FX.sprite(t, color: f.color, alpha: a)]
                }
            }
            fx[w] = f
            w += 1
        }
        if w < fx.count { fx.removeLast(fx.count - w) }
    }

    /// Ray vs sphere: distance along the ray, or nil.
    static func rayHit(origin o: SIMD3<Float>, dir d: SIMD3<Float>, center c: SIMD3<Float>, radius r: Float, maxDist: Float = Straight28.missLength) -> Float? {   // build 28: hitscan reaches 120 m (was 30)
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
    enum Kind { case beam, spark, shrink, grow, sprite, light, debris, tracer }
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
    /// Size the shared unit mesh is scaled to.
    var base = SIMD3<Float>(repeating: 1)
    var shownAlpha: Float = 1
    /// Which pool the entity goes back to when the effect ends (nil = a real scene entity, removed).
    var pool: FXPoolKind? = nil
}

enum FXPoolKind { case sprite, spark, box, beam, light }

enum FX {
    // Shared unit meshes: generated once, scaled per entity.
    static let unitSphere = MeshResource.generateSphere(radius: 1)
    static let unitBox = MeshResource.generateBox(size: 1)
    static let unitPlane = MeshResource.generatePlane(width: 1, height: 1)
    private static var cache: [String: MeshResource] = [:]

    static func planeXZ() -> MeshResource { cached("pxz") { .generatePlane(width: 1, depth: 1) } }
    /// Cached fixed-size meshes (drone parts, casings): built once per size, never during a hot loop again.
    static func sphere(_ r: Float) -> MeshResource {
        cached("s\((r * 2000).rounded())") { .generateSphere(radius: r) }
    }
    static func box(_ w: Float, _ h: Float, _ d: Float, corner: Float = 0) -> MeshResource {
        cached("b\((w * 2000).rounded())_\((h * 2000).rounded())_\((d * 2000).rounded())_\((corner * 2000).rounded())") {
            .generateBox(width: w, height: h, depth: d, cornerRadius: corner)
        }
    }
    private static func cached(_ k: String, _ make: () -> MeshResource) -> MeshResource {
        if let m = cache[k] { return m }
        let m = make()
        cache[k] = m
        return m
    }
    /// Builds the shared meshes ahead of play (loading screen).
    static func warm() { _ = unitSphere; _ = unitBox; _ = unitPlane; _ = planeXZ() }

    // Material caches: effect materials are built once per colour / alpha step and reused (no per-shot materials).
    private static var glowCache: [UInt64: UnlitMaterial] = [:]
    /// Build 16: a value key (was a String built on every fade step of every sprite: allocations per frame).
    private struct SpriteKey: Hashable { let tex: ObjectIdentifier; let rgb: UInt32; let step: Int }
    private static var spriteCache: [SpriteKey: UnlitMaterial] = [:]
    static var materialsBuilt: Int { glowCache.count + spriteCache.count }

    /// Rounds an alpha to a fixed step so fades reuse a small set of cached materials.
    static func alphaStep(_ a: Float, steps: Float = 24) -> Float { (max(0, min(1, a)) * steps).rounded() / steps }

    static func glow(_ c: UIColor, alpha: CGFloat = 1) -> UnlitMaterial {
        let a = alphaStep(Float(alpha))
        let key = (UInt64(c.rgbKey) << 8) | UInt64(a * 24)
        if let m = glowCache[key] { return m }
        var m = UnlitMaterial(color: c.withAlphaComponent(1))
        if a < 0.999 { m.blending = .transparent(opacity: .init(scale: a)) }
        glowCache[key] = m
        return m
    }

    /// Soft glowing sprite: white-on-transparent texture tinted with `color`.
    static func sprite(_ t: TextureResource, color: UIColor, alpha: Float) -> UnlitMaterial {
        let a = alphaStep(alpha)
        let key = SpriteKey(tex: ObjectIdentifier(t), rgb: color.rgbKey, step: Int(a * 24))
        if let m = spriteCache[key] { return m }
        var m = UnlitMaterial()
        m.color = PhysicallyBasedMaterial.BaseColor(tint: color.withAlphaComponent(1), texture: MaterialParameters.Texture(t))
        m.blending = .transparent(opacity: PhysicallyBasedMaterial.Opacity(scale: a, texture: MaterialParameters.Texture(t)))
        if spriteCache.count > 4000 { spriteCache.removeAll(keepingCapacity: true) }
        spriteCache[key] = m
        return m
    }

    static func metal(_ c: UIColor = UIColor(hex: 0x1B1E2E)) -> SimpleMaterial {
        SimpleMaterial(color: c, roughness: 0.25, isMetallic: true)
    }
}

extension UIColor {
    /// 0xRRGGBB key for material caches.
    var rgbKey: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt32(max(0, min(1, r)) * 255) << 16) | (UInt32(max(0, min(1, g)) * 255) << 8) | UInt32(max(0, min(1, b)) * 255)
    }
}
