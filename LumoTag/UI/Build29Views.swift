import SwiftUI
import UIKit

/// Build 29: the static stage picture of a weapon: its own design rendered offline (gstage_w_<id>, transparent),
/// falling back to the small thumbnail. A finish tints it the same way FinishThumb does.
struct StageArt29: View {
    var blaster: Blaster
    var skin: WeaponSkin?
    static func image(_ key: String) -> UIImage? { UIImage(named: "gstage_" + key) ?? UIImage(named: "gthumb_" + key) }
    var body: some View {
        let key = WeaponShowcase.modelKey(for: blaster)
        GeometryReader { g in
            let h = max(40, min(g.size.height * 0.78, g.size.width * 0.5))
            Group {
                if let ui = Self.image(key) {
                    let pic = Image(uiImage: ui).resizable().interpolation(.high).scaledToFit()
                    if let sk = skin, !(sk.pattern == .solid && sk.tint == nil) {
                        pic.hidden()
                            .overlay(SkinSwatch(skin: sk).mask(pic))
                            .overlay(pic.grayscale(1).blendMode(.softLight).opacity(0.95))
                            .overlay(pic.grayscale(1).blendMode(.overlay).opacity(0.35))
                    } else {
                        pic
                    }
                } else {
                    Image(systemName: "scope").font(.system(size: h * 0.5))
                }
            }
            .frame(maxWidth: g.size.width * 0.86, maxHeight: h)
            .position(x: g.size.width / 2, y: g.size.height * 0.48)
        }
        .accessibilityIdentifier("stageArt_" + key)
    }
}

// MARK: - Theme 29: desert sunset ziggurat backdrop

/// The menu backdrop: one still sunset painting (sky orange → violet, ziggurat with teal energy lines, dunes), a soft
/// parallax drift and light sand particles. One picture, one Canvas; nothing animates under Battery saver, Reduce
/// Motion or in a match.
struct SunsetBackdrop29: View {
    var scene: String
    var animated = true
    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x3A1E4A), Color(hex: 0xE06A2E), Color(hex: 0x5A3418)], startPoint: .top, endPoint: .bottom)
                if let ui = MenuArt26.ui("sunset29_bg") {
                    Image(uiImage: ui).resizable().interpolation(.high).scaledToFill()
                        .frame(width: g.size.width, height: g.size.height).clipped()
                }
                // dense screens (Armory, Store, Settings) get a deeper veil so panels read clearly
                // build 30: deeper, cinematic grade (less saturated sunset so panels and weapons read as premium)
                Color.black.opacity(0.18).blendMode(.saturation)
                LinearGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(Self.veil(scene)), Color.black.opacity(Self.veil(scene) + 0.18)],
                               startPoint: .top, endPoint: .bottom)
                if animated { SandDrift29(size: g.size) }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    static func veil(_ scene: String) -> Double {
        switch scene {
        case "home": return 0.22
        case "standings": return 0.28
        default: return 0.38
        }
    }
}

/// Light drifting sand: ~34 grains in one Canvas at 24 fps.
struct SandDrift29: View {
    var size: CGSize
    private struct Grain { var x, y, r, speed, phase, alpha: Double }
    @State private var grains: [Grain] = []
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, sz in
                for gr in grains {
                    let x = (gr.x * sz.width + t * gr.speed * 38).truncatingRemainder(dividingBy: sz.width + 40) - 20
                    let y = gr.y * sz.height + sin(t * 0.7 + gr.phase) * 10
                    let rect = CGRect(x: x, y: y, width: gr.r * 2.4, height: gr.r)
                    ctx.fill(Path(ellipseIn: rect), with: .color(Color(hex: 0xFFD7A0).opacity(gr.alpha)))
                }
            }
        }
        .onAppear {
            guard grains.isEmpty else { return }
            let n = Sunset29.sandCount(saver: PowerSaver25.now, reduceMotion: UIAccessibility.isReduceMotionEnabled)
            grains = (0..<n).map { _ in Grain(x: .random(in: 0...1), y: .random(in: 0.25...0.95), r: .random(in: 0.8...2.2),
                                              speed: .random(in: 0.4...1.4), phase: .random(in: 0...6.28), alpha: .random(in: 0.18...0.5)) }
        }
        .allowsHitTesting(false)
    }
}

/// Bronze / gold framed dark panel (theme 29).
struct BronzePanel29: View {
    var tint: Color = Color(hex: Sunset29.teal)
    var body: some View {
        // build 30: charcoal panel + hairline + a short accent tick at the top-left (no bronze frame, no glow)
        RoundedRectangle(cornerRadius: Premium30.radius, style: .continuous)
            .fill(Premium30.panelFill)
            .overlay(RoundedRectangle(cornerRadius: Premium30.radius, style: .continuous).strokeBorder(Premium30.hairline, lineWidth: 1))
            .overlay(alignment: .topLeading) {
                Rectangle().fill(tint.opacity(0.9)).frame(width: 28, height: 2).padding(.leading, 12)
            }
    }
}

/// Teal hexagon-ended PLAY shape with a gold rim (theme 29).
struct HexPlate29: Shape {
    func path(in r: CGRect) -> Path {
        let k = min(r.height * 0.42, r.width * 0.12)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + k, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX - k, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX - k, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + k, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.midY)); p.closeSubpath()
        return p
    }
}
