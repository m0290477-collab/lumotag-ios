import LinkPresentation
import SwiftUI
import UIKit

extension Notification.Name {
    /// Build 41: back to the Store tab the player was on before buying Sparks.
    static let returnStoreTab = Notification.Name("babylon.returnStoreTab")
}

// MARK: - Home Season card (owner IMG_0370: out of the tab bar, above PLAY)

struct SeasonCard41: View {
    let profile: Profile
    let open: () -> Void
    var body: some View {
        let p = profile
        let th = Season39.theme()
        let lv = Season39.level(p.x.seasonXP)
        let into = p.x.seasonXP % Season39.xpPerLevel
        let next = min(Season39.levels, lv + 1)
        let reward = Season39.free(next)
        let unclaimed = (1...max(1, lv)).contains { l in l <= lv && !p.x.seasonFree.contains(l) } && lv > 0
        Button { Haptics.shared.ui(); open() } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.45))
                    SeasonRewardArt(reward: reward).scaleEffect(0.55)
                }
                .frame(width: 38, height: 38)
                .overlay(alignment: .topTrailing) { if unclaimed { Circle().fill(Theme.danger).frame(width: 9, height: 9).offset(x: 3, y: -3) } }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: th.symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(th.c2)
                        Text(th.name).font(Theme.label(10, .heavy)).foregroundStyle(th.c2).lineLimit(1).minimumScaleFactor(0.45).fixedSize(horizontal: false, vertical: true)   // b44: full season name fits
                    }
                    HStack(spacing: 4) {
                        Text(T("PASS ", "التذكرة ") + "\(lv)/\(Season39.levels)").font(Theme.label(11, .heavy)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                        if p.x.seasonPremium { Image(systemName: "crown.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.amberHot) }
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(LinearGradient(colors: [th.c2, Color(hex: 0x5BFF6A)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(3, 120 * CGFloat(into) / CGFloat(Season39.xpPerLevel)))
                    }
                    .frame(width: 120, height: 4)
                    .environment(\.layoutDirection, .leftToRight)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(width: 214)
            .background(Plate(cut: 8).fill(LinearGradient(colors: [th.c1.opacity(0.85), Color.black.opacity(0.7)], startPoint: .leading, endPoint: .trailing)))
            .overlay(Plate(cut: 8).stroke(th.c2.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(PressScale())
        .accessibilityIdentifier("home.season")
    }
}

// MARK: - Not enough Sparks / shards (owner item 14)

struct ShortfallSheet41: View {
    let shortfall: Shortfall41
    let getSparks: () -> Void
    let openCrates: () -> Void
    let close: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: close)
            GlassPanel(tint: Theme.amber) {
                VStack(spacing: 10) {
                    if shortfall.currency == .sparks {
                        CrystalIcon(size: 44)
                        Text(T("Not enough Sparks", "ما عندك شرارات كافية")).font(Theme.title(24)).foregroundStyle(Theme.text)
                        Text(T("You need \(shortfall.need.grouped) more.", "تحتاج \(shortfall.need.grouped) زيادة.")).font(Theme.label(15, .semibold)).foregroundStyle(Theme.amberHot)
                        Text(T("Sparks come from every match, daily missions, the season pass and Sparks packs.", "الشرارات تجي من كل جولة والمهمات اليومية وتذكرة الموسم وحزم الشرارات."))
                            .font(Theme.label(12)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).frame(maxWidth: 380)
                        HStack(spacing: 10) {
                            GlassButton(title: T("Not now", "مو هسه"), tint: Theme.steel, height: 44, action: close).frame(width: 140)
                            AmberButton(title: T("GET SPARKS", "احصل على شرارات"), height: 44, minWidth: 210, action: getSparks)
                                .accessibilityIdentifier("short.get")
                        }
                    } else {
                        Image(systemName: "seal.fill").font(.system(size: 40, weight: .bold)).foregroundStyle(Theme.teal)
                        Text(T("Not enough shards", "ما عندك شظايا كافية")).font(Theme.title(24)).foregroundStyle(Theme.text)
                        Text(T("You need \(shortfall.need.grouped) more.", "تحتاج \(shortfall.need.grouped) زيادة.")).font(Theme.label(15, .semibold)).foregroundStyle(Theme.teal)
                        VStack(alignment: .leading, spacing: 4) {
                            Label(T("Duplicates from crates and spins", "المكررات من الصناديق واللفات"), systemImage: "shippingbox.fill")
                            Label(T("Weapon mastery levels", "مستويات إتقان الأسلحة"), systemImage: "medal.fill")
                            Label(T("Season pass levels", "مستويات تذكرة الموسم"), systemImage: "flag.checkered")
                        }
                        .font(Theme.label(12, .semibold)).foregroundStyle(Theme.text)
                        HStack(spacing: 10) {
                            GlassButton(title: T("Close", "سكّر"), tint: Theme.steel, height: 44, action: close).frame(width: 140)
                            AmberButton(title: T("CRATES", "الصناديق"), height: 44, minWidth: 180, action: openCrates)
                        }
                    }
                }
                .padding(6)
            }
        }
        .accessibilityIdentifier("shortfall")
    }
}

// MARK: - Profile header: banner + name card as one piece (owner IMG_0366: empty banner bar)

struct ProfileHeader41: View {
    let profile: Profile
    var body: some View {
        let p = profile
        let banner = Cosmetics.item(p.wearing(.banner) ?? "banner.default")
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let b = banner { BannerArt(item: b) } else { Color(hex: 0x143A52) }
                if banner.map({ Cosmetics.isDefault($0.id) }) ?? true { SkylineArt41().opacity(0.9) }
                HStack(spacing: 6) {
                    Wordmark(size: 14, flare: false)
                    if let t = p.wearing(.title).flatMap({ Cosmetics.item($0) }), !Cosmetics.isDefault(t.id) {
                        Text(t.name).font(Theme.label(11, .heavy)).foregroundStyle(t.color).lineLimit(1)
                            .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                    Spacer()
                    if let v = p.wearing(.victory).flatMap({ Cosmetics.item($0) }) {
                        Image(systemName: v.symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(v.color)
                            .padding(5).background(Circle().fill(Color.black.opacity(0.5)))
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
            }
            .frame(height: 44)
            .clipped()
            PlayerCard(profile: p, framed: false).frame(height: 112)
        }
        .clipShape(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true))
        .overlay(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true).stroke(p.band.color.opacity(0.8), lineWidth: 1.5))
        .accessibilityIdentifier("profile.header")
    }
}

/// The default banner: a Babylon skyline (ziggurat, gate towers) with laser lines, drawn.
struct SkylineArt41: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            var sky = Path()
            sky.move(to: CGPoint(x: 0, y: h))
            let steps: [(CGFloat, CGFloat)] = [(0, 0.78), (0.06, 0.78), (0.06, 0.55), (0.1, 0.55), (0.1, 0.78), (0.52, 0.78), (0.52, 0.66), (0.56, 0.66), (0.56, 0.5), (0.6, 0.5),
                                               (0.6, 0.34), (0.66, 0.34), (0.66, 0.5), (0.7, 0.5), (0.7, 0.66), (0.74, 0.66), (0.74, 0.78), (0.86, 0.78), (0.86, 0.48),
                                               (0.9, 0.48), (0.9, 0.78), (1, 0.78)]
            for (x, y) in steps { sky.addLine(to: CGPoint(x: x * w, y: y * h)) }
            sky.addLine(to: CGPoint(x: w, y: h))
            sky.closeSubpath()
            ctx.fill(sky, with: .color(Color.black.opacity(0.55)))
            for i in 0..<3 {
                var p = Path()
                let y = h * (0.2 + CGFloat(i) * 0.14)
                p.move(to: CGPoint(x: w * 0.12, y: y))
                p.addLine(to: CGPoint(x: w * 0.98, y: y - h * 0.08))
                ctx.stroke(p, with: .color(Color(hex: i == 1 ? 0xFFB43C : 0x45E6D6).opacity(0.5)), lineWidth: 1.2)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Share card (owner IMG_0367): a full 1200 x 630 picture, nicely framed, with share-sheet title and icon

struct ShareCard41: View {
    let profile: Profile
    static let size = CGSize(width: 1200, height: 630)
    var body: some View {
        let p = profile
        let banner = Cosmetics.item(p.wearing(.banner) ?? "banner.default")
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A222A), Color(hex: 0x05070A)], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let b = banner { BannerArt(item: b).opacity(0.55) }
            SkylineArt41().opacity(0.5)
            LinearGradient(colors: [.clear, Color.black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
            HStack(spacing: 40) {
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(hex: Suits41.spec(p.wearing(.suit)).glow).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 220))
                    SuitFigure(spec: Suits41.spec(p.wearing(.suit)), weapon: p.equippedWeapon.id, skin: p.equippedSkin)
                        .frame(width: 300, height: 470)
                }
                .frame(width: 340, height: 520)
                VStack(alignment: .leading, spacing: 14) {
                    Wordmark(size: 44, flare: false)
                    HStack(spacing: 18) {
                        AvatarView(profile: p, size: 96)
                            .overlay(Circle().stroke(p.band.gradient, lineWidth: 5))
                        VStack(alignment: .leading, spacing: 6) {
                            NameText(name: p.name, colorID: p.wearing(.namecolor), size: 56)
                            HStack(spacing: 10) {
                                Text(T("LEVEL ", "المستوى ") + "\(p.level)").font(Theme.title(26)).foregroundStyle(p.band.color)
                                Text(p.band.name).font(Theme.label(22, .heavy)).foregroundStyle(p.band.color.opacity(0.85))
                                LeagueCrest(tier: p.leagueTier, size: 28)
                                Text(League.tierName(p.leagueTier)).font(Theme.label(22, .heavy)).foregroundStyle(League.color(p.leagueTier))
                            }
                            .lineLimit(1)
                        }
                    }
                    HStack(spacing: 18) {
                        stat(T("Drones", "درونات"), p.kills.compact)
                        stat(T("Matches", "جولات"), p.matches.compact)
                        stat(T("Best wave", "أعلى موجة"), "\(p.bestWave)")
                        stat(T("Badges", "أوسمة"), "\(Achievements40.unlocked(p).count)/\(Achievements40.all.count)")
                    }
                    HStack(spacing: 10) {
                        ForEach(p.x40.pins.compactMap { Achievements40.item($0) }) { a in MedalView(a: a, size: 44) }
                        Spacer()
                        Text("ID " + p.x.playerID).font(Theme.number(20)).foregroundStyle(Theme.dim)
                    }
                    Text("Babylon AR · " + T("laser battles in your room and in space", "معارك ليزر بغرفتك وبالفضاء")).font(Theme.label(20, .semibold)).foregroundStyle(Theme.amberHot)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 50)
            RoundedRectangle(cornerRadius: 28).stroke(p.band.gradient, lineWidth: 6).padding(14)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 36))
        .environment(\.layoutDirection, L.layout)
        .preferredColorScheme(.dark)
    }
    private func stat(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(a).font(Theme.label(18, .semibold)).foregroundStyle(Theme.dim)
            Text(b).font(Theme.number(36)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
    }

    @MainActor static func render(_ p: Profile) -> UIImage? {
        let r = ImageRenderer(content: ShareCard41(profile: p))
        r.scale = 1
        r.proposedSize = ProposedViewSize(size)
        return r.uiImage
    }
}

