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

/// Big rotating 3D weapon on a light pedestal (menus and armory).
struct WeaponShowcase: View {
    var blaster: Blaster
    var skin: WeaponSkin?
    var body: some View {
        ZStack {
            // pedestal glow
            Ellipse().fill(RadialGradient(colors: [Theme.cyan.opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 160))
                .frame(width: 320, height: 70)
                .offset(y: 70)
            if AppEnv.no3D {
                WeaponThumb(model: blaster.model, height: 120)
                    .colorMultiply(skin?.tint.map { Color(hex: $0) } ?? .white)
            } else {
                ShowcaseRepresentable(blaster: blaster, skin: skin)
            }
        }
        .accessibilityIdentifier("weaponShowcase")
    }
}

private struct ShowcaseRepresentable: UIViewRepresentable {
    var blaster: Blaster
    var skin: WeaponSkin?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ARView {
        let v = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        v.environment.background = .color(.clear)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.renderOptions.insert(.disableMotionBlur)
        v.renderOptions.insert(.disableDepthOfField)
        context.coordinator.setup(v)
        context.coordinator.show(blaster, skin: skin)
        return v
    }

    func updateUIView(_ v: ARView, context: Context) {
        context.coordinator.show(blaster, skin: skin)
    }

    static func dismantleUIView(_ v: ARView, coordinator: Coordinator) { coordinator.teardown() }

    final class Coordinator {
        private let anchor = AnchorEntity(world: .zero)
        private let turn = Entity()
        private var current: String = ""
        private var sub: Cancellable?
        private var angle: Float = -0.4

        func setup(_ v: ARView) {
            let cam = PerspectiveCamera()
            cam.camera.fieldOfViewInDegrees = 28
            cam.position = [0, 0.08, 1.25]
            cam.look(at: [0, 0, 0], from: cam.position, relativeTo: nil)
            anchor.addChild(cam)
            let key = DirectionalLight()
            key.light.intensity = 2600
            key.look(at: .zero, from: [0.8, 1.2, 1.0], relativeTo: nil)
            let rim = DirectionalLight()
            rim.light.intensity = 1600
            rim.light.color = UIColor(hex: 0x6FE3FF)
            rim.look(at: .zero, from: [-1, 0.4, -0.8], relativeTo: nil)
            let fill = PointLight()
            fill.light.intensity = 900
            fill.position = [0, -0.3, 0.8]
            anchor.addChild(key); anchor.addChild(rim); anchor.addChild(fill)
            anchor.addChild(turn)
            v.scene.addAnchor(anchor)
            sub = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
                guard let self else { return }
                self.angle += Float(e.deltaTime) * 0.55
                self.turn.orientation = simd_quatf(angle: self.angle - .pi / 2, axis: [0, 1, 0]) * simd_quatf(angle: 0.08, axis: [1, 0, 0])
                self.turn.position.y = sin(self.angle * 1.7) * 0.012
            }
        }

        func show(_ b: Blaster, skin: WeaponSkin?) {
            let key = b.id + "|" + (skin?.id ?? "")
            guard key != current else { return }
            current = key
            for c in Array(turn.children) { c.removeFromParent() }
            guard let built = ModelLibrary.entity(b.model, skin: skin) else { return }
            let m = built.1
            let len = max(0.05, m.bboxMax.z - m.bboxMin.z)
            built.0.scale = SIMD3<Float>(repeating: 0.78 / len)
            turn.addChild(built.0)
        }

        func teardown() { sub?.cancel() }
    }
}
