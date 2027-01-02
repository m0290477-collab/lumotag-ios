import SwiftUI
import UIKit

// MARK: - Build 46 creative signatures (original Babylonian designs, fictional energy gear only)
//
// 1. Cylinder-Seal share card: the result of a run pressed into clay like a rolling cylinder seal: the player's name
//    in the game's own wedge script (an invented alphabet of wedge clusters, not real cuneiform), score, mode, weapon,
//    a repeating frieze of lions and rosettes drawn in code, and the "Babylon AR" mark. One tap to the share sheet.
// 2. Cuneiform Codex: a clay-tablet lore entry for every weapon (opened by mastery) and every enemy type (opened by
//    drones destroyed), written for this game, revealed with a stylus-writing animation. Collection value instead of
//    the old mastery Sparks.

// MARK: wedge script

/// One wedge (a triangle head with a thin tail), pointing along `angle`.
struct Wedge46: Shape {
    var angle: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY)
        let len = min(r.width, r.height) * 0.5
        let a = angle * .pi / 180
        let dir = CGPoint(x: cos(a), y: sin(a))
        let nrm = CGPoint(x: -dir.y, y: dir.x)
        // a stylus wedge: a wide triangular head tapering to a long sharp tail
        let head = CGPoint(x: c.x - dir.x * len, y: c.y - dir.y * len)
        let tip = CGPoint(x: c.x + dir.x * len, y: c.y + dir.y * len)
        let w = len * 0.55
        let neck = CGPoint(x: head.x + dir.x * len * 0.6, y: head.y + dir.y * len * 0.6)
        p.move(to: CGPoint(x: head.x + nrm.x * w, y: head.y + nrm.y * w))
        p.addLine(to: CGPoint(x: head.x - nrm.x * w, y: head.y - nrm.y * w))
        p.addLine(to: CGPoint(x: neck.x - nrm.x * w * 0.18, y: neck.y - nrm.y * w * 0.18))
        p.addLine(to: tip)
        p.addLine(to: CGPoint(x: neck.x + nrm.x * w * 0.18, y: neck.y + nrm.y * w * 0.18))
        p.closeSubpath()
        return p
    }
}

enum WedgeScript46 {
    /// The wedge cluster of one character (deterministic: the same letter always looks the same).
    static func glyph(_ ch: Character) -> [(x: Double, y: Double, angle: Double)] {
        let v = ch.unicodeScalars.reduce(UInt32(7)) { $0 &* 31 &+ $1.value }
        let n = 2 + Int(v % 3)
        let angles: [Double] = [0, 90, 45, -45, 180]
        return (0..<n).map { i in
            let k = (v >> UInt32(3 * i)) & 7
            return (x: Double(i % 2) * 0.45 + 0.1, y: Double(i / 2) * 0.42 + 0.1, angle: angles[Int(k % 5)])
        }
    }
}

struct WedgeText46: View {
    let text: String
    var size: CGFloat = 40
    var color: Color = Color(hex: 0x3A2414)
    var body: some View {
        HStack(spacing: size * 0.18) {
            ForEach(Array(text.uppercased().prefix(16).enumerated()), id: \.offset) { _, ch in
                if ch == " " { Color.clear.frame(width: size * 0.4, height: size) } else {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(WedgeScript46.glyph(ch).enumerated()), id: \.offset) { _, w in
                            Wedge46(angle: w.angle).fill(color)
                                .frame(width: size * 0.5, height: size * 0.5)
                                .offset(x: size * w.x, y: size * w.y)
                        }
                    }
                    .frame(width: size, height: size, alignment: .topLeading)
                }
            }
        }
    }
}

/// A frieze band: striding lions and rosettes, pressed into the clay.
struct Frieze46: View {
    var height: CGFloat = 70
    var body: some View {
        Canvas { ctx, size in
            Frieze46.draw(&ctx, size: size, height: height)
        }
        .frame(height: height)
    }

    private static func draw(_ ctx: inout GraphicsContext, size: CGSize, height: CGFloat) {
        let clay: Color = Color(hex: 0x5A3A22)
        let step: CGFloat = height * 1.6
        var x: CGFloat = 0
        var i: Int = 0
        while x < size.width + step {
            if i % 2 == 0 {
                rosette(&ctx, x: x, step: step, size: size, height: height, clay: clay)
            } else {
                lion(&ctx, x: x, step: step, size: size, clay: clay)
            }
            x += step
            i += 1
        }
    }

