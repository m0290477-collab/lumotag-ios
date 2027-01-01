import SwiftUI
import UIKit
import simd

// MARK: - Build 43: the Galaxy Play pieces kept from build 41/42 after Galaxy41.swift (the old rail shooter, its
// GalaxyView screen and GalaxyScene41) was removed; Galaxy43 is the only Galaxy Play now.

/// The curving flight lane through space (shared by the Galaxy43 scene).
enum GalaxyLane43 {
    static func center(_ s: Float) -> SIMD3<Float> {
        SIMD3<Float>(3.0 * sin(s * 0.021) + 1.5 * sin(s * 0.047 + 1), 1.6 * sin(s * 0.033 + 0.5), -s)
    }
    static func frame(_ s: Float) -> (t: SIMD3<Float>, r: SIMD3<Float>, u: SIMD3<Float>) {
        let t = simd_normalize(center(s + 1) - center(s))
        let r = simd_normalize(simd_cross(t, [0, 1, 0]))
        let u = simd_normalize(simd_cross(r, t))
        return (t, r, u)
    }
    static func point(_ s: Float, _ side: SIMD2<Float>) -> SIMD3<Float> {
        let f = frame(s)
        return center(s) + f.r * side.x + f.u * side.y
    }
}

/// The space behind the 3D view: deep gradient, two nebula clouds in the mode colours and stars, shifting a little
/// with the aim (parallax). Also the whole picture in snapshots and the simulator preview.
struct GalaxySky: View {
    let mode: GameMode
    /// b44: the galaxy being flown: its clean planets view (no stars, no nebula noise) fills the frame.
    var world: World43? = nil
    var aim: SIMD2<Float> = .zero
    var preview = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let tint = Color(hex: Foes41.mood(mode))
            ZStack {
                if let wd = world, let view = Art.ui(wd.view) {
                    Color.black
                    Image(uiImage: view).resizable().interpolation(.high).scaledToFill()
                        .frame(width: w, height: h).clipped()
                } else if let sky = Art.ui(Realism42.skyName(mode)) {
                    // build 42: the same nebula panorama the 3D view flies through
                    Image(uiImage: sky).resizable().interpolation(.high).scaledToFill()
                        .frame(width: w * 2.2, height: h * 1.3)
                        .offset(x: -CGFloat(aim.x) * 30, y: CGFloat(aim.y) * 18)
                        .frame(width: w, height: h).clipped()
                } else {
                LinearGradient(colors: [Color(hex: 0x05030F), Color(hex: 0x0B0828), Color(hex: 0x030208)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [tint.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: w * 0.38)
                    .offset(x: w * 0.22 - CGFloat(aim.x) * 30, y: -h * 0.18 + CGFloat(aim.y) * 18)
                RadialGradient(colors: [Color(hex: 0x3F6BFF).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: w * 0.32)
                    .offset(x: -w * 0.28 - CGFloat(aim.x) * 20, y: h * 0.2 + CGFloat(aim.y) * 12)
                }
                if world == nil {
                Canvas { ctx, size in
                    var g = StoreRotation.Seeded(s: 77)
                    for i in 0..<160 {
                        let x = CGFloat(g.next()) * size.width, y = CGFloat(g.next()) * size.height
                        let r = CGFloat(0.6 + g.next() * (i % 9 == 0 ? 2.2 : 1.1))
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.35 + g.next() * 0.6)))
                    }
                    if preview && Art.ui(Realism42.skyName(mode)) == nil { GalaxySky.drawPreview(ctx, size, mode: mode) }
                }
                .offset(x: -CGFloat(aim.x) * 10, y: CGFloat(aim.y) * 6)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// A drawn gameplay frame (snapshots / simulator): the rail, rocks or enemies, the ship.
    static func drawPreview(_ ctx: GraphicsContext, _ size: CGSize, mode: GameMode) {
        let w = size.width, h = size.height
        let vp = CGPoint(x: w * 0.55, y: h * 0.42)
        // rail: two glowing lines curving to the vanishing point
        for side: CGFloat in [-1, 1] {
            var p = Path()
            p.move(to: CGPoint(x: w * 0.5 + side * w * 0.32, y: h))
            p.addQuadCurve(to: CGPoint(x: vp.x + side * 6, y: vp.y), control: CGPoint(x: w * 0.42 + side * w * 0.12, y: h * 0.62))
            ctx.stroke(p, with: .color(Color(hex: 0x45E6D6).opacity(0.7)), lineWidth: 2)
        }
        for i in 0..<9 {
            let t = CGFloat(i) / 9
            let y = vp.y + (h - vp.y) * t * t
            let half = 6 + w * 0.32 * t * t
            var p = Path(); p.move(to: CGPoint(x: vp.x - half, y: y)); p.addLine(to: CGPoint(x: vp.x + half, y: y))
            ctx.stroke(p, with: .color(Color(hex: 0x45E6D6).opacity(0.25)), lineWidth: 1)
        }
        // rocks / enemies
        var g = StoreRotation.Seeded(s: UInt64(mode.rawValue.count) &* 31 &+ 7)
        for i in 0..<7 {
            let x = w * (0.2 + CGFloat(g.next()) * 0.7), y = h * (0.2 + CGFloat(g.next()) * 0.45)
            let r = 10 + CGFloat(g.next()) * 26
            if mode == .astro || mode == .tunnel || i % 3 == 0 {
                ctx.fill(Path(roundedRect: CGRect(x: x - r, y: y - r * 0.8, width: r * 2, height: r * 1.6), cornerRadius: r * 0.6), with: .color(Color(hex: 0x5A5048)))
                ctx.fill(Path(roundedRect: CGRect(x: x - r * 0.6, y: y - r * 0.7, width: r * 0.8, height: r * 0.5), cornerRadius: r * 0.2), with: .color(Color(hex: 0x7A6A5A)))
            } else {
                let c = Color(hex: [Foe41.dart, .turret, .kamikaze, .shield][i % 4].tint)
                ctx.fill(Path(roundedRect: CGRect(x: x - r * 0.7, y: y - r * 0.3, width: r * 1.4, height: r * 0.6), cornerRadius: r * 0.2), with: .color(Color(hex: 0x5A646C)))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(c))
            }
        }
        if mode == .trial {
            ctx.stroke(Path(ellipseIn: CGRect(x: vp.x - 60, y: vp.y - 50, width: 120, height: 100)), with: .color(Color(hex: 0xFFC94A)), lineWidth: 5)
        }
        if mode == .station || mode == .nebula {
            let c = CGPoint(x: vp.x + 40, y: vp.y - 20)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 90, y: c.y - 90, width: 180, height: 180)), with: .color(Color(hex: 0x3A3F44)), lineWidth: 22)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 26, y: c.y - 26, width: 52, height: 52)), with: .color(Color(hex: 0xFF3B2E)))
        }
        // beam + ship
        let ship = CGPoint(x: w * 0.5, y: h * 0.8)
        var beam = Path(); beam.move(to: CGPoint(x: ship.x, y: ship.y - 14)); beam.addLine(to: CGPoint(x: vp.x + 30, y: vp.y + 10))
        ctx.stroke(beam, with: .color(Color(hex: 0x6FD3FF)), lineWidth: 3)
        var hull = Path()
        hull.move(to: CGPoint(x: ship.x, y: ship.y - 26))
        hull.addLine(to: CGPoint(x: ship.x + 60, y: ship.y + 14))
        hull.addLine(to: CGPoint(x: ship.x, y: ship.y + 4))
        hull.addLine(to: CGPoint(x: ship.x - 60, y: ship.y + 14))
        hull.closeSubpath()
        ctx.fill(hull, with: .color(Color(hex: 0xC9D2DA)))
        ctx.fill(Path(ellipseIn: CGRect(x: ship.x - 8, y: ship.y - 8, width: 16, height: 12)), with: .color(Color(hex: 0x9FE8FF)))
        for s: CGFloat in [-1, 1] { ctx.fill(Path(ellipseIn: CGRect(x: ship.x + s * 18 - 5, y: ship.y + 6, width: 10, height: 10)), with: .color(Color(hex: 0x45E6D6))) }
    }
}

/// A small chip for one enemy type (intro cards).
struct FoeChip: View {
    let foe: Foe41
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: foe.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(foe.color)
            Text(foe.title).font(Theme.label(10, .bold)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(0.5)))
        .overlay(Capsule().stroke(foe.color.opacity(0.6), lineWidth: 1))
    }
}
