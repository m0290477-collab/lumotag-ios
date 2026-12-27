import CoreGraphics
import Foundation
import QuartzCore

// Build 16 (owner, iPhone 17 Pro Max: "the phone gets hot and drains the battery", "it stutters as soon as a match
// opens", "the HUD sits on the picture while the side bars stay empty", "the gun is too big"). Pure rules, unit-tested.

// MARK: - Render scale

enum RenderScaleRule {
    /// Render resolution factor (1 = native). Battery saver 0.8; the thermal guard gives 0.9 (warm) / 0.8 (hot).
    /// Never below 0.75 so the camera picture stays clear.
    static func factor(batterySaver: Bool, thermal: Double) -> Double {
        max(0.75, min(batterySaver ? 0.8 : 1, thermal))
    }
}

// MARK: - Start-up timing log (debug builds print it; release keeps only the worst-frame number in the FPS meter)

enum StartupLog {
    private static var t0: CFTimeInterval = 0
    private static var last: CFTimeInterval = 0
    /// Lines of the last match start ("+ms step"), newest last. Kept small.
    private(set) static var lines: [String] = []

    static func begin(_ what: String) {
        t0 = CACurrentMediaTime()
        last = t0
        lines.removeAll(keepingCapacity: true)
        mark(what)
    }

    static func mark(_ what: String) {
        let now = CACurrentMediaTime()
        if t0 == 0 { t0 = now; last = now }
        let line = String(format: "+%5.0f ms (Δ %4.0f) %@", (now - t0) * 1000, (now - last) * 1000, what)
        last = now
        if lines.count > 40 { lines.removeFirst() }
        lines.append(line)
        #if DEBUG
        print("[startup] " + line)
        #endif
    }
}

// MARK: - In-match HUD in the camera side bars

enum HUDBars {
    /// Narrowest bar (points) the side HUD moves into; thinner bars keep the classic over-the-picture layout.
    static let minBar: CGFloat = 64

    /// Width of each dark side bar when the AR view is narrower than the screen (Wide / Whole picture), else 0.
    static func barWidth(screen: CGSize, aspect: CGFloat?) -> CGFloat {
        guard let a = aspect, screen.height > 0 else { return 0 }
        let f = CameraFit.frame(in: screen, aspect: a)
        return max(0, (screen.width - f.width) / 2)
    }

    /// True when the side controls live in the bars (bars at least `minBar` wide).
    static func useBars(screen: CGSize, aspect: CGFloat?) -> Bool { barWidth(screen: screen, aspect: aspect) >= minBar }

    /// Button size that fits a bar (with a small margin), between 44 and `preferred`.
    static func fit(_ preferred: CGFloat, bar: CGFloat) -> CGFloat { max(44, min(preferred, bar - 10)) }
}

// MARK: - Weapon on screen

extension ViewmodelFit {
    /// Build 16: at hip the gun is drawn 12% smaller (≈23% less screen area) and a little lower, so drones and the
    /// room show more. Aiming down sights blends back to full size, so the sight line stays on the crosshair.
    static let hipShrink: Float = 0.88
    static let hipExtraDrop: Float = 0.004   // build 24: was 0.012 (the receiver was cut off by the bottom edge)

    /// Holder scale for an ADS blend `a` (0 hip ... 1 aimed).
    static func scale(size: Float, adsBlend a: Float) -> Float {
        size * (hipShrink + (1 - hipShrink) * max(0, min(1, a)))
    }
}

// MARK: - Showcase fit (Home / Armory pedestal)

enum ShowcaseFit {
    /// Uniform scale that fits a weapon (bounding box `size`, metres) on the turntable: it turns about its vertical
    /// axis, so its width is the diagonal of the x/z box. The camera sees `fovY` degrees vertically from `distance`
    /// metres; `aspect` = view width / height. `fill` = share of the view the weapon may take. Long guns are also
    /// capped at `maxLength` so every weapon reads at a similar size.
    static func scale(size: SIMD3<Float>, fovY: Float, distance: Float, aspect: Float, fill: Float = 0.72, maxLength: Float = 0.78) -> Float {
        let visH = 2 * distance * tan(fovY * .pi / 360)
        let visW = visH * max(0.4, aspect)
        let diag = max(0.01, (size.x * size.x + size.z * size.z).squareRoot())
        let h = max(0.01, size.y)
        let len = max(0.01, max(size.x, size.z))
        // the near end swings toward the camera while it turns: leave room for perspective
        return min(visW * fill / diag, visH * fill * 0.8 / h, maxLength / len)
    }
}

extension ViewmodelFit {
    /// Build 24 (owner: "the gun is angled to the right and cut at the bottom"): less side-on at hip (yaw -0.03 rad,
    /// was -0.07) and 6% further in from the right edge, so it reads like a classic shooter viewmodel.
    static let hipYaw: Float = -0.03
    static let hipInward: Float = 0.94
}