    /// rosette: eight petals around a dot
    private static func rosette(_ ctx: inout GraphicsContext, x: CGFloat, step: CGFloat, size: CGSize, height: CGFloat, clay: Color) {
        let cx: CGFloat = x + step / 2
        let cy: CGFloat = size.height / 2
        let r: CGFloat = height * 0.22
        let pr: CGFloat = height * 0.09
        for k in 0..<8 {
            let a: CGFloat = CGFloat(k) * CGFloat.pi / 4
            let px: CGFloat = cx + cos(a) * r
            let py: CGFloat = cy + sin(a) * r
            let rect = CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(clay))
        }
        let cr: CGFloat = height * 0.1
        ctx.fill(Path(ellipseIn: CGRect(x: cx - cr, y: cy - cr, width: cr * 2, height: cr * 2)), with: .color(clay))
    }

    /// a striding lion in simple strokes (our own silhouette): body, full mane, legs, curled tail
    private static func lion(_ ctx: inout GraphicsContext, x: CGFloat, step: CGFloat, size: CGSize, clay: Color) {
        var p = Path()
        let b = CGRect(x: x + step * 0.12, y: size.height * 0.3, width: step * 0.76, height: size.height * 0.34)
        let bh: CGFloat = b.height
        p.addRoundedRect(in: b, cornerSize: CGSize(width: bh * 0.4, height: bh * 0.4))
        let hx: CGFloat = b.maxX + bh * 0.05
        let hy: CGFloat = b.minY - bh * 0.05
        let ring: CGFloat = bh * 0.55
        let tuft: CGFloat = bh * 0.2
        for k in 0..<10 {
            let a: CGFloat = CGFloat(k) * CGFloat.pi / 5
            let tx: CGFloat = hx + cos(a) * ring - tuft
            let ty: CGFloat = hy + sin(a) * ring - tuft
            p.addEllipse(in: CGRect(x: tx, y: ty, width: tuft * 2, height: tuft * 2))
        }
        let head: CGFloat = bh * 0.45
        p.addEllipse(in: CGRect(x: hx - head, y: hy - head, width: head * 2, height: head * 2))
        let legW: CGFloat = b.width * 0.07
        let legH: CGFloat = size.height * 0.26
        for k in 0..<4 {
            let lx: CGFloat = b.minX + b.width * (0.12 + 0.25 * CGFloat(k))
            p.addRect(CGRect(x: lx, y: b.maxY - 2, width: legW, height: legH))
        }
        p.move(to: CGPoint(x: b.minX, y: b.minY + 4))
        let tail = CGPoint(x: b.minX - step * 0.1, y: b.minY - bh * 0.5)
        let ctl = CGPoint(x: b.minX - step * 0.12, y: b.minY + 6)
        p.addQuadCurve(to: tail, control: ctl)
        ctx.stroke(p, with: .color(clay), lineWidth: 3)
        ctx.fill(p, with: .color(clay.opacity(0.55)))
    }

}

// MARK: Cylinder-Seal share card

