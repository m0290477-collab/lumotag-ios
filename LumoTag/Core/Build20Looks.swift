import SwiftUI

// Build 20: player-card looks: Frames, Backgrounds and Avatars. All original, drawn in code (no image files, so the
// download does not grow). Two kinds: PRO (animated, comes with an existing Pro set; no new purchases) and EARNED
// (a play requirement must be met first, then it is bought with Sparks). A few cheap starters have no requirement.

enum LookKind: String, CaseIterable, Codable { case frame, background, avatar }

enum LookReq: Equatable {
    case none
    case level(Int), drones(Int), wave(Int), bosses(Int), streak(Int), wins(Int)

    func progress(_ p: Profile) -> (now: Int, goal: Int) {
        switch self {
        case .none: return (1, 1)
        case .level(let g): return (Progression.level(for: p.xp).level, g)
        case .drones(let g): return (p.stats.drones, g)
        case .wave(let g): return (p.stats.bestWave, g)
        case .bosses(let g): return (p.stats.bosses, g)
        case .streak(let g): return (max(p.chStreak, p.modeWins["_bestStreak"] ?? 0), g)
        case .wins(let g): return (p.stats.wins, g)
        }
    }
    func met(_ p: Profile) -> Bool { let x = progress(p); return x.now >= x.goal }
    var text: String {
        let ar = L.lang == .ar
        switch self {
        case .none: return ar ? "متاح للكل" : L.tr("Open to everyone")
        case .level(let g): return ar ? "وصل المستوى \(g)" : L.trf("Reach level {0}", "\(g)")
        case .drones(let g): return ar ? "طفّي \(g) درون" : L.trf("Clear {0} drones", "\(g)")
        case .wave(let g): return ar ? "وصل الموجة \(g)" : L.trf("Reach wave {0}", "\(g)")
        case .bosses(let g): return ar ? "اهزم \(g) زعيم" : L.trf("Beat {0} bosses", "\(g)")
        case .streak(let g): return ar ? "سلسلة تحديات \(g) أيام" : L.trf("{0}-day challenge streak", "\(g)")
        case .wins(let g): return ar ? "افز \(g) مباراة جماعية" : L.trf("Win {0} party matches", "\(g)")
        }
    }
}