/// The share sheet item: the card as a PNG file plus link metadata (title, app icon, the card as preview).
final class ShareItem41: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String
    let url: URL?
    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("Babylon-Profile.png")
        if let d = image.pngData(), (try? d.write(to: u)) != nil { url = u } else { url = nil }
        super.init()
    }
    func activityViewControllerPlaceholderItem(_ c: UIActivityViewController) -> Any { image }
    func activityViewController(_ c: UIActivityViewController, itemForActivityType t: UIActivity.ActivityType?) -> Any? { url ?? image }
    func activityViewController(_ c: UIActivityViewController, subjectForActivityType t: UIActivity.ActivityType?) -> String { title }
    func activityViewControllerLinkMetadata(_ c: UIActivityViewController) -> LPLinkMetadata? {
        let m = LPLinkMetadata()
        m.title = title
        m.imageProvider = NSItemProvider(object: image)
        if let icon = UIImage(named: "AppIcon") ?? Bundle.main.icon { m.iconProvider = NSItemProvider(object: icon) }
        return m
    }

    @MainActor static func present(_ p: Profile) {
        guard let img = ShareCard41.render(p) else { return }
        let item = ShareItem41(image: img, title: p.name + " · Babylon AR")
        let vc = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        var top = root
        while let next = top.presentedViewController { top = next }
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.maxX - 120, y: 40, width: 1, height: 1)
        }
        top.present(vc, animated: true)
    }
}