struct SealCard46: View {
    let result: MatchResult
    let profile: Profile
    static let size = CGSize(width: 1200, height: 630)
    var body: some View {
        let clay = LinearGradient(colors: [Color(hex: 0xD9A877), Color(hex: 0xB9834F), Color(hex: 0xC99361)], startPoint: .top, endPoint: .bottom)
        let ink = Color(hex: 0x3A2414)
        ZStack {
            Color(hex: 0x120B06)
            // the rolled impression: a clay band with shaded top / bottom like a cylinder's edge
            RoundedRectangle(cornerRadius: 30).fill(clay).padding(.vertical, 40).padding(.horizontal, 24)
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom).frame(height: 60)
                Spacer()
                LinearGradient(colors: [.clear, Color.black.opacity(0.35)], startPoint: .top, endPoint: .bottom).frame(height: 60)
            }
            .padding(.vertical, 40).padding(.horizontal, 24)
            VStack(spacing: 16) {
                Frieze46(height: 64).padding(.horizontal, 40)
                Rectangle().fill(ink.opacity(0.6)).frame(height: 3).padding(.horizontal, 60)
                WedgeText46(text: profile.name, size: 54, color: ink)
                Text(profile.name).font(.system(size: 30, weight: .heavy, design: .serif)).foregroundStyle(ink.opacity(0.85))
                HStack(spacing: 20) {
                    cell(T("SCORE", "النتيجة"), result.score.grouped)
                    cell(T("MODE", "الطور"), result.mode.title.uppercased())
                    cell(T("DRONES", "درونات"), "\(result.kills)")
                    cell(T("WEAPON", "السلاح"), profile.equippedWeapon.name)
                }
                Rectangle().fill(ink.opacity(0.6)).frame(height: 3).padding(.horizontal, 60)
                Frieze46(height: 64).padding(.horizontal, 40).scaleEffect(x: -1, y: 1)
            }
            .padding(.vertical, 60)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(alignment: .bottom) {
            // footer lives in the dark 40 pt band under the clay, never past the card's edge
            HStack {
                Text("BABYLON AR").font(.system(size: 22, weight: .black, design: .serif)).foregroundStyle(Color(hex: 0xFFD27A))
                Spacer()
                Text(T("Sealed in Babylon", "مختوم ببابل")).font(.system(size: 19, weight: .semibold, design: .serif)).foregroundStyle(Color(hex: 0xFFD27A).opacity(0.8))
            }
            .lineLimit(1)
            .padding(.horizontal, 50)
            .frame(height: 40)
        }
        .clipped()
        .environment(\.layoutDirection, L.layout)
        .preferredColorScheme(.dark)
    }

    private func cell(_ a: String, _ b: String) -> some View {
        VStack(spacing: 4) {
            Text(a).font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(Color(hex: 0x3A2414).opacity(0.7))
            Text(b).font(.system(size: 32, weight: .black, design: .serif)).foregroundStyle(Color(hex: 0x3A2414)).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(width: 240)
    }

    @MainActor static func render(_ r: MatchResult, _ p: Profile) -> UIImage? {
        let x = ImageRenderer(content: SealCard46(result: r, profile: p))
        x.scale = 1
        x.proposedSize = ProposedViewSize(size)
        return x.uiImage
    }

    @MainActor static func present(_ r: MatchResult, _ p: Profile) {
        guard let img = render(r, p) else { return }
        let item = ShareItem41(image: img, title: p.name + " · " + r.score.grouped + " · Babylon AR")
        let vc = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let root = scenes.flatMap(\.windows).first(where: { $0.isKeyWindow })?.rootViewController else { return }
        var top = root
        while let next = top.presentedViewController { top = next }
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: 120, y: 40, width: 1, height: 1)
        }
        top.present(vc, animated: true)
    }
}

// MARK: Cuneiform Codex

struct CodexEntry46: Identifiable, Equatable {
    let id: String
    let titleEN: String
    let titleAR: String
    let en: String
    let ar: String
    /// What opens it (shown while locked).
    let needEN: String
    let needAR: String
    var title: String { T(titleEN, titleAR) }
    var text: String { T(en, ar) }
    var need: String { T(needEN, needAR) }
}

