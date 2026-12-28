import RealityKit
import SwiftUI
import UIKit

// Build 22: drawn emblems for charms / avatars / effect tiles, the 3D charm built from the same art, the Pro-set parts
// strip for Try it, the Try-finished stats card and soft full-screen edge light.

// MARK: - 2D emblem

/// One emblem drawn from EmblemArt (vector, same art as the 3D charm). `medallion` puts it on a round enamel badge.
struct EmblemCanvas: View {
    let art: String
    let hex: UInt32
    var medallion = true
    var body: some View {
        Canvas { g, size in
            guard let d = EmblemArt.design(art) else { return }
            g.withCGContext { ctx in
                EmblemDraw.draw(d, in: ctx, rect: CGRect(origin: .zero, size: size), color: UIColor(hex: hex).cgColor, medallion: medallion)
            }
        }
        .accessibilityIdentifier("emblem_\(art)")
    }
}

// MARK: - 3D charm texture

enum EmblemTexture {
    private static var cache: [String: TextureResource] = [:]

    /// The emblem art (no badge) on a transparent square, for the charm faces.
    static func image(art: String, hex: UInt32, size: CGFloat = 256, mirrored: Bool = false) -> CGImage? {
        guard let d = EmblemArt.design(art) else { return nil }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { r in
            let ctx = r.cgContext
            if mirrored { ctx.translateBy(x: size, y: 0); ctx.scaleBy(x: -1, y: 1) }
            EmblemDraw.draw(d, in: ctx, rect: CGRect(x: 0, y: 0, width: size, height: size), color: UIColor(hex: hex).cgColor, medallion: false, glow: false)
        }
        return img.cgImage
    }

    static func texture(art: String, hex: UInt32, mirrored: Bool) -> TextureResource? {
        let key = "\(art)|\(hex)|\(mirrored)"
        if let t = cache[key] { return t }
        guard let cg = image(art: art, hex: hex, mirrored: mirrored),
              let t = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) else { return nil }
        cache[key] = t
        return t
    }
}

enum EmblemMeshCache {
    private static var cache: [String: MeshResource] = [:]
    static func mesh(art: String, scale: Float, depth: Float) -> MeshResource? {
        let key = "\(art)|\(scale)|\(depth)"
        if let m = cache[key] { return m }
        guard let d = EmblemArt.design(art) else { return nil }
        let data = EmblemMesh.extrude(d, scale: scale, depth: depth)
        guard !data.indices.isEmpty else { return nil }
        var desc = MeshDescriptor(name: "emblem_\(art)")
        desc.positions = MeshBuffers.Positions(data.positions)
        desc.normals = MeshBuffers.Normals(data.normals)
        desc.primitives = .triangles(data.indices)
        guard let m = try? MeshResource.generate(from: [desc]) else { return nil }
        cache[key] = m
        return m
    }
}

// MARK: - Pro set parts (Try it)

/// Every part of a Pro set, drawn, so nothing of the set is hidden while the range plays (finish, tracer, hit,
/// muzzle light and the set charm, swinging).
struct SetPartsStrip: View {
    let spec: LookSpec
    let blaster: Blaster
    var body: some View {
        let ar = L.lang == .ar
        HStack(spacing: 8) {
            part(ar ? "الطلاء" : L.tr("Finish")) {
                if let f = spec.finish { FinishThumb(model: blaster.gearKey, skin: f, height: 22) } else { WeaponThumb(model: blaster.gearKey, height: 22) }
            }
            part(ar ? "الشعاع" : L.tr("Beam")) {
                Capsule().fill(LinearGradient(colors: [.white, spec.tracer.color, spec.tracer.color.opacity(0.05)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 40, height: 5).shadow(color: spec.tracer.color, radius: 4)
            }
            part(ar ? "الإصابة" : L.tr("Hit")) {
                if let p = spec.proEffect { EmblemCanvas(art: EmblemArt.id(fx: p), hex: p.b, medallion: false).frame(width: 26, height: 26) }
                else { EmblemCanvas(art: EmblemArt.id(for: spec.effect), hex: spec.tracer.hex, medallion: false).frame(width: 26, height: 26) }
            }
            part(ar ? "الباعث" : L.tr("Emitter")) {
                let c = Color(hex: spec.muzzle ?? spec.tracer.hex)
                ZStack {
                    Circle().fill(RadialGradient(colors: [.white, c, c.opacity(0)], center: .center, startRadius: 0, endRadius: 13)).frame(width: 26, height: 26)
                }
            }
            if let ch = spec.charm {
                part(ar ? "الميدالية" : L.tr("Charm")) { SwingingCharm(charm: ch, size: 24).frame(height: 30, alignment: .top) }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.45)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0xFFE7A0).opacity(0.5), lineWidth: 1))
        .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
        .accessibilityIdentifier("setParts")
    }

