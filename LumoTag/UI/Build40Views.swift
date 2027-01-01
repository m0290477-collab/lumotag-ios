import SwiftUI
import UIKit

// MARK: - Build 40 shared pieces

/// A Sparks price that never wraps or truncates (owner IMG_0348-0357): crystal + compact number on one line.
struct PriceTag: View {
    let price: Int
    var size: CGFloat = 12
    var color: Color = Theme.amberHot
    var full = false
    var body: some View {
        HStack(spacing: 3) {
            CrystalIcon(size: size + 1)
            Text(full ? price.grouped : price.compact)
                .font(Theme.number(size)).foregroundStyle(color)
                .lineLimit(1).fixedSize()
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Build 40 (owner: "everything looks the same"): every tier has its own frame SHAPE and effect, not only a colour.
/// Normal = plain, Special = cut corners + inner line, Pro = corner brackets, Legendary = double gold edge with a moving
/// shine, Mythic = animated rainbow edge.
struct TierFrame: ViewModifier {
    let rarity: Rarity
    var selected = false
    var cut: CGFloat = 8
    func body(content: Content) -> some View {
        content
            .background(TierFill(rarity: rarity, cut: cut))
            .overlay(TierEdge(rarity: rarity, selected: selected, cut: cut))
    }
}

extension View {
    func tierFrame(_ r: Rarity, selected: Bool = false, cut: CGFloat = 8) -> some View { modifier(TierFrame(rarity: r, selected: selected, cut: cut)) }
}

struct TierFill: View {
    let rarity: Rarity
    var cut: CGFloat = 8
    var body: some View {
        let top: Color = rarity.color.opacity(rarity == .common ? 0.08 : 0.2)
        let bottom: Color = Color(hex: 0x10161B, alpha: 0.92)
        switch rarity {
        case .common:
            RoundedRectangle(cornerRadius: 4).fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
        case .rare:
            Plate(cut: cut).fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
        case .epic:
            Hex(cut: cut).fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
        case .legendary, .mythic:
            Hex(cut: cut).fill(LinearGradient(colors: [top, rarity.color.opacity(0.06), bottom], startPoint: .top, endPoint: .bottom))
        }
    }
}

struct TierEdge: View {
    let rarity: Rarity
    var selected = false
    var cut: CGFloat = 8
    var body: some View {
        let c: Color = selected ? Theme.teal : rarity.color
        switch rarity {
        case .common:
            RoundedRectangle(cornerRadius: 4).stroke(c.opacity(selected ? 1 : 0.45), lineWidth: selected ? 2 : 1)
        case .rare:
            ZStack {
                Plate(cut: cut).stroke(c.opacity(0.85), lineWidth: selected ? 2 : 1.2)
                Plate(cut: cut).inset(by: 3).stroke(c.opacity(0.25), lineWidth: 1)
            }
        case .epic:
            ZStack {
                Hex(cut: cut).stroke(c.opacity(0.75), lineWidth: selected ? 2 : 1.2)
                CornerBrackets().stroke(c, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        case .legendary:
            ZStack {
                Hex(cut: cut).stroke(LinearGradient(colors: [Color(hex: 0xFFF2C8), c, Color(hex: 0x9C5A0C)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
                Hex(cut: cut).inset(by: 3).stroke(c.opacity(0.45), lineWidth: 1)
                ShineSweep(color: Color(hex: 0xFFF2C8)).clipShape(Hex(cut: cut)).allowsHitTesting(false)
            }
        case .mythic:
            MythicEdge(cut: cut)
        }
    }
}

extension Plate: InsettableShape {
    func inset(by amount: CGFloat) -> InsetPlate { InsetPlate(base: self, inset: amount) }
}
struct InsetPlate: InsettableShape {
    var base: Plate
    var inset: CGFloat
    func path(in r: CGRect) -> Path { base.path(in: r.insetBy(dx: inset, dy: inset)) }
    func inset(by amount: CGFloat) -> InsetPlate { InsetPlate(base: base, inset: inset + amount) }
}

/// Four short corner brackets (the Pro tier mark).
struct CornerBrackets: Shape {
    func path(in r: CGRect) -> Path {
        let l = min(r.width, r.height) * 0.16
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 2, y: r.minY + l)); p.addLine(to: CGPoint(x: r.minX + 2, y: r.minY + 2)); p.addLine(to: CGPoint(x: r.minX + l, y: r.minY + 2))
        p.move(to: CGPoint(x: r.maxX - l, y: r.minY + 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.minY + 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.minY + l))
        p.move(to: CGPoint(x: r.minX + 2, y: r.maxY - l)); p.addLine(to: CGPoint(x: r.minX + 2, y: r.maxY - 2)); p.addLine(to: CGPoint(x: r.minX + l, y: r.maxY - 2))
        p.move(to: CGPoint(x: r.maxX - l, y: r.maxY - 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.maxY - 2)); p.addLine(to: CGPoint(x: r.maxX - 2, y: r.maxY - l))
        return p
    }
}

/// A slow diagonal light sweep (Legendary).
struct ShineSweep: View {
    var color: Color = .white
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: q.tier == .saver || SnapshotEnv.active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let x = CGFloat((t * 0.3).truncatingRemainder(dividingBy: 1.6)) - 0.3
                LinearGradient(colors: [.clear, color.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.3)
                    .rotationEffect(.degrees(18))
                    .offset(x: x * g.size.width)
            }
        }
        .blendMode(.plusLighter)
    }
}

/// Animated rainbow edge (Mythic).
struct MythicEdge: View {
    var cut: CGFloat = 8
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: q.tier == .saver || SnapshotEnv.active)) { tl in
            let a = (tl.date.timeIntervalSinceReferenceDate * 60).truncatingRemainder(dividingBy: 360)
            Hex(cut: cut).stroke(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center, angle: .degrees(a)), lineWidth: 2.4)
                .shadow(color: Rarity.mythic.color.opacity(0.7), radius: 5)
        }
    }
}