enum Codex46 {
    static let masteryToOpen = 3
    static let lore: [String: (String, String)] = [
        "vex": ("Forged in the workshops by the Euphrates gate, the first blaster every recruit carries. Simple, honest, and never out of charge.", "انصنع بورش باب الفرات، أول بلاستر يشيله كل مجنّد. بسيط وصادق وما يخلص شحنه."),
        "smg": ("A courier's weapon: light coils, a fast pulse, built to clear a street of drones before the market opens.", "سلاح المراسلين: ملفات خفيفة ونبض سريع، مصنوع حتى ينظف الشارع من الدرونات قبل لا يفتح السوق."),
        "duals": ("Twin emitters tuned to one heartbeat. Old tablets say the Sentinels of Ishtar trained a year before drawing both.", "باعثين توأم على نبضة وحدة. الألواح القديمة تكول حراس عشتار يتدربون سنة قبل لا يسحبون الثنين."),
        "storm": ("The red rifle of the river guard. Its beam was tuned to the colour of dusk over the ziggurat.", "البندقية الحمرة لحرس النهر. شعاعها مضبوط على لون الغروب فوق الزقورة."),
        "arc": ("It throws lightning the way storms walk the plain: from one target to the next, never resting.", "يرمي برق مثل ما تمشي العواصف بالسهل: من هدف للثاني بدون راحة."),
        "lance": ("A long lens of polished crystal. The scribes who built it measured the distance to the stars.", "عدسة طويلة من كريستال مصقول. الكتبة اللي سووها قاسوا المسافة للنجوم."),
        "cannon": ("Green fire from the gardens' engine rooms. One shot, and the night turns to spring.", "نار خضرة من غرف محركات الجنائن. طلقة وحدة والليل يصير ربيع."),
        "warden": ("The heaviest rifle of the wall. Only those who mastered it may wake its final form.", "أثقل بندقية بالسور. بس اللي أتقنها يكدر يصحّي شكلها الأخير."),
        "minigun": ("Seven spinning crystals that sing as they fire. The gate keepers call it the storm choir.", "سبع كريستالات تدور وتغني وهي ترمي. حراس البوابة يسمونها جوقة العاصفة."),
        "scatter": ("A fan of light for close quarters. Tablets warn: never use it inside the library.", "مروحة ضوء للمسافات القريبة. الألواح تحذّر: لا تستعمله داخل المكتبة."),
        "charge": ("It drinks light while you wait, then gives it all back in one line across the sky.", "يشرب الضوء وانت تنتظر، وبعدين يرجعه كله بخط واحد عبر السما."),
        "stream": ("A steady river of photons, as patient as the Tigris and as hard to stop.", "نهر ثابت من الفوتونات، صبور مثل دجلة وصعب توقفه."),
        "orb": ("Each orb is a small sun wrapped in glass. Throw gently.", "كل كرة شمس صغيرة ملفوفة بزجاج. ارميها بهدوء."),
        "homing": ("Little winged sparks that remember their target. The astronomers taught them to hunt.", "شرارات صغيرة بأجنحة تتذكر هدفها. الفلكيين علموها تصيد."),
    ]
    static let foeLore: [Foe41: (Int, String, String)] = [
        .drone: (25, "Scout drones were the first machines to cross the river. They circle, watch, and report.", "درونات الاستطلاع أول آلات عبرت النهر. تدور وتراقب وتبلّغ."),
        .dart: (60, "Darts are built for speed alone. Lead your shot, they never fly straight for long.", "السهام مصنوعة للسرعة بس. اسبقها بالرمي، ما تطير عدل لفترة طويلة."),
        .shield: (120, "Shield drones carry a glowing heart. Break it and the wall falls with it.", "درونات الدرع تحمل قلب مضوي. اكسره ويطيح الدرع وياه."),
        .walker: (200, "Walkers march like old siege towers. Slow, armoured, and loud.", "الماشين يمشون مثل أبراج الحصار القديمة. بطيئين ومدرعين وصوتهم عالي."),
        .turret: (300, "Turrets never move. They wait for you to forget them.", "الأبراج ما تتحرك. تنتظرك تنساها."),
        .kamikaze: (450, "Kamikazes choose one target and never change their mind. Be faster.", "الانتحاريين يختارون هدف واحد وما يغيرون رأيهم. كون أسرع."),
        .missile: (650, "Homing missiles are slow but stubborn. Every good guard learns to shoot them down.", "الصواريخ الموجهة بطيئة بس عنيدة. كل حارس زين يتعلم يطيّحها."),
    ]

    static func entries(_ p: Profile) -> [(entry: CodexEntry46, open: Bool, progress: Double)] {
        var out: [(entry: CodexEntry46, open: Bool, progress: Double)] = []
        for w in Catalog.weapons {
            guard let l = lore[w.id] else { continue }
            let kills = p.x40.weaponKills[w.id] ?? 0
            let need = Mastery40.kills[masteryToOpen - 1]
            let e = CodexEntry46(id: "w." + w.id, titleEN: w.nameEN, titleAR: w.nameAR, en: l.0, ar: l.1,
                                 needEN: "Mastery \(masteryToOpen) (\(need) drones with it)", needAR: "إتقان \(masteryToOpen) (\(need) درون بيه)")
            out.append((e, kills >= need, min(1, Double(kills) / Double(need))))
        }
        for f in Foe41.allCases {
            guard let l = foeLore[f] else { continue }
            let e = CodexEntry46(id: "f." + f.rawValue, titleEN: f.title, titleAR: f.title, en: l.1, ar: l.2,
                                 needEN: "Destroy \(l.0) drones", needAR: "دمّر \(l.0) درون")
            out.append((e, p.kills >= l.0, min(1, Double(p.kills) / Double(l.0))))
        }
        return out
    }
    static func openCount(_ p: Profile) -> Int { entries(p).filter { $0.open }.count }
}