struct ProfileLook: Identifiable, Hashable {
    let id: String
    let kind: LookKind
    let en: String
    let ar: String
    /// Art style key (drawn by LookArt).
    let style: String
    let a: UInt32
    let b: UInt32
    var price: Int = 0
    var req: LookReq = .none
    var animated = false
    /// Pro: the existing Pro set product that includes it.
    var product: String? = nil
    var symbol: String = "person.fill"
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    var isPro: Bool { product != nil }
    static func == (l: ProfileLook, r: ProfileLook) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum LookCatalog {
    static let frames: [ProfileLook] = [
        ProfileLook(id: "fr_clay", kind: .frame, en: "Clay Ring", ar: "حلقة الطين", style: "solid", a: 0xB9845A, b: 0x7A5236, price: 120),
        ProfileLook(id: "fr_reed", kind: .frame, en: "Marsh Reed", ar: "قصب الأهوار", style: "double", a: 0x9BC47A, b: 0x4E7A3A, price: 600, req: .level(6)),
        ProfileLook(id: "fr_bronze", kind: .frame, en: "Bronze Seal", ar: "ختم البرونز", style: "notch", a: 0xD79A5E, b: 0x8A5A2E, price: 1200, req: .drones(250)),
        ProfileLook(id: "fr_lapis", kind: .frame, en: "Lapis Tile", ar: "بلاط اللازورد", style: "tiles", a: 0x2F5BFF, b: 0xE8C35A, price: 2200, req: .wave(18)),
        ProfileLook(id: "fr_zig", kind: .frame, en: "Ziggurat Steps", ar: "درجات الزقورة", style: "steps", a: 0xE0B060, b: 0x6A4A2A, price: 3200, req: .bosses(30)),
        ProfileLook(id: "fr_ishtar", kind: .frame, en: "Ishtar Gate", ar: "بوابة عشتار", style: "spin", a: 0x2F6BFF, b: 0xFFD25A, price: 4800, req: .streak(7), animated: true),
        ProfileLook(id: "fr_rivers", kind: .frame, en: "Two Rivers", ar: "الرافدين", style: "flow", a: 0x3DF5FF, b: 0x2E7BFF, price: 6500, req: .level(30), animated: true),
        ProfileLook(id: "fr_king", kind: .frame, en: "King's Crown", ar: "تاج الملك", style: "spin", a: 0xFFD25A, b: 0xFF4FD8, price: 9000, req: .wave(30), animated: true),
    ] + ProCatalog.sets.map { p in
        ProfileLook(id: "fr_pro_\(p.key)", kind: .frame, en: p.en, ar: p.ar, style: "spin", a: p.a, b: p.b, animated: true, product: p.product)
    }

    static let backgrounds: [ProfileLook] = [
        ProfileLook(id: "bg_night", kind: .background, en: "Desert Night", ar: "ليل الصحراء", style: "night", a: 0x0B1533, b: 0x23306A, price: 150),
        ProfileLook(id: "bg_dunes", kind: .background, en: "Golden Dunes", ar: "الكثبان الذهبية", style: "dunes", a: 0xE7A95A, b: 0x7A4A2A, price: 800, req: .level(8)),
        ProfileLook(id: "bg_tigris", kind: .background, en: "Tigris Night", ar: "ليل دجلة", style: "river", a: 0x0E2A5A, b: 0x3DA5FF, price: 1600, req: .drones(400)),
        ProfileLook(id: "bg_zig", kind: .background, en: "Ziggurat at Dusk", ar: "الزقورة عند الغروب", style: "ziggurat", a: 0xFF8A4A, b: 0x3A1E4A, price: 2800, req: .wave(20)),
        ProfileLook(id: "bg_ishtar", kind: .background, en: "Ishtar Gate Lapis", ar: "لازورد بوابة عشتار", style: "gate", a: 0x1F4FD8, b: 0xFFD25A, price: 4200, req: .bosses(40)),
        ProfileLook(id: "bg_gardens", kind: .background, en: "Hanging Gardens", ar: "الجنائن المعلقة", style: "gardens", a: 0x1E5A3A, b: 0x9BE07A, price: 5600, req: .streak(10)),
        ProfileLook(id: "bg_stars", kind: .background, en: "Sumerian Starfield", ar: "نجوم سومر", style: "stars", a: 0x05071A, b: 0x8A7CFF, price: 8000, req: .level(35), animated: true),
    ] + ProCatalog.sets.map { p in
        ProfileLook(id: "bg_pro_\(p.key)", kind: .background, en: p.en, ar: p.ar, style: "aurora", a: p.a, b: p.b, animated: true, product: p.product)
    }

    static let avatars: [ProfileLook] = [
        ProfileLook(id: "av_palm", kind: .avatar, en: "Date Palm", ar: "النخلة", style: "disc", a: 0x3A8A4A, b: 0xE8C35A, price: 80, symbol: "leaf.fill"),
        ProfileLook(id: "av_boat", kind: .avatar, en: "Marsh Boat", ar: "مشحوف الأهوار", style: "disc", a: 0x2E6B8A, b: 0xB8E0FF, price: 200, symbol: "sailboat.fill"),
        ProfileLook(id: "av_falcon", kind: .avatar, en: "Falcon", ar: "الصقر", style: "disc", a: 0x8A5A2E, b: 0xFFD9A0, price: 700, req: .level(7), symbol: "bird.fill"),
        ProfileLook(id: "av_moon", kind: .avatar, en: "Moon of Sin", ar: "قمر سين", style: "disc", a: 0x23306A, b: 0xE8E8FF, price: 1300, req: .drones(300), symbol: "moon.stars.fill"),
        ProfileLook(id: "av_lion", kind: .avatar, en: "Lion of Babylon", ar: "أسد بابل", style: "disc", a: 0xC98B2E, b: 0xFFE7A0, price: 2400, req: .bosses(25), symbol: "pawprint.fill"),
        ProfileLook(id: "av_star", kind: .avatar, en: "Star of Ishtar", ar: "نجمة عشتار", style: "disc", a: 0x2F5BFF, b: 0xFFD25A, price: 3600, req: .wave(22), symbol: "star.fill"),
        ProfileLook(id: "av_crown", kind: .avatar, en: "Crown of Ur", ar: "تاج أور", style: "disc", a: 0x6A2A8A, b: 0xFFD25A, price: 6000, req: .streak(14), symbol: "crown.fill"),
    ] + ProCatalog.sets.map { p in
        ProfileLook(id: "av_pro_\(p.key)", kind: .avatar, en: p.en, ar: p.ar, style: "glow", a: p.a, b: p.b, animated: true, product: p.product, symbol: p.symbol)
    }

    static var all: [ProfileLook] { frames + backgrounds + avatars }
    static func by(_ id: String?) -> ProfileLook? { guard let id else { return nil }; return all.first { $0.id == id } }
    static func list(_ k: LookKind) -> [ProfileLook] { k == .frame ? frames : (k == .background ? backgrounds : avatars) }
}

extension ProfileStore {
    func ownsLook(_ l: ProfileLook) -> Bool { l.isPro ? (l.product.map { ownsPro($0) } ?? false) : profile.ownedLooks.contains(l.id) }
    func equippedLook(_ k: LookKind) -> ProfileLook? {
        let id: String? = k == .frame ? profile.frameID : (k == .background ? profile.bgID : profile.avatarID)
        guard let l = LookCatalog.by(id), ownsLook(l) else { return nil }
        return l
    }
    func equipLook(_ l: ProfileLook) {
        guard ownsLook(l) else { return }
        switch l.kind {
        case .frame: profile.frameID = l.id
        case .background: profile.bgID = l.id
        case .avatar: profile.avatarID = l.id
        }
    }
    /// Earned looks: the requirement must be met, then Sparks are spent (callers confirm first). Pro looks never.
    @discardableResult
    func buyLook(_ l: ProfileLook, price: Int? = nil) -> Bool {
        guard !l.isPro, !ownsLook(l), l.req.met(profile) else { return false }
        return spendSparks(price ?? l.price) { $0.ownedLooks.append(l.id) }
    }
}

// MARK: - Art (drawn in code)

struct FrameArt: View {
    let look: ProfileLook
    var size: CGFloat = 60
    @State private var spin = false
    var body: some View {
        let a = Color(hex: look.a), b = Color(hex: look.b)
        ZStack {
            switch look.style {
            case "double":
                RoundedRectangle(cornerRadius: size * 0.22).strokeBorder(a, lineWidth: size * 0.05)
                RoundedRectangle(cornerRadius: size * 0.18).strokeBorder(b, lineWidth: size * 0.03).padding(size * 0.08)
            case "notch":
                RoundedRectangle(cornerRadius: size * 0.08).strokeBorder(LinearGradient(colors: [a, b, a], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: size * 0.07)
            case "tiles":
                RoundedRectangle(cornerRadius: size * 0.2).strokeBorder(a, lineWidth: size * 0.09)
                RoundedRectangle(cornerRadius: size * 0.2).strokeBorder(b, style: StrokeStyle(lineWidth: size * 0.03, dash: [size * 0.06, size * 0.06]))
            case "steps":
                ZigguratFrame().stroke(LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom), lineWidth: size * 0.05)
            case "spin", "flow":
                RoundedRectangle(cornerRadius: size * 0.22)
                    .strokeBorder(AngularGradient(colors: [a, b, .white, a], center: .center, angle: .degrees(spin ? 360 : 0)), lineWidth: size * 0.08)
                    .shadow(color: a.opacity(0.8), radius: size * 0.08)
            default:
                RoundedRectangle(cornerRadius: size * 0.22).strokeBorder(LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom), lineWidth: size * 0.07)
            }
        }
        .frame(width: size, height: size)
        .onAppear { if look.animated && !MotionRule.current { withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) { spin = true } } }
    }
}