extension Bundle {
    /// The app icon from the Info.plist (share sheet icon).
    var icon: UIImage? {
        guard let icons = infoDictionary?["CFBundleIcons"] as? [String: Any], let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let files = primary["CFBundleIconFiles"] as? [String], let last = files.last else { return nil }
        return UIImage(named: last)
    }
}

// MARK: - Per-mode chart (owner IMG_0365: one giant flat bar)

struct ModeChart41: View {
    let profile: Profile
    @State private var mode: GameMode?
    var body: some View {
        let p = profile
        let played = GameMode.allCases.filter { (p.x40.modePlays[$0.rawValue] ?? 0) > 0 || p.bests[$0.rawValue] != nil }
        let list = played.isEmpty ? [GameMode.waves, .timeAttack, .astro] : played
        let m = mode.flatMap { list.contains($0) ? $0 : nil } ?? list[0]
        let history: [Int] = Array(p.history.filter { $0.mode == m.rawValue }.map { $0.score }.reversed())
        let scores: [Int] = (p.x40.modeScores[m.rawValue] ?? []).isEmpty ? history : (p.x40.modeScores[m.rawValue] ?? [])
        let plays = max(p.x40.modePlays[m.rawValue] ?? 0, scores.count)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(T("PER MODE", "حسب الطور")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.teal).fixedSize()
                Spacer()
                Text(T("Plays ", "لعبات ") + "\(plays)").font(Theme.label(10)).foregroundStyle(Theme.dim).fixedSize()
                Text(T("Best ", "الأفضل ") + (p.bests[m.rawValue].map { m.lowerIsBetter ? Clock.text(Double($0) / 100) : $0.compact } ?? "–"))
                    .font(Theme.number(11)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
            }
            .padding(.top, 2)
            // chips wrap onto lines (nothing cut at the edge)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 5)], alignment: .leading, spacing: 5) {
                ForEach(list) { x in
                    Button { Haptics.shared.tick(); mode = x } label: {
                        Text(x.title).font(Theme.label(9.5, .bold)).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(m == x ? Color.black : Theme.text)
                            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 22)
                            .background(Capsule().fill(m == x ? x.tint : Color.black.opacity(0.5)))
                    }
                    .accessibilityIdentifier("modeChart.chip." + x.rawValue)
                }
            }
            if scores.isEmpty {
                Text(T("Play this mode to see your scores over time here.", "العب هالطور حتى تشوف نتايجك مع الوقت هنا.")).font(Theme.label(11)).foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else if scores.count == 1 {
                HStack(spacing: 10) {
                    statBox(T("Only run", "الجولة الوحيدة"), scores[0].compact, m.tint)
                    statBox(T("Best", "الأفضل"), (p.bests[m.rawValue] ?? scores[0]).compact, Theme.amberHot)
                    Text(T("Play again to draw your trend line.", "العب مرة ثانية حتى ينرسم خط تقدمك."))
                        .font(Theme.label(10.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 60)
            } else {
                LineChart41(values: scores, tint: m.tint).frame(height: 96)
                let avg = scores.reduce(0, +) / max(1, scores.count)
                HStack(spacing: 10) {
                    statBox(T("Last", "الأخيرة"), (scores.last ?? 0).compact, m.tint)
                    statBox(T("Average", "المعدل"), avg.compact, Theme.text)
                    statBox(T("Best run", "أفضل جولة"), (scores.max() ?? 0).compact, Theme.amberHot)
                    statBox(T("Trend", "الاتجاه"), trend(scores), trendColor(scores))
                }
            }
            // compact comparison of the modes played (best score, scaled)
            if played.count >= 2 {
                let bests = played.compactMap { x -> (GameMode, Int)? in
                    guard !x.lowerIsBetter, let b = p.bests[x.rawValue] ?? p.x40.modeScores[x.rawValue]?.max() else { return nil }
                    return (x, b)
                }.sorted { $0.1 > $1.1 }.prefix(5)
                let top = max(1, bests.first?.1 ?? 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("BEST BY MODE", "الأفضل بكل طور")).font(Theme.label(9.5, .heavy)).foregroundStyle(Theme.dim)
                    ForEach(Array(bests), id: \.0) { x, b in
                        HStack(spacing: 6) {
                            Text(x.title).font(Theme.label(9.5, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6).frame(width: 104, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(x.tint.opacity(0.85)).frame(width: max(4, g.size.width * CGFloat(b) / CGFloat(top)))
                            }
                            .frame(height: 6)
                            Text(b.compact).font(Theme.number(9.5)).foregroundStyle(Theme.dim).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("modeChart")
    }

    private func statBox(_ a: String, _ b: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(Theme.label(9, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            Text(b).font(Theme.number(14)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(Plate(cut: 5).fill(Color.white.opacity(0.05)))
    }
    private func trend(_ s: [Int]) -> String {
        guard s.count >= 2 else { return "–" }
        let half = s.count / 2
        let a = s.prefix(half).reduce(0, +) / max(1, half), b = s.suffix(s.count - half).reduce(0, +) / max(1, s.count - half)
        if a == 0 { return b > 0 ? "▲" : "–" }
        let pct = (b - a) * 100 / a
        return pct >= 0 ? "▲ \(pct)%" : "▼ \(-pct)%"
    }
    private func trendColor(_ s: [Int]) -> Color { trend(s).hasPrefix("▼") ? Theme.danger : Color(hex: 0x5BFF6A) }
}

/// Score line over the last runs: grid, average line, best point, axis labels.
struct LineChart41: View {
    let values: [Int]
    let tint: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 34, h = g.size.height - 14
            let lo = Double(max(0, (values.min() ?? 0) - ((values.max() ?? 0) - (values.min() ?? 0)) / 6))
            let hi = Double(max((values.max() ?? 1), Int(lo) + 1))
            let pts: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(x: 34 + w * CGFloat(i) / CGFloat(max(1, values.count - 1)), y: h - h * CGFloat((Double(v) - lo) / (hi - lo)))
            }
            let avg = Double(values.reduce(0, +)) / Double(values.count)
            let ay = h - h * CGFloat((avg - lo) / (hi - lo))
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    Path { p in let y = h * CGFloat(i) / 2; p.move(to: CGPoint(x: 34, y: y)); p.addLine(to: CGPoint(x: 34 + w, y: y)) }
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                }
                Text(Int(hi).compact).font(Theme.number(8)).foregroundStyle(Theme.dim).frame(width: 30, alignment: .trailing).offset(y: -5)
                Text(Int(lo).compact).font(Theme.number(8)).foregroundStyle(Theme.dim).frame(width: 30, alignment: .trailing).offset(y: h - 5)
                Path { p in p.move(to: CGPoint(x: 34, y: ay)); p.addLine(to: CGPoint(x: 34 + w, y: ay)) }
                    .stroke(Theme.text.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: CGPoint(x: f.x, y: h)); p.addLine(to: f)
                    for q in pts.dropFirst() { p.addLine(to: q) }
                    p.addLine(to: CGPoint(x: pts.last?.x ?? f.x, y: h)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f)
                    for q in pts.dropFirst() { p.addLine(to: q) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
                ForEach(Array(pts.enumerated()), id: \.offset) { i, q in
                    let best = values[i] == values.max()
                    Circle().fill(best ? Theme.amberHot : tint).frame(width: best ? 8 : 5, height: best ? 8 : 5).position(q)
                }
                HStack {
                    Text(T("oldest", "الأقدم")).font(Theme.label(8)).foregroundStyle(Theme.dim)
                    Spacer()
                    Text(T("latest", "الأحدث")).font(Theme.label(8)).foregroundStyle(Theme.dim)
                }
                .frame(width: w).offset(x: 34, y: h + 2)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Mode intro card (owner item 10): twist + the enemies of this mode

struct ModeIntro41: View {
    let mode: GameMode
    var body: some View {
        VStack(alignment: .center, spacing: 6) {
            Text(Foes41.twist(mode)).font(Theme.label(12, .semibold)).foregroundStyle(Color(hex: Foes41.mood(mode)))
                .multilineTextAlignment(.center).frame(maxWidth: 520).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(Foes41.roster(mode), id: \.self) { f in FoeChip(foe: f) }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .accessibilityIdentifier("modeIntro")
    }
}

// MARK: - Premium spin (owner IMG_0368)

/// Slowly turning glow ring behind the premium wheel (still in snapshots / battery saver).
struct WheelGlow41: View {
    @ObservedObject private var q = Quality.shared
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: q.tier == .saver || SnapshotEnv.active)) { tl in
            let a = (tl.date.timeIntervalSinceReferenceDate * 25).truncatingRemainder(dividingBy: 360)
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.amberHot.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 240))
                Circle().stroke(AngularGradient(colors: [Theme.amberHot, .clear, Color(hex: 0xFF6FCF), .clear, Theme.amberHot], center: .center, angle: .degrees(a)), lineWidth: 5)
                    .blur(radius: 2)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Odds in a small box: the three most likely rows and the rarest, with a button for the full table.
struct OddsCompact41: View {
    let rows: [(String, Color, Double)]
    @State private var all = false
    var body: some View {
        let total = rows.reduce(0) { $0 + $1.2 }
        let shown = all ? Array(rows.indices) : Array(rows.indices.prefix(3)) + (rows.count > 3 ? [rows.count - 1] : [])
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(T("ODDS", "الاحتمالات")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                Spacer()
                Button { withAnimation(.easeOut(duration: 0.2)) { all.toggle() } } label: {
                    Text(all ? T("Less", "أقل") : T("All odds", "كل الاحتمالات")).font(Theme.label(10, .bold)).foregroundStyle(Theme.teal)
                }
                .accessibilityIdentifier("odds.all")
            }
            ForEach(shown, id: \.self) { i in
                HStack(spacing: 6) {
                    Circle().fill(rows[i].1).frame(width: 6, height: 6)
                    Text(rows[i].0).font(Theme.label(10.5, .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer()
                    Text(OddsTable.pct(rows[i].2, total: total)).font(Theme.number(10.5)).foregroundStyle(rows[i].1)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: 240)
        .background(Plate(cut: 6).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("odds")
    }
}

// MARK: - Profile Cards tab (owner IMG_0369: "heavy here")

/// A still, cheap preview of a name card (no live player card, no animation); drawn once into a bitmap.
struct CardThumb41: View {
    let item: Cosmetic
    let profile: Profile
    var body: some View {
        ZStack(alignment: .leading) {
            ProfileCardArt(item: item, animate: false)
            LinearGradient(colors: [Color.black.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
            HStack(spacing: 8) {
                Circle().fill(Color.black.opacity(0.45)).frame(width: 34, height: 34)
                    .overlay(Image(systemName: "bolt.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.teal))
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.name).font(Theme.title(13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text(profile.band.name).font(Theme.label(9, .heavy)).foregroundStyle(profile.band.color).lineLimit(1)
                }
            }
            .padding(.leading, 8)
        }
        .drawingGroup()
    }
}

struct ProfileCardsTab41: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var picked: String?
    var body: some View {
        let p = store.profile
        let cards = Cosmetics.list(.card).filter { !Cosmetics.isDefault($0.id) && !p.ownsCos($0.id) }.sorted { $0.rarity > $1.rarity }
        let sel = cards.first { $0.id == picked } ?? cards.first
        VStack(alignment: .leading, spacing: 8) {
            Text(T("PROFILE CARDS · shown on your profile and to friends", "بطاقات الحساب · تنعرض بملفك وللأصدقاء")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
            if let c = sel {
                // the one live (animated) preview: the card you picked on your own player card
                HStack(alignment: .center, spacing: 12) {
                    PlayerCard(profile: p, override: c).frame(height: 112).frame(maxWidth: 380).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(c.name).font(Theme.title(16)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        RarityTag(r: c.rarity)
                        if c.price > 0 {
                            PriceButton(title: T("BUY", "اشترِ"), price: c.price, afford: p.sparks >= c.price) { buy(c, p) }
                                .scaleEffect(0.85, anchor: .leading)
                                .accessibilityIdentifier("store.card.buy")
                        } else {
                            Text(T("From crates or the Shard shop", "من الصناديق أو متجر الشظايا")).font(Theme.label(10, .bold)).foregroundStyle(Theme.dim)
                        }
                    }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(cards) { c in
                    VStack(alignment: .leading, spacing: 3) {
                        CardThumb41(item: c, profile: p).frame(height: 54).clipShape(RoundedRectangle(cornerRadius: 5))
                        HStack(spacing: 4) {
                            Text(c.name).font(Theme.label(10, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            if c.price > 0 { PriceTag(price: c.price, size: 10) } else { Text(T("Crates", "صناديق")).font(Theme.label(9, .bold)).foregroundStyle(Theme.dim) }
                        }
                    }
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.4)))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(sel?.id == c.id ? Theme.amberHot : c.rarity.color.opacity(0.45), lineWidth: sel?.id == c.id ? 2 : 1))
                    .contentShape(Rectangle())
                    .onTapGesture { Haptics.shared.tick(); store.noteLooked(c.id); picked = c.id }
                    .accessibilityIdentifier("store.card." + c.id)
                }
            }
        }
    }

    private func buy(_ c: Cosmetic, _ p: Profile) {
        if p.level < c.unlockLevel { app.say(T("Reach level \(c.unlockLevel) to buy this.", "وصل المستوى \(c.unlockLevel) حتى تشتريه.")); return }
        if store.buyCosmetic(c.id, price: c.price) { Haptics.shared.reward(); store.wear(c.id); app.say(c.name); picked = nil }
        else { app.needSparks(c.price, have: store.profile.sparks) }
    }
}

// MARK: - iPad menus (build 41 fix: menus looked tiny on iPad)

/// Lays the menus out at an iPhone-like size and scales them up on big screens (iPad), so text and buttons are
/// not lost in the space. Only switched on for iPad menus (RootView; the snapshot sheets for the iPad size); matches
/// (Camera / Galaxy Play) never use it. Small iPad windows (height under 600 pt) keep the factor at 1.
struct PadMenuScale: ViewModifier {
    var on = true
    static func factor(_ s: CGSize) -> CGFloat {
        guard s.height >= 600, s.width >= 600 else { return 1 }
        return max(1, min(s.width / 900, s.height / 600, 1.5))
    }
    @ViewBuilder func body(content: Content) -> some View {
        if on {
            GeometryReader { g in
                let k = Self.factor(g.size)
                content
                    .frame(width: g.size.width / k, height: g.size.height / k)
                    .scaleEffect(k)
                    .frame(width: g.size.width, height: g.size.height)
            }
            .ignoresSafeArea()
        } else {
            content
        }
    }
}

extension View {
    func padMenuScale(_ on: Bool = true) -> some View { modifier(PadMenuScale(on: on)) }
}
