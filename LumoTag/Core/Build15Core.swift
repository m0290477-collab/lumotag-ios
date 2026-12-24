import CoreGraphics
import Foundation
import simd

// Build 15 (owner tested build 14 on his iPhone 17 Pro Max: "the camera is zoomed in" and "the ones you kill are
// very close"). Pure rules, unit-tested, no ARKit / RealityKit here.
// - camera view: how much of the camera picture the screen shows (the camera image itself is never scaled or
//   post-processed; only the AR view's frame changes)
// - camera format choice (widest field of view at 60 fps, 30 fps when the phone is hot)
// - enemy hold distances and a little more aim help at range

// MARK: - Camera view

/// Settings › Graphics › Camera view.
/// The landscape screen (~2.17:1 on a Pro Max) is much wider than the camera picture (4:3). Filling the screen
/// cuts ~40% of the picture off the top and bottom, which looks like a zoom. Wide shows a 16:9 window of the
/// picture (like the Camera app's video mode) with thin dark side bars; Full shows the whole 4:3 picture.
enum CameraView: String, Codable, CaseIterable, Identifiable {
    case wide, full, fill
    var id: String { rawValue }
}

enum CameraFit {
    static let wideAspect: CGFloat = 16.0 / 9.0

    /// Width / height the AR view should have. nil = fill the whole screen.
    /// `camera` = the camera picture's landscape aspect (e.g. 1920×1440 = 1.333).
    static func aspect(_ mode: CameraView, camera: CGFloat) -> CGFloat? {
        guard camera > 0.5 else { return nil }
        switch mode {
        case .fill: return nil
        case .full: return camera
        // never narrower than the camera itself (a 16:9 camera format shows whole)
        case .wide: return max(camera, wideAspect)
        }
    }

    /// The AR view's frame inside the screen: as tall as the screen, centred, `aspect` wide. When the screen is
    /// not wider than that (or `aspect` is nil) it fills the screen.
    static func frame(in size: CGSize, aspect: CGFloat?) -> CGRect {
        let full = CGRect(origin: .zero, size: size)
        guard let a = aspect, size.width > 0, size.height > 0 else { return full }
        if size.width / size.height > a + 0.01 {
            let w = (size.height * a).rounded()
            return CGRect(x: ((size.width - w) / 2).rounded(), y: 0, width: w, height: size.height)
        }
        return full
    }

    /// Share of the camera picture's height the screen shows (1 = all of it).
    static func shownHeight(viewAspect v: CGFloat, camera c: CGFloat) -> CGFloat {
        guard v > 0, c > 0 else { return 1 }
        return min(1, c / v)
    }

    /// Horizontal field of view (degrees) from the camera intrinsics.
    static func horizontalFOV(imageWidth w: Float, fx: Float) -> Float {
        guard w > 0, fx > 0 else { return 0 }
        return 2 * atan(w / (2 * fx)) * 180 / .pi
    }

    struct Format: Equatable {
        var width: CGFloat
        var height: CGFloat
        var fps: Int
        /// From the 1x wide camera (ARKit world tracking only offers that one for the picture).
        var wideCamera: Bool = true
        var aspect: CGFloat { max(width, height) / max(1, min(width, height)) }
        var pixels: CGFloat { width * height }
    }

    /// Index of the format to use. The picture shape is fixed first: the widest field of view the 1x camera gives
    /// at 60 fps and at most 1920 wide (4K runs at 30 fps and heats the phone): the 4:3 full-sensor picture, then the
    /// sharpest. `lowPower` (30 fps setting, battery saver, warm phone) takes a 30 fps format of the SAME shape and
    /// keeps the 60 fps one when the phone has no such format, so the view never narrows or jumps mid-match.
    /// Build 16 `saver` (Battery saver): the smallest picture of that shape that is still at least 1280 wide.
    static func pick(_ formats: [Format], lowPower: Bool, saver: Bool = false) -> Int? {
        guard !formats.isEmpty else { return nil }
        let wideOnes = formats.indices.filter { formats[$0].wideCamera }
        let pool = wideOnes.isEmpty ? Array(formats.indices) : wideOnes
        func best(_ ids: [Int], smallest: Bool = false) -> Int? {
            ids.max { a, b in
                let fa = formats[a], fb = formats[b]
                // smaller aspect (closer to 4:3) = more of the sensor; then more (or, for the saver, fewer) pixels
                if abs(fa.aspect - fb.aspect) > 0.05 { return fa.aspect > fb.aspect }
                return smallest ? fa.pixels > fb.pixels : fa.pixels < fb.pixels
            }
        }
        let small = pool.filter { max(formats[$0].width, formats[$0].height) <= 1920 }
        guard let shapeIndex = best(small.filter { formats[$0].fps >= 60 }) ?? best(pool.filter { formats[$0].fps >= 60 }) ?? best(pool) else {
            return nil
        }
        let shape = formats[shapeIndex].aspect
        let same = small.filter { abs(formats[$0].aspect - shape) <= 0.05 }
        if saver {
            let ok = same.filter { max(formats[$0].width, formats[$0].height) >= 1280 }
            if let i = best(ok.filter { formats[$0].fps <= 30 }, smallest: true) { return i }
            if let i = best(ok, smallest: true) { return i }
        }
        if lowPower || saver, let i = best(same.filter { formats[$0].fps <= 30 }) { return i }
        return shapeIndex
    }
}

// MARK: - Engagement distances

enum EngageRules {
    /// How close a drone may get to where you stand now: 2.5 m; bosses 4 m (3 m in a small room).
    static func holdDistance(boss: Bool, arena: RoomArena?) -> Float {
        guard boss else { return SpawnRules.holdMin }
        return arena?.bossMin ?? SpawnRules.bossMin
    }

    /// Defend the Core: the core sits 3 m ahead (2.5 m when the room in front is tighter).
    static func coreDistance(arena: RoomArena?, facing: Float) -> Float {
        guard let a = arena, a.probes.contains(where: { $0.distance != nil }) else { return 3.0 }
        return max(SpawnRules.holdMin, min(3.0, a.free(atAngle: facing) - 0.6))
    }

    /// Enemies now sit 3-5 m away instead of 2-3.4 m, so they look ~35% smaller. A little more aim help with
    /// range keeps the game about as easy as before: ×1 up to 2.5 m, +12% per metre, at most ×1.36. Damage is
    /// unchanged.
    static func aimScale(distance d: Float) -> Float {
        1 + max(0, min(0.36, (d - SpawnRules.holdMin) * 0.12))
    }
    static func aimScale(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> Float { aimScale(distance: simd_distance(from, to)) }
}