/// The Codex: a wall of clay tablets; an open one writes itself out with a stylus animation.
struct CodexSheet46: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @State private var reading: CodexEntry46?
    @State private var shown = 0

    var body: some View {
        let list = Codex46.entries(store.profile)
        ZStack {
            Color(hex: 0x120B06).ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Text(T("CUNEIFORM CODEX", "ألواح المسماري")).font(Theme.title(22)).foregroundStyle(Color(hex: 0xFFD27A))
                    Text("\(list.filter { $0.open }.count)/\(list.count)").font(Theme.number(15)).foregroundStyle(Theme.dim)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.text)
                            .frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    .accessibilityIdentifier("codex.close")
                }
                if let r = reading {
                    tablet(r)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(list.indices, id: \.self) { i in
                                let row = list[i]
                                Button {
                                    guard row.open else { return }
                                    Haptics.shared.ui()
                                    shown = 0
                                    reading = row.entry
                                    store.update { if !$0.x46.codexSeen.contains(row.entry.id) { $0.x46.codexSeen.append(row.entry.id) } }
                                } label: { tile(row.entry, open: row.open, progress: row.progress, fresh: row.open && !store.profile.x46.codexSeen.contains(row.entry.id)) }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .environment(\.layoutDirection, L.layout)
    }

    private func tile(_ e: CodexEntry46, open: Bool, progress: Double, fresh: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WedgeText46(text: String(e.titleEN.prefix(4)), size: 16, color: open ? Color(hex: 0x3A2414) : Color(hex: 0x3A2414).opacity(0.35))
                Spacer()
                if fresh { Circle().fill(Theme.danger).frame(width: 8, height: 8) }
                if !open { Image(systemName: "lock.fill").font(.system(size: 12)).foregroundStyle(Color(hex: 0x3A2414).opacity(0.6)) }
            }
            Text(e.title).font(.system(size: 13, weight: .heavy, design: .serif)).foregroundStyle(Color(hex: 0x2A180C)).lineLimit(2).minimumScaleFactor(0.7)
            if open {
                Text(T("Tap to read", "اضغط حتى تقرا")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(hex: 0x3A2414).opacity(0.75))
            } else {
                Text(e.need).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(hex: 0x3A2414).opacity(0.75)).lineLimit(2).minimumScaleFactor(0.7)
                ProgressView(value: progress).tint(Color(hex: 0x6A3F1E))
            }
        }
        .padding(10)
        .frame(height: 104, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [Color(hex: 0xD9A877), Color(hex: 0xB9834F)], startPoint: .top, endPoint: .bottom)).opacity(open ? 1 : 0.55))
    }

    private func tablet(_ e: CodexEntry46) -> some View {
        let full = e.text
        let visible = String(full.prefix(shown))
        return VStack(alignment: .leading, spacing: 12) {
            WedgeText46(text: String(e.titleEN.prefix(10)), size: 30)
            Text(e.title).font(.system(size: 24, weight: .heavy, design: .serif)).foregroundStyle(Color(hex: 0x2A180C))
            Text(visible).font(.system(size: 18, weight: .medium, design: .serif)).foregroundStyle(Color(hex: 0x2A180C))
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button { reading = nil } label: {
                    Text(T("Back to the wall", "ارجع للجدار")).font(Theme.label(14, .bold)).foregroundStyle(Color(hex: 0xFFD27A))
                        .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(Color(hex: 0x2A180C)))
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: [Color(hex: 0xE0B383), Color(hex: 0xB9834F)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .task(id: e.id) {
            // the stylus writes the tablet out (skipped with Reduce Motion)
            if store.profile.settings.reduceMotion || UIAccessibility.isReduceMotionEnabled { shown = full.count; return }
            while shown < full.count {
                try? await Task.sleep(nanoseconds: 18_000_000)
                shown += 2
            }
        }
    }
}