/// Pattern drawn for banners and name cards: the pattern kind comes from the item index, so items differ in
/// shape as well as colour (owner: every item unique art).
struct Pattern40: View {
    let seed: Int
    let c1: Color
    let c2: Color
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let kind = abs(seed) % 8
            let line = GraphicsContext.Shading.color(c2.opacity(0.28))
            switch kind {
            case 0:   // chevrons
                var x: CGFloat = -h
                while x < w + h {
                    var p = Path(); p.move(to: CGPoint(x: x, y: h)); p.addLine(to: CGPoint(x: x + h * 0.5, y: h * 0.5)); p.addLine(to: CGPoint(x: x, y: 0))
                    ctx.stroke(p, with: line, lineWidth: 3); x += h * 0.45
                }
            case 1:   // diagonal stripes
                var x: CGFloat = -h
                while x < w { var p = Path(); p.move(to: CGPoint(x: x, y: h)); p.addLine(to: CGPoint(x: x + h, y: 0)); ctx.stroke(p, with: line, lineWidth: 5); x += 16 }
            case 2:   // dots
                var y: CGFloat = 6
                while y < h { var x: CGFloat = 6; while x < w { ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: line); x += 12 }; y += 12 }
            case 3:   // circuit traces
                for i in 0..<Int(max(1, h / 10)) {
                    let y = CGFloat(i) * 10 + 5
                    var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w * 0.3 + CGFloat(i % 3) * 20, y: y))
                    p.addLine(to: CGPoint(x: w * 0.3 + CGFloat(i % 3) * 20 + 8, y: y - 6)); p.addLine(to: CGPoint(x: w, y: y - 6))
                    ctx.stroke(p, with: line, lineWidth: 1.2)
                    ctx.fill(Path(ellipseIn: CGRect(x: w * 0.3 + CGFloat(i % 3) * 20 - 2, y: y - 2, width: 4, height: 4)), with: line)
                }
            case 4:   // waves
                for i in 0..<5 {
                    var p = Path()
                    let base = h * (0.2 + CGFloat(i) * 0.17)
                    p.move(to: CGPoint(x: 0, y: base))
                    var x: CGFloat = 0
                    while x <= w { p.addLine(to: CGPoint(x: x, y: base + sin(x / 18 + CGFloat(i)) * 5)); x += 6 }
                    ctx.stroke(p, with: line, lineWidth: 2)
                }
            case 5:   // hex grid
                let s: CGFloat = 12
                var row = 0
                var y: CGFloat = 0
                while y < h + s {
                    var x: CGFloat = row % 2 == 0 ? 0 : s * 0.87
                    while x < w + s {
                        var p = Path()
                        for k in 0..<6 {
                            let a = CGFloat(k) * .pi / 3
                            let pt = CGPoint(x: x + cos(a) * s * 0.5, y: y + sin(a) * s * 0.5)
                            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                        }
                        p.closeSubpath()
                        ctx.stroke(p, with: line, lineWidth: 1)
                        x += s * 1.74
                    }
                    y += s * 0.75; row += 1
                }
            case 6:   // sun rays
                let c = CGPoint(x: w * 0.85, y: h * 0.5)
                for k in 0..<18 {
                    let a = CGFloat(k) * .pi / 9
                    var p = Path(); p.move(to: c); p.addLine(to: CGPoint(x: c.x + cos(a) * w, y: c.y + sin(a) * w))
                    ctx.stroke(p, with: line, lineWidth: 2)
                }
            default:  // stars
                var g = StoreRotation.Seeded(s: UInt64(abs(seed) + 7))
                for _ in 0..<40 {
                    let x = CGFloat(g.next()) * w, y = CGFloat(g.next()) * h, r = 0.6 + CGFloat(g.next()) * 1.6
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(c2.opacity(0.5)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

enum Seed40 {
    /// The number at the end of a cosmetic id ("banner.12" -> 12).
    static func of(_ id: String) -> Int { Int(id.split(separator: ".").last ?? "") ?? id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 97 }
}

/// Wide profile banner art.
struct BannerArt: View {
    let item: Cosmetic
    var body: some View {
        ZStack {
            LinearGradient(colors: [item.color, item.color2.opacity(0.75)], startPoint: .leading, endPoint: .trailing)
            Pattern40(seed: Seed40.of(item.id), c1: item.color, c2: item.color2)
            GeometryReader { g in
                Image(systemName: item.symbol).font(.system(size: g.size.height * 0.8, weight: .bold))
                    .foregroundStyle(item.color2.opacity(0.22)).position(x: g.size.width * 0.86, y: g.size.height * 0.5)
            }
            if item.rarity >= .legendary { ShineSweep(color: item.color2) }
            LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
        }
        .clipped()
    }
}

/// The player's name in the worn name colour.
struct NameText: View {
    let name: String
    let colorID: String?
    var size: CGFloat = 22
    var body: some View {
        let c = colorID.flatMap { Cosmetics.item($0) }
        let style: AnyShapeStyle = (c == nil || Cosmetics.isDefault(c!.id))
            ? AnyShapeStyle(Theme.text)
            : AnyShapeStyle(LinearGradient(colors: [c!.color, c!.color2], startPoint: .leading, endPoint: .trailing))
        Text(name).font(Theme.title(size)).foregroundStyle(style).lineLimit(1).minimumScaleFactor(0.55)
    }
}

/// Avatar circle: the own photo (when chosen) or the drawn avatar.
struct AvatarView: View {
    let profile: Profile
    var size: CGFloat = 30
    var body: some View {
        let av = Cosmetics.item(profile.wearing(.avatar) ?? "avatar.default")
        ZStack {
            if profile.showsPhoto, let img = PhotoStore40.image() {
                Image(uiImage: img).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle())
            } else {
                Circle().fill(av?.color2 ?? Theme.gunmetal).frame(width: size, height: size)
                Image(systemName: av?.symbol ?? "person.fill").font(.system(size: size * 0.46, weight: .bold)).foregroundStyle(av?.color ?? Theme.text)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Screen identities (owner: "everything looks the same")

enum Ambience: String { case home, store, armory, season, profile, friends, modes }

/// A tint + motif drawn over each screen's backdrop: Store = warm gold hangar light shafts, Armory = blue tech-lab
/// grid, Season = green hanging-garden vines, Profile = personal banner glow, Friends = teal signal rings.
struct ScreenAmbience: View {
    let kind: Ambience
    var body: some View {
        ZStack {
            tint
            Canvas { ctx, size in ScreenAmbience.draw(kind, ctx, size) }.allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    @ViewBuilder private var tint: some View {
        switch kind {
        case .store: LinearGradient(colors: [Color(hex: 0xFFB43C, alpha: 0.22), Color(hex: 0x3A2208, alpha: 0.35)], startPoint: .top, endPoint: .bottom)
        case .armory: LinearGradient(colors: [Color(hex: 0x0A2A5A, alpha: 0.45), Color(hex: 0x020814, alpha: 0.55)], startPoint: .top, endPoint: .bottom)
        case .season: LinearGradient(colors: [Color(hex: 0x0E5A2A, alpha: 0.55), Color(hex: 0x02140A, alpha: 0.7)], startPoint: .top, endPoint: .bottom)
        case .profile: LinearGradient(colors: [Color(hex: 0x3A0A6A, alpha: 0.3), Color(hex: 0x05070A, alpha: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .friends: LinearGradient(colors: [Color(hex: 0x0A4A4A, alpha: 0.5), Color(hex: 0x021414, alpha: 0.6)], startPoint: .top, endPoint: .bottom)
        case .home, .modes: Color.clear
        }
    }
    static func draw(_ kind: Ambience, _ ctx: GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        switch kind {
        case .store:
            for i in 0..<4 {
                let x = w * (0.15 + CGFloat(i) * 0.24)
                var p = Path(); p.move(to: CGPoint(x: x - 20, y: 0)); p.addLine(to: CGPoint(x: x + 20, y: 0))
                p.addLine(to: CGPoint(x: x + 90, y: h)); p.addLine(to: CGPoint(x: x - 60, y: h)); p.closeSubpath()
                ctx.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFD27A, alpha: 0.13), .clear]), startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x, y: h)))
            }
        case .armory:
            var x: CGFloat = 0
            while x < w { var p = Path(); p.move(to: CGPoint(x: x, y: h * 0.55)); p.addLine(to: CGPoint(x: w / 2 + (x - w / 2) * 2.2, y: h)); ctx.stroke(p, with: .color(Color(hex: 0x3F9EFF, alpha: 0.13)), lineWidth: 1); x += 44 }
            var y: CGFloat = h * 0.55
            var step: CGFloat = 6
            while y < h { var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y)); ctx.stroke(p, with: .color(Color(hex: 0x3F9EFF, alpha: 0.12)), lineWidth: 1); y += step; step *= 1.35 }
        case .season:
            for i in 0..<9 {
                let x = w * CGFloat(i) / 8
                let len = h * (0.18 + 0.2 * CGFloat((i * 37) % 5) / 5)
                var p = Path(); p.move(to: CGPoint(x: x, y: 0))
                p.addQuadCurve(to: CGPoint(x: x + 10, y: len), control: CGPoint(x: x - 18, y: len * 0.5))
                ctx.stroke(p, with: .color(Color(hex: 0x5BFF6A, alpha: 0.22)), lineWidth: 2)
                var k: CGFloat = 0.25
                while k < 1 {
                    let lx = x + (k < 0.5 ? -6 : 4), ly = len * k
                    ctx.fill(Path(ellipseIn: CGRect(x: lx, y: ly, width: 9, height: 5)), with: .color(Color(hex: 0x8CFF9A, alpha: 0.25)))
                    k += 0.22
                }
            }
        case .friends:
            let c = CGPoint(x: w * 0.78, y: h * 0.2)
            for i in 1...6 {
                let r = CGFloat(i) * 60
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: 0x45E6D6, alpha: 0.1)), lineWidth: 1.5)
            }
        case .profile:
            ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.1, y: -h * 0.4, width: w * 0.7, height: h * 0.9)),
                     with: .radialGradient(Gradient(colors: [Color(hex: 0xB77CFF, alpha: 0.16), .clear]), center: CGPoint(x: w * 0.25, y: h * 0.05), startRadius: 0, endRadius: w * 0.4))
        case .home, .modes:
            break
        }
    }
}