private struct ZigguratFrame: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width * 0.1
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.minX + s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.minX + 2 * s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 2 * s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY + s))
        p.addLine(to: CGPoint(x: r.maxX - s, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 2 * s))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct BackgroundArt: View {
    let look: ProfileLook
    @State private var drift = false
    var body: some View {
        let a = Color(hex: look.a), b = Color(hex: look.b)
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let full = Path(CGRect(origin: .zero, size: size))
            var g = SeededRandom(seed: look.id.utf8.reduce(UInt64(11)) { $0 &* 31 &+ UInt64($1) })
            func r() -> CGFloat { CGFloat(g.next() % 10_000) / 10_000 }
            switch look.style {
            case "dunes":
                ctx.fill(full, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFD9A0), a]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                for k in 0..<3 {
                    var p = Path(); let y0 = h * (0.55 + 0.14 * CGFloat(k))
                    p.move(to: CGPoint(x: 0, y: h))
                    for x in stride(from: 0, through: w, by: 8) { p.addLine(to: CGPoint(x: x, y: y0 + sin(x / w * 6 + CGFloat(k)) * h * 0.05)) }
                    p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath()
                    ctx.fill(p, with: .color(b.opacity(0.45 + 0.2 * Double(k))))
                }
            case "river":
                ctx.fill(full, with: .linearGradient(Gradient(colors: [a, .black]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.72, y: h * 0.12, width: h * 0.2, height: h * 0.2)), with: .color(.white.opacity(0.9)))
                for k in 0..<7 {
                    let y = h * 0.62 + CGFloat(k) * h * 0.05
                    ctx.fill(Path(CGRect(x: w * r() * 0.5, y: y, width: w * (0.3 + r() * 0.4), height: 1.5)), with: .color(b.opacity(0.6)))
                }
            case "ziggurat":
                ctx.fill(full, with: .linearGradient(Gradient(colors: [a, b]), startPoint: CGPoint(x: 0, y: h), endPoint: .zero))
                ctx.fill(Path(ellipseIn: CGRect(x: w * 0.42, y: h * 0.28, width: h * 0.3, height: h * 0.3)), with: .color(Color(hex: 0xFFD25A).opacity(0.85)))
                var p = Path(); let base = h * 0.82
                for k in 0..<4 {
                    let inset = w * (0.18 + 0.07 * CGFloat(k)), top = base - h * 0.12 * CGFloat(k + 1)
                    p.addRect(CGRect(x: inset, y: top, width: w - 2 * inset, height: h * 0.12))
                }
                p.addRect(CGRect(x: 0, y: base, width: w, height: h - base))
                ctx.fill(p, with: .color(Color(hex: 0x1A0E22)))
            case "gate":
                ctx.fill(full, with: .color(a))
                let tile = max(10, h / 8)
                for y in stride(from: 0, to: h, by: tile) {
                    for x in stride(from: (Int(y / tile) % 2 == 0 ? 0 : tile / 2), to: w, by: tile) {
                        ctx.stroke(Path(CGRect(x: x, y: y, width: tile, height: tile)), with: .color(.black.opacity(0.18)), lineWidth: 1)
                    }
                }
                for i in 0..<5 {
                    let c = CGPoint(x: w * (0.1 + 0.2 * CGFloat(i)), y: h * 0.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - tile * 0.35, y: c.y - tile * 0.35, width: tile * 0.7, height: tile * 0.7)), with: .color(b))
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - tile * 0.15, y: c.y - tile * 0.15, width: tile * 0.3, height: tile * 0.3)), with: .color(a))
                }
            case "gardens":
                ctx.fill(full, with: .linearGradient(Gradient(colors: [Color(hex: 0x0E2A3A), a]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                for k in 0..<4 {
                    let y = h * (0.35 + 0.15 * CGFloat(k))
                    ctx.fill(Path(CGRect(x: w * 0.1, y: y, width: w * 0.8, height: h * 0.04)), with: .color(Color(hex: 0xC9A06A).opacity(0.7)))
                    for j in 0..<6 { ctx.fill(Path(ellipseIn: CGRect(x: w * (0.12 + 0.13 * CGFloat(j)), y: y - h * 0.06, width: h * 0.08, height: h * 0.07)), with: .color(b.opacity(0.75))) }
                }
            case "aurora":
                ctx.fill(full, with: .linearGradient(Gradient(colors: [Color(hex: 0x05071A), a.opacity(0.7), b.opacity(0.6)]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
                for k in 0..<3 {
                    var p = Path(); let y0 = h * (0.3 + 0.18 * CGFloat(k))
                    p.move(to: CGPoint(x: 0, y: y0))
                    for x in stride(from: 0, through: w, by: 8) { p.addLine(to: CGPoint(x: x, y: y0 + sin(x / w * 5 + CGFloat(k) * 2) * h * 0.08)) }
                    ctx.stroke(p, with: .color(.white.opacity(0.25)), lineWidth: 6)
                }
            default: // night, stars
                ctx.fill(full, with: .linearGradient(Gradient(colors: [a, b]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                let n = look.style == "stars" ? 90 : 45
                for _ in 0..<n {
                    let s = 0.8 + r() * 1.8
                    ctx.fill(Path(ellipseIn: CGRect(x: r() * w, y: r() * h, width: s, height: s)), with: .color(.white.opacity(0.4 + Double(r()) * 0.6)))
                }
            }
        }
        .overlay {
            if look.animated {
                LinearGradient(colors: [.clear, .white.opacity(0.12), .clear], startPoint: .leading, endPoint: .trailing)
                    .offset(x: drift ? 300 : -300)
                    .onAppear { if !MotionRule.current { withAnimation(.linear(duration: 5).repeatForever(autoreverses: false)) { drift = true } } }
            }
        }
        .clipped()
    }
}

struct AvatarArt: View {
    let look: ProfileLook
    var size: CGFloat = 60
    @State private var glow = false
    var body: some View {
        let a = Color(hex: look.a), b = Color(hex: look.b)
        ZStack {
            Circle().fill(RadialGradient(colors: [a.opacity(0.95), a.opacity(0.45)], center: .topLeading, startRadius: 2, endRadius: size))
            Circle().strokeBorder(b.opacity(0.9), lineWidth: max(1.5, size * 0.04))
            // build 22: a drawn picture for every avatar (Pro avatars show their set emblem)
            Group {
                if let art = EmblemArt.id(avatar: look), EmblemArt.has(art) {
                    EmblemCanvas(art: art, hex: look.b, medallion: false).frame(width: size * 0.66, height: size * 0.66)
                } else {
                    Image(systemName: look.symbol).font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(b)
                }
            }
            .shadow(color: look.animated ? b.opacity(glow ? 0.9 : 0.2) : .clear, radius: size * 0.12)
        }
        .frame(width: size, height: size)
        .onAppear { if look.animated && !MotionRule.current { withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glow = true } } }
    }
}

/// The player card with the chosen (or previewed) background, frame and avatar.
struct PlayerCardPreview: View {
    @EnvironmentObject var store: ProfileStore
    var preview: ProfileLook? = nil
    var body: some View {
        let bg = preview?.kind == .background ? preview : store.equippedLook(.background)
        let fr = preview?.kind == .frame ? preview : store.equippedLook(.frame)
        let av = preview?.kind == .avatar ? preview : store.equippedLook(.avatar)
        let lv = Progression.level(for: store.profile.xp).level
        HStack(spacing: 8) {
            ZStack {
                if let av { AvatarArt(look: av, size: 40) } else {
                    Circle().fill(Color.white.opacity(0.1)).frame(width: 40, height: 40)
                        .overlay(Image(systemName: "person.fill").foregroundStyle(Theme.dim))
                }
                if let fr { FrameArt(look: fr, size: 52) }
            }
            .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.profile.name.isEmpty ? "Player" : store.profile.name).font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1)
                Text(RankStep.current(level: lv).name).font(Theme.body(9.5, .bold)).foregroundStyle(Theme.amber).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background {
            if let bg { BackgroundArt(look: bg) } else { LinearGradient(colors: [Theme.navy, Color(hex: 0x1A2550)], startPoint: .top, endPoint: .bottom) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.15)))
        .accessibilityIdentifier("playerCardPreview")
    }
}