    private func part<V: View>(_ label: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(spacing: 2) {
            v().frame(height: 30)
            Text(label).font(Theme.body(8.5, .heavy)).foregroundStyle(Color(hex: 0xFFE7A0)).lineLimit(1)
        }
        .frame(minWidth: 44)
    }
}

// MARK: - Try finished card

/// Bottom card after a timed try: shots, hits, kills and accuracy, then Again / Back. Sits low so the drones above
/// stay in view.
struct TryFinishedCard: View {
    let stats: TryStats
    let showStats: Bool
    var again: () -> Void
    var back: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(ar ? "انتهت التجربة" : L.tr("Try finished")).font(Theme.display(18)).foregroundStyle(.white)
                if showStats {
                    HStack(spacing: 12) {
                        stat(ar ? "طلقات" : L.tr("Shots"), "\(stats.shots)", Theme.dim)
                        stat(ar ? "إصابات" : L.tr("Hits"), "\(stats.hits)", Theme.cyan)
                        stat(ar ? "طفّيت" : L.tr("Takedowns"), "\(stats.kills)", Color(hex: 0xFF5A4F))
                        stat(ar ? "الدقة" : L.tr("Accuracy"), "\(stats.accuracy)%", Theme.amber)
                    }
                    .accessibilityIdentifier("tryStats")
                }
            }
            Spacer(minLength: 8)
            Button(ar ? "مرة ثانية" : L.tr("Again"), action: again).buttonStyle(NeonButtonStyle(color: Theme.amber)).frame(maxWidth: 170)
            Button(ar ? "رجوع للمتجر" : L.tr("Back to Store"), action: back).buttonStyle(NeonButtonStyle(color: Theme.cyan)).frame(maxWidth: 190)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.navy.opacity(0.92)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
        .environment(\.layoutDirection, L.lang.isRTL ? .rightToLeft : .leftToRight)
        .accessibilityIdentifier("tryFinished")
    }

    private func stat(_ label: String, _ value: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(Theme.num(17)).foregroundStyle(c).environment(\.layoutDirection, .leftToRight)
            Text(label).font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim)
        }
    }
}

// MARK: - Soft edge light (full screen, no hard edge)

/// Red light from the screen edges sized to the whole screen (the build-21 gradient had a fixed radius, so on a wide
/// landscape screen it filled the safe area as a hard-edged rectangle). The centre always stays clear.
struct EdgeLight: View {
    var color: Color
    var opacity: Double
    var body: some View {
        ZStack {
            // build 24: edges only. The middle 60% of the screen stays completely clear (build 22's ellipse started
            // at 42% and its corners were fully red, which on a wide screen tinted the whole picture).
            EllipticalGradient(stops: [.init(color: .clear, location: 0.0), .init(color: .clear, location: 0.62),
                                       .init(color: color.opacity(opacity * 0.35), location: 0.8), .init(color: color.opacity(opacity * 0.8), location: 1.0)],
                               center: .center, startRadiusFraction: 0, endRadiusFraction: 0.98)
            LinearGradient(colors: [color.opacity(opacity * 0.35), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.09, y: 0.5))
            LinearGradient(colors: [color.opacity(opacity * 0.35), .clear], startPoint: .trailing, endPoint: UnitPoint(x: 0.91, y: 0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