// MARK: - Home top tab bar (owner IMG_0347 layout idea: simple top tabs + currency chip + gear)

enum HomeTab: String, CaseIterable, Identifiable {
    case home, armory, store, season, profile, friends
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return T("HOME", "الرئيسية")
        case .armory: return T("ARMORY", "الأسلحة")
        case .store: return T("STORE", "المتجر")
        case .season: return T("SEASON", "الموسم")
        case .profile: return T("PROFILE", "الملف")
        case .friends: return T("FRIENDS", "الأصدقاء")
        }
    }
    var screen: Screen {
        switch self {
        case .home: return .home
        case .armory: return .armory
        case .store: return .store
        case .season: return .season
        case .profile: return .profile
        case .friends: return .lobby
        }
    }
}

struct TopTabBar: View {
    let current: HomeTab
    var badges: Set<HomeTab> = []
    let go: (HomeTab) -> Void
    var body: some View {
        HStack(spacing: 2) {
            // build 41 (owner IMG_0370): Season moved out of the tab bar into a card above PLAY
            ForEach(HomeTab.allCases.filter { $0 != .season }) { t in
                Button { Haptics.shared.tick(); go(t) } label: {
                    VStack(spacing: 3) {
                        // build 40 (16e snapshot: the dot sat on the letters): the dot sits after the label
                        HStack(spacing: 3) {
                            Text(t.title).font(Theme.label(12, .heavy)).tracking(L.isAR ? 0 : 0.8)
                                .foregroundStyle(t == current ? Theme.text : Theme.dim)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            if badges.contains(t) { Circle().fill(Theme.danger).frame(width: 6, height: 6).offset(y: -4) }
                        }
                        Capsule().fill(t == current ? Theme.amberHot : Color.clear).frame(height: 2.5)
                    }
                    .padding(.horizontal, 8).frame(minWidth: 56)
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("tab." + t.rawValue)
            }
        }
    }
}

/// Small secondary action under the Home chip (spin, leagues, ranks, items, missions).
struct QuickPill: View {
    let icon: String
    let title: String
    var badge = false
    let action: () -> Void
    var body: some View {
        Button { Haptics.shared.ui(); action() } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(Theme.label(11, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 9).frame(height: 28)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .overlay(Capsule().stroke(Theme.steel.opacity(0.3), lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                if badge { Circle().fill(Theme.danger).frame(width: 8, height: 8).offset(x: 1, y: -1) }
            }
        }
        .buttonStyle(PressScale())
    }
}

// MARK: - Crosshair themes (store visual + match)

struct Crosshair40: View {
    let kind: String
    let color: Color
    var size: CGFloat = 28
    var body: some View {
        Canvas { ctx, s in
            let c = CGPoint(x: s.width / 2, y: s.height / 2)
            let r = min(s.width, s.height) * 0.42
            let st = GraphicsContext.Shading.color(color)
            var p = Path()
            switch kind {
            case "dot":
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: st); return
            case "circle":
                p.addEllipse(in: CGRect(x: c.x - r * 0.7, y: c.y - r * 0.7, width: r * 1.4, height: r * 1.4))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 1.5, y: c.y - 1.5, width: 3, height: 3)), with: st)
            case "chevron":
                p.move(to: CGPoint(x: c.x - r * 0.6, y: c.y + r * 0.35)); p.addLine(to: c); p.addLine(to: CGPoint(x: c.x + r * 0.6, y: c.y + r * 0.35))
            case "triangle":
                p.move(to: CGPoint(x: c.x, y: c.y - r * 0.6)); p.addLine(to: CGPoint(x: c.x + r * 0.55, y: c.y + r * 0.4)); p.addLine(to: CGPoint(x: c.x - r * 0.55, y: c.y + r * 0.4)); p.closeSubpath()
            case "square":
                p.addRect(CGRect(x: c.x - r * 0.5, y: c.y - r * 0.5, width: r, height: r))
            case "star":
                for k in 0..<10 {
                    let a = CGFloat(k) * .pi / 5 - .pi / 2
                    let rr = k % 2 == 0 ? r * 0.7 : r * 0.3
                    let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                    if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                p.closeSubpath()
            case "brackets":
                let a = r * 0.6, l = r * 0.3
                p.move(to: CGPoint(x: c.x - a, y: c.y - a + l)); p.addLine(to: CGPoint(x: c.x - a, y: c.y - a)); p.addLine(to: CGPoint(x: c.x - a + l, y: c.y - a))
                p.move(to: CGPoint(x: c.x + a - l, y: c.y - a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y - a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y - a + l))
                p.move(to: CGPoint(x: c.x - a, y: c.y + a - l)); p.addLine(to: CGPoint(x: c.x - a, y: c.y + a)); p.addLine(to: CGPoint(x: c.x - a + l, y: c.y + a))
                p.move(to: CGPoint(x: c.x + a - l, y: c.y + a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y + a)); p.addLine(to: CGPoint(x: c.x + a, y: c.y + a - l))
            case "ishtar":
                for k in 0..<8 {
                    let a = CGFloat(k) * .pi / 4
                    p.move(to: CGPoint(x: c.x + cos(a) * r * 0.3, y: c.y + sin(a) * r * 0.3))
                    p.addLine(to: CGPoint(x: c.x + cos(a) * r * (k % 2 == 0 ? 0.9 : 0.6), y: c.y + sin(a) * r * (k % 2 == 0 ? 0.9 : 0.6)))
                }
            case "reticle":
                p.addEllipse(in: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.8, width: r * 1.6, height: r * 1.6))
                p.move(to: CGPoint(x: c.x - r, y: c.y)); p.addLine(to: CGPoint(x: c.x - r * 0.25, y: c.y))
                p.move(to: CGPoint(x: c.x + r * 0.25, y: c.y)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                p.move(to: CGPoint(x: c.x, y: c.y - r)); p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.25))
                p.move(to: CGPoint(x: c.x, y: c.y + r * 0.25)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
            default:
                p.move(to: CGPoint(x: c.x - r, y: c.y)); p.addLine(to: CGPoint(x: c.x - r * 0.3, y: c.y))
                p.move(to: CGPoint(x: c.x + r * 0.3, y: c.y)); p.addLine(to: CGPoint(x: c.x + r, y: c.y))
                p.move(to: CGPoint(x: c.x, y: c.y - r)); p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.3))
                p.move(to: CGPoint(x: c.x, y: c.y + r * 0.3)); p.addLine(to: CGPoint(x: c.x, y: c.y + r))
            }
            ctx.stroke(p, with: .color(.black.opacity(0.6)), lineWidth: 3.5)
            ctx.stroke(p, with: st, lineWidth: 1.8)
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

// MARK: - Achievement medal (each one its own emblem)

struct MedalView: View {
    let a: Achievement40
    var done = true
    var size: CGFloat = 46
    var body: some View {
        let seed = a.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 4
        ZStack {
            Group {
                switch seed {
                case 0: Circle().fill(RadialGradient(colors: [a.color.opacity(0.9), a.color.opacity(0.25)], center: .top, startRadius: 0, endRadius: size * 0.6))
                case 1: Hex(cut: size * 0.28).fill(RadialGradient(colors: [a.color.opacity(0.9), a.color.opacity(0.25)], center: .top, startRadius: 0, endRadius: size * 0.6))
                case 2: Image(systemName: "shield.fill").resizable().scaledToFit().foregroundStyle(LinearGradient(colors: [a.color, a.color.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                default: Image(systemName: "seal.fill").resizable().scaledToFit().foregroundStyle(LinearGradient(colors: [a.color, a.color.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                }
            }
            .frame(width: size, height: size)
            Image(systemName: a.symbol).font(.system(size: size * 0.38, weight: .heavy)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 2)
        }
        .saturation(done ? 1 : 0)
        .opacity(done ? 1 : 0.45)
        .frame(width: size, height: size)
    }
}
