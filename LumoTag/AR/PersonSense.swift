import ARKit
import QuartzCore
import RealityKit
import UIKit
import Vision

/// Build 18: on-device person detection on the REAR camera frame (Apple Vision, human rectangles).
/// Used to confirm a squad hit lands on a real person (not a wall, a mirror, the floor) and, in solo modes, to block
/// a shot when a person is under the crosshair. The frame is read in memory only: nothing is recorded, saved or
/// uploaded, no faces are detected or stored, and only box positions leave the request.
final class PersonSense {
    private let queue = DispatchQueue(label: "babylon.person", qos: .userInitiated)
    private var busy = false
    /// Last result: crosshair sight + when it was measured (CACurrentMediaTime).
    private(set) var last: (sight: PersonSight, at: Double) = (.unavailable, 0)

    /// Reads the current camera frame of `view` and reports what is under the screen centre, on the main thread.
    /// Calls back with `.unavailable` (and does nothing heavy) when there is no camera frame.
    func check(view: ARView, solo: Bool = false, done: @escaping (PersonSight) -> Void) {
        // automatic weapons fire faster than Vision runs: a result from the last 0.3 s stands for this shot
        if busy {
            done(CACurrentMediaTime() - last.at < 0.3 ? last.sight : .unavailable)
            return
        }
        guard let frame = view.session.currentFrame else { done(.unavailable); return }
        let size = view.bounds.size
        guard size.width > 1, size.height > 1 else { done(.unavailable); return }
        let orientation = view.window?.windowScene?.interfaceOrientation ?? .landscapeRight
        // image (normalized, origin top-left) -> view (normalized) for this screen
        let toView = frame.displayTransform(for: orientation, viewportSize: size)
        let pixels = frame.capturedImage
        // build 25: landscape-left holds the camera upside down for Vision (audit I4)
        let flip = PersonOrient25.rotated180(landscapeLeft: orientation == .landscapeLeft)
        busy = true
        queue.async { [weak self] in
            var boxes: [CGRect] = []
            var ok = false
            let req = VNDetectHumanRectanglesRequest()
            req.upperBodyOnly = false
            let handler = VNImageRequestHandler(cvPixelBuffer: pixels, orientation: flip ? .down : .up, options: [:])
            if (try? handler.perform([req])) != nil {
                ok = true
                for o in req.results ?? [] where o.confidence > (solo ? SoloSafetyRule.minConfidence : 0.35) {
                    // Vision: origin bottom-left -> top-left, then into view space
                    let b = PersonOrient25.toRaw(o.boundingBox, rotated: flip)
                    let img = CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height)
                    let v = img.applying(toView).standardized
                    // build 26 (owner's recording: shots kept being held while he sat with his own legs in view):
                    // solo only holds a shot for a person who stands up into the view, not a lap / legs at the bottom
                    if solo && !SoloSafetyRule.counts(v) { continue }
                    boxes.append(v)
                }
            }
            let sight: PersonSight = ok ? SquadHitRule.sight(crosshair: CGPoint(x: 0.5, y: 0.5), boxes: boxes) : .unavailable
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                self.last = (sight, CACurrentMediaTime())
                done(sight)
            }
        }
    }

    /// Ambient light of the current frame (ARKit estimate), nil when unknown.
    static func ambient(_ view: ARView) -> CGFloat? {
        guard let e = view.session.currentFrame?.lightEstimate else { return nil }
        return e.ambientIntensity
    }
}
