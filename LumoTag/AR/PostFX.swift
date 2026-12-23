import SwiftUI

/// Cinematic look, build 5 onward: lightweight SwiftUI overlays only.
///
/// Builds 3-4 ran a full-screen Core Image pass (bloom blur, colour grade, vignette, film grain, slow-motion
/// colour drain) on RealityKit's final image. That image already contains the camera feed, so the pass softened
/// and grained the passthrough and cost a lot of GPU every frame. Now nothing is ever drawn over or into the
/// camera image by the renderer: no render callback, no blur, no grain, no desaturation. Hit flashes, the
/// vignette and the slow-motion edge are plain SwiftUI layers on top, which the system composites for free.
final class PostFX {
    /// Settings › Game › Cinematic effects (off by default).
    static var enabled = false

    /// 0...1 slow-motion amount (final tag). Only darkens the screen edges.
    var slowmo: Float = 0
    /// 0...1 kept for the game code; the red hit flash is the SwiftUI `RedFlash` layer.
    var hurt: Float = 0
}

/// Soft dark edges (only when cinematic effects are on); stronger while the final-tag slow motion plays.
/// A static gradient: no per-frame work, and it never touches the camera pixels themselves.
struct CinematicEdges: View {
    var slowmo: Bool
    var body: some View {
        if PostFX.enabled {
            RadialGradient(colors: [.clear, Color.black.opacity(slowmo ? 0.6 : 0.28)], center: .center, startRadius: 260, endRadius: 760)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.35), value: slowmo)
        }
    }
}
