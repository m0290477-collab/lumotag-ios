import SwiftUI

// Build 20: Challenges & Ranks, rebuilt as a standout screen. Illustrated Mesopotamian rank medals (bronze → silver →
// gold → lapis → royal) with silhouettes for locked ranks, a hero card with an XP ring, tap a rank for its rewards,
// a one-time rank-up celebration; challenges with an icon per type, Claim with Sparks flying to the counter,
// a free daily reroll, a daily streak with milestone rewards and the weekly elite chest with its contents.
// No animated menu background runs while it is open (coversBackdrop).

// MARK: - Medal art

struct RankMedal: View {
    let step: RankStep
    var size: CGFloat = 30
    var locked = false

    static func metal(_ tier: Int) -> [Color] {
        switch tier {
        case 0: return [Color(hex: 0xF0B987), Color(hex: 0xA8683C), Color(hex: 0x6B3E1F)]
        case 1: return [Color(hex: 0xFFFFFF), Color(hex: 0xC4CEDC), Color(hex: 0x7C8798)]
        case 2: return [Color(hex: 0xFFF1B0), Color(hex: 0xFFC13D), Color(hex: 0xA8741A)]
        case 3: return [Color(hex: 0x9DB8FF), Color(hex: 0x2F5BFF), Color(hex: 0x162E8A)]
        default: return [Color(hex: 0xFFE7A0), Color(hex: 0xFF4FD8), Color(hex: 0x6A2A8A)]
        }
    }

    var body: some View {
        let m = Self.metal(step.tier)
        let fill: AnyShapeStyle = locked ? AnyShapeStyle(Color(white: 0.16)) : AnyShapeStyle(LinearGradient(colors: m, startPoint: .topLeading, endPoint: .bottomTrailing))
        let edge: Color = locked ? Color.white.opacity(0.18) : m[0]
        ZStack {
            // tier backing: bronze rosette, silver 12-point star, gold winged disc, lapis ziggurat crest, royal rays
            switch step.tier {
            case 0:
                MedalRosette(petals: 8).fill(fill).overlay(MedalRosette(petals: 8).stroke(edge, lineWidth: size * 0.03))
            case 1:
                StarShape(points: 12, inner: 0.78).fill(fill).overlay(StarShape(points: 12, inner: 0.78).stroke(edge, lineWidth: size * 0.03))
            case 2:
                Wings().fill(fill).frame(width: size * 1.25, height: size * 0.55).offset(y: -size * 0.04)
                Circle().fill(fill).frame(width: size * 0.82, height: size * 0.82)
            case 3:
                ZigguratCrest().fill(fill).overlay(ZigguratCrest().stroke(edge, lineWidth: size * 0.03))
            default:
                StarShape(points: 16, inner: 0.62).fill(fill).overlay(StarShape(points: 16, inner: 0.62).stroke(edge, lineWidth: size * 0.025))
            }
            // inner disc
            Circle().fill(locked ? AnyShapeStyle(Color(white: 0.1)) : AnyShapeStyle(RadialGradient(colors: [Color(hex: 0x1C1C20), Color(hex: 0x09090B)], center: .topLeading, startRadius: 1, endRadius: size * 0.5)))
                .frame(width: size * 0.56, height: size * 0.56)
                .overlay(Circle().strokeBorder(edge, lineWidth: max(1, size * 0.035)))
            Image(systemName: step.symbol).font(.system(size: size * 0.26, weight: .bold))
                .foregroundStyle(locked ? AnyShapeStyle(Color.white.opacity(0.22)) : AnyShapeStyle(LinearGradient(colors: [m[0], m[1]], startPoint: .top, endPoint: .bottom)))
            if locked {
                Image(systemName: "lock.fill").font(.system(size: size * 0.18, weight: .bold)).foregroundStyle(Theme.dim)
                    .padding(size * 0.05).background(Circle().fill(Color.black.opacity(0.7)))
                    .offset(x: size * 0.3, y: size * 0.3)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: !locked && step.tier >= 2 ? m[1].opacity(0.75) : .clear, radius: size * 0.14)
        .accessibilityLabel(step.name)
    }
}

private struct MedalRosette: Shape {
    var petals: Int
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<petals {
            let a = CGFloat(i) / CGFloat(petals) * 2 * .pi
            let pc = CGPoint(x: c.x + cos(a) * R * 0.62, y: c.y + sin(a) * R * 0.62)
            p.addEllipse(in: CGRect(x: pc.x - R * 0.38, y: pc.y - R * 0.38, width: R * 0.76, height: R * 0.76))
        }
        p.addEllipse(in: CGRect(x: c.x - R * 0.7, y: c.y - R * 0.7, width: R * 1.4, height: R * 1.4))
        return p
    }
}

struct StarShape: Shape {
    var points: Int
    var inner: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        for i in 0..<(points * 2) {
            let a = CGFloat(i) / CGFloat(points * 2) * 2 * .pi - .pi / 2
            let rr = i % 2 == 0 ? R : R * inner
            let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

private struct Wings: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        for side in [-1.0, 1.0] as [CGFloat] {
            let cx = r.midX
            p.move(to: CGPoint(x: cx, y: r.midY))
            for k in 0..<4 {
                let t = CGFloat(k) / 3
                p.addLine(to: CGPoint(x: cx + side * r.width / 2 * (0.55 + 0.45 * t), y: r.minY + r.height * (0.1 + 0.28 * t)))
                p.addLine(to: CGPoint(x: cx + side * r.width / 2 * (0.45 + 0.4 * t), y: r.minY + r.height * (0.3 + 0.28 * t)))
            }
            p.addLine(to: CGPoint(x: cx + side * r.width * 0.2, y: r.maxY))
            p.closeSubpath()
        }
        return p
    }
}

private struct ZigguratCrest: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        // shield with a stepped (ziggurat) top
        p.move(to: CGPoint(x: r.minX + w * 0.08, y: r.minY + h * 0.3))
        p.addLine(to: CGPoint(x: r.minX + w * 0.2, y: r.minY + h * 0.3))
        p.addLine(to: CGPoint(x: r.minX + w * 0.2, y: r.minY + h * 0.16))
        p.addLine(to: CGPoint(x: r.minX + w * 0.34, y: r.minY + h * 0.16))
        p.addLine(to: CGPoint(x: r.minX + w * 0.34, y: r.minY + h * 0.02))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.34, y: r.minY + h * 0.02))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.34, y: r.minY + h * 0.16))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.2, y: r.minY + h * 0.16))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.2, y: r.minY + h * 0.3))
        p.addLine(to: CGPoint(x: r.maxX - w * 0.08, y: r.minY + h * 0.3))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX - w * 0.06, y: r.minY + h * 0.8))
        p.addQuadCurve(to: CGPoint(x: r.minX + w * 0.08, y: r.minY + h * 0.3), control: CGPoint(x: r.minX + w * 0.06, y: r.minY + h * 0.8))
        p.closeSubpath()
        return p
    }
}

// MARK: - Sheet

struct ProgressSheet: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var counterFrame: CGRect = .zero
    @State private var flies: [SparkFly] = []
    @State private var bump = false
    @State private var rankInfo: RankStep?
    @State private var celebrate: RankStep?
    @State private var chestOpen = false
    @State private var streakMsg: String?
    /// Build 35: shown inside the Progress tab (no own backdrop, no close button).
    var embedded = false
    init(embedded: Bool = false) { self.embedded = embedded }

    private var ar: Bool { L.lang == .ar }

    var body: some View {
        ZStack {
            if !embedded {
                Theme.navy.ignoresSafeArea()
                LinearGradient(colors: [Color(hex: 0x1C1912).opacity(0.6), .clear], startPoint: .top, endPoint: .center).ignoresSafeArea()
            }
            if embedded {
                // build 36: profile + ranks + stats once in a narrow column, then Today and This week with room to breathe
                GeometryReader { g in
                    HStack(alignment: .top, spacing: 10) {
                        ProgressSide36(info: $rankInfo)
                            .frame(width: Build36.progressSide(width: g.size.width))
                            .frame(maxHeight: .infinity)
                        VStack(alignment: .leading, spacing: 8) {
                            header
                            HStack(alignment: .top, spacing: 10) {
                                dailyColumn
                                weeklyColumn
                            }
                            .frame(maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    header
                    HStack(alignment: .top, spacing: 10) {
                        dailyColumn
                        weeklyColumn
                        RanksPanel(info: $rankInfo)
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(.horizontal, 8).padding(.vertical, 8)
            }
            ForEach(flies) { f in SparkFlyView(fly: f) }
            if let r = rankInfo { RankRewardCard(step: r, reached: Progression.level(for: store.profile.xp).level >= r.level) { rankInfo = nil } }
            if chestOpen { ChestContentsCard { chestOpen = false } }
            if let r = celebrate { RankUpCelebration(step: r) { store.markRankSeen(r); celebrate = nil } }
        }
        .coordinateSpace(name: "progress")
        .coversBackdrop()
        .onAppear { celebrate = store.rankToCelebrate() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progressSheet")
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(embedded ? (ar ? "التحديات" : L.tr("CHALLENGES")) : (ar ? "التحديات والرتب" : L.tr("Challenges & ranks")).uppercased())
                .font(Theme.display(MenuMetrics.title)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6)
                .layoutPriority(-1)
            Spacer(minLength: 6)
            if let m = streakMsg {
                Text(m).font(Theme.body(10.5, .heavy)).foregroundStyle(Theme.lime).transition(.opacity)
            }
            StreakChip(days: store.streakNow(), countedToday: store.streakCountedToday())
                .fixedSize()
            if embedded {
                // build 36: the balance is in the top bar; this is only where claimed Sparks fly to
                Color.clear.frame(width: 1, height: 30)
                    .background(GeometryReader { g in Color.clear.onAppear { counterFrame = g.frame(in: .named("progress")) } })
            } else {
            HStack(spacing: 4) {
                SparkIcon36(size: 15)
                Text("\(store.profile.sparks)").font(Theme.num(13))
            }
            .foregroundStyle(Theme.amber)
            .padding(.horizontal, 10).frame(height: 30)
            .background(Capsule().fill(Theme.amber.opacity(0.14)))
            .overlay(Capsule().strokeBorder(Theme.amber.opacity(bump ? 1 : 0.4), lineWidth: bump ? 2 : 1))
            .scaleEffect(bump ? 1.12 : 1)
            .environment(\.layoutDirection, .leftToRight)
            .background(GeometryReader { g in Color.clear.onAppear { counterFrame = g.frame(in: .named("progress")) }
                .onChange(of: g.size) { _, _ in counterFrame = g.frame(in: .named("progress")) } })
            .accessibilityIdentifier("sparksCounter")
            }
            if !embedded { CircleIconButton(symbol: "xmark") { dismiss() }.accessibilityIdentifier("closeSheet") }
        }
    }

    private func claim(_ c: DailyChallenge, from: CGPoint) {
        guard let r = store.claimChallenge(c) else { Haptics.shared.warning(); return }
        SFX.shared.play(.cache); Haptics.shared.success()
        let id = UUID()
        flies.append(SparkFly(id: id, from: from, to: CGPoint(x: counterFrame.midX, y: counterFrame.midY), count: min(14, 6 + r.sparks / 100)))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { bump = true }
            SFX.shared.play(.xpTick, volume: 0.7)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { withAnimation(.easeOut(duration: 0.2)) { bump = false } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { flies.removeAll { $0.id == id } }
        if let s = r.streak {
            let msg = (ar ? "مكافأة السلسلة: +\(s.sparks) شرارة" : L.trf("Streak reward: +{0} Sparks", "\(s.sparks)")) + (s.cache > 0 ? " +📦" : "")
            withAnimation { streakMsg = msg }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { withAnimation { streakMsg = nil } }
        }
    }

    private var dailyColumn: some View {
        column(title: ar ? "تحديات اليوم" : L.tr("TODAY"), weekly: false) {
            ForEach(store.dailyChallenges) { c in
                ChallengeCard(c: c, onClaim: { p in claim(c, from: p) }, onReroll: store.canReroll ? { _ = withAnimation { store.reroll(c) } } : nil)
            }
            Text(store.canReroll ? (ar ? "↻ تبديل تحدي واحد مجاناً كل يوم" : L.tr("↻ One free reroll a day")) : (ar ? "استعملت تبديل اليوم" : L.tr("Today's reroll used")))
                .font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim).padding(.top, 2)
        }
    }

    private var weeklyColumn: some View {
        column(title: ar ? "تحديات الأسبوع" : L.tr("THIS WEEK"), weekly: true) {
            ForEach(store.weeklyChallenges) { c in
                ChallengeCard(c: c, onClaim: { p in claim(c, from: p) }, onReroll: nil)
            }
            WeeklySummaryCard()
            EliteChestCard(ready: store.weeklyChallenges.contains { $0.cache > 0 && store.dailyProgress($0) >= $0.goal && !store.isClaimed($0) },
                           claimed: store.weeklyChallenges.contains { $0.cache > 0 && store.isClaimed($0) }) { chestOpen = true }
        }
    }

    private func column<C: View>(title: String, weekly: Bool, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let next = weekly ? ResetClock.nextWeekly(after: ctx.date) : ResetClock.nextDaily(after: ctx.date)
                    Label(ResetClock.format(next.timeIntervalSince(ctx.date), ar: ar), systemImage: "clock")
                        .font(Theme.num(9.5)).foregroundStyle(Theme.dim).environment(\.layoutDirection, .leftToRight)
                }
                .accessibilityIdentifier(weekly ? "weeklyReset" : "dailyReset")
            }
            ScrollView(showsIndicators: false) {
                VStack(spacing: 6) { content() }.padding(.bottom, 14)
            }
            .mask(ScrollFade())
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MenuPanel())
    }
}

/// Bottom (and slight top) fade so the last row never looks cut off.
struct ScrollFade: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .black.opacity(0.6), location: 0), .init(color: .black, location: 0.03),
                               .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}

struct StreakChip: View {
    var days: Int
    var countedToday: Bool
    var body: some View {
        let ar = L.lang == .ar
        let next = StreakRules.nextMilestone(after: days)
        HStack(spacing: 4) {
            Image(systemName: "flame.fill").font(.system(size: 12, weight: .bold))
                .foregroundStyle(days > 0 ? Theme.amber : Theme.dim)
            Text(ar ? "سلسلة \(days)" : L.trf("Streak {0}", "\(days)")).font(Theme.body(11, .heavy)).foregroundStyle(.white)
                .lineLimit(1).fixedSize()
            Text(ar ? "· الجائزة باليوم \(next)" : L.trf("· reward on day {0}", "\(next)")).font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim)
                .lineLimit(1).fixedSize()   // build 36: was cut ("reward on…ay 3")
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(Capsule().fill(Color.white.opacity(countedToday ? 0.12 : 0.06)))
        .overlay(Capsule().strokeBorder(countedToday ? Theme.amber.opacity(0.7) : Color.white.opacity(0.12)))
        .accessibilityIdentifier("streakChip")
    }
}

// MARK: - Challenge card

extension DailyChallenge.Kind {
    var symbol: String {
        switch self {
        case .drones: return "scope"
        case .wave: return "water.waves"
        case .boss: return "crown.fill"
        case .hits: return "target"
        case .matches: return "person.2.fill"
        case .modeWin: return "flag.checkered"
        case .accuracy: return "dot.scope"
        case .score: return "chart.bar.fill"
        }
    }
}

struct ChallengeCard: View {
    let c: DailyChallenge
    var onClaim: (CGPoint) -> Void
    var onReroll: (() -> Void)?
    @EnvironmentObject var store: ProfileStore
    @State private var frame: CGRect = .zero
    var body: some View {
        let p = store.dailyProgress(c)
        let done = p >= c.goal
        let claimed = store.isClaimed(c)
        let ar = L.lang == .ar
        HStack(alignment: .center, spacing: 8) {
            ZStack {
                ChamferRect33(cut: 3).fill(c.tier.color.opacity(claimed ? 0.1 : 0.2))
                Image(systemName: claimed ? "checkmark" : c.kind.symbol).font(.system(size: 15, weight: .bold))
                    .foregroundStyle(claimed ? Theme.lime : c.tier.color)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 4) {
                // build 21: the title gets the full row width (the tier chip moved under it), wraps to two lines and
                // scales down a little instead of ending in "…" (Arabic titles were cut)
                Text(ArabicText.westernDigits(c.title)).font(Theme.body(10, .bold)).foregroundStyle(claimed ? Theme.dim : .white)
                    .lineLimit(2).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .strikethrough(claimed, color: Theme.dim)
                    .layoutPriority(1)
                    .accessibilityIdentifier("challengeTitle")
                HStack(spacing: 6) {
                    Text(c.tier.name).font(.system(size: 8.5, weight: .bold, design: .default)).foregroundStyle(.black)
                        .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(c.tier.color)).fixedSize()
                    NumberBar(value: Double(p), total: Double(c.goal), tint: done ? Theme.lime : c.tier.color)
                    Text(c.progressText(p)).font(Theme.num(9.5)).foregroundStyle(done ? Theme.lime : Theme.dim)
                        .environment(\.layoutDirection, .leftToRight).fixedSize()
                }
            }
            VStack(spacing: 4) {
                Button {
                    onClaim(CGPoint(x: frame.midX, y: frame.midY))
                } label: {
                    Group {
                        if claimed {
                            Label(ar ? "تم" : L.tr("Done"), systemImage: "checkmark.seal.fill").font(Theme.body(10, .heavy))
                        } else if done {
                            Text(ar ? "استلم" : L.tr("Claim")).font(Theme.body(11, .black))
                        } else {
                            ChallengeRewardChips(c: c)
                        }
                    }
                    .frame(minWidth: 56).frame(height: 26).padding(.horizontal, 4)
                    .background(Capsule().fill(done && !claimed ? Theme.amber : Color.white.opacity(0.07)))
                    .foregroundStyle(done && !claimed ? Color.black : (claimed ? Theme.lime : Theme.amber))
                }
                .buttonStyle(.plain)
                .disabled(!done || claimed)
                .background(GeometryReader { g in Color.clear.onAppear { frame = g.frame(in: .named("progress")) }
                    .onChange(of: g.frame(in: .named("progress"))) { _, v in frame = v } })
                .accessibilityLabel(claimed ? (ar ? "تم الاستلام" : L.tr("Claimed")) : (done ? (ar ? "استلم" : L.tr("Claim")) : (ar ? "مو مكتمل" : L.tr("Not done"))))
                .accessibilityIdentifier("daily_\(c.kind.rawValue)\(c.weekly ? "_w" : "")")
                if done && !claimed { ChallengeRewardChips(c: c).scaleEffect(0.85) }
                if let onReroll, !done, !claimed {
                    Button { onReroll(); Haptics.shared.tap() } label: {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.cyan)
                            .frame(width: 26, height: 20).background(Capsule().fill(Theme.cyan.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ar ? "بدّل التحدي" : L.tr("Reroll challenge"))
                    .accessibilityIdentifier("reroll_\(c.kind.rawValue)")
                }
            }
        }
        .padding(8)
        .background(ChamferRect33(cut: 3.6).fill(done && !claimed ? Theme.amber.opacity(0.12) : Color.white.opacity(claimed ? 0.025 : 0.05)))
        .overlay(ChamferRect33(cut: 3.6).strokeBorder(done && !claimed ? Theme.amber.opacity(0.7) : Color.white.opacity(0.06)))
    }
}

struct ChallengeRewardChips: View {
    let c: DailyChallenge
    var body: some View {
        HStack(spacing: 3) {
            SparkIcon36(size: 12)
            Text("\(c.reward)").font(Theme.num(10.5))
            if c.cache > 0 { Image(systemName: "shippingbox.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.magenta) }
        }
        .foregroundStyle(Theme.amber)
        .environment(\.layoutDirection, .leftToRight)
        .fixedSize()
    }
}

// MARK: - Weekly summary + chest

struct WeeklySummaryCard: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let ar = L.lang == .ar
        let done = WeeklySummary.done(store), total = store.weeklyChallenges.count
        let dailyDone = store.dailyChallenges.filter { store.isClaimed($0) }.count
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(done) / CGFloat(max(1, total))).stroke(Theme.teal, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(done)/\(total)").font(Theme.num(11)).foregroundStyle(.white).environment(\.layoutDirection, .leftToRight)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(ar ? "تقدّم الأسبوع" : L.tr("Week progress")).font(Theme.body(11, .heavy)).foregroundStyle(.white)
                Label(ar ? "اليوم: \(dailyDone)/5 مستلمة" : L.trf("Today: {0}/5 claimed", "\(dailyDone)"), systemImage: "sun.max.fill").font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim)
                HStack(spacing: 5) {
                    SparkIcon36(size: 11)
                    Text(ar ? "باقي \(WeeklySummary.sparksLeft(store)) شرارة تنتظرك" : L.trf("{0} Sparks still to win", "\(WeeklySummary.sparksLeft(store))"))
                }
                .font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.amber)
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .background(ChamferRect33(cut: 3.6).fill(Color.white.opacity(0.05)))
        .accessibilityIdentifier("weeklySummary")
    }
}

struct EliteChestCard: View {
    var ready: Bool
    var claimed: Bool
    var open: () -> Void
    @State private var glow = false
    var body: some View {
        let ar = L.lang == .ar
        Button(action: open) {
            HStack(spacing: 10) {
                ChestArt(open: claimed, glow: ready && glow).frame(width: 62, height: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ar ? "صندوق النخبة" : L.tr("Elite chest")).font(Theme.body(12, .heavy)).foregroundStyle(.white)
                    Text(claimed ? (ar ? "انفتح هالأسبوع ✓" : L.tr("Opened this week ✓")) : (ready ? (ar ? "جاهز! استلم تحدي النخبة" : L.tr("Ready! Claim the elite challenge")) : (ar ? "خلّص تحدي النخبة حتى تفتحه" : L.tr("Finish the elite challenge to open it"))))
                        .font(Theme.body(9.5, .semibold)).foregroundStyle(ready ? Theme.lime : Theme.dim).lineLimit(2)
                    Text(ar ? "اضغط تشوف شنو بداخله" : L.tr("Tap to see what's inside")).font(Theme.body(9, .bold)).foregroundStyle(Theme.cyan)
                }
                Spacer(minLength: 0)
            }
            .padding(9)
            .background(ChamferRect33(cut: 3.6).fill(LinearGradient(colors: [Theme.magenta.opacity(0.16), Color.white.opacity(0.03)], startPoint: .leading, endPoint: .trailing)))
            .overlay(ChamferRect33(cut: 3.6).strokeBorder(Theme.magenta.opacity(ready ? 0.8 : 0.3)))
        }
        .buttonStyle(.plain)
        .onAppear { if ready && !MotionRule.current { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true } } }
        .accessibilityIdentifier("eliteChest")
    }
}

/// An illustrated treasure chest (wood, gold bands, lapis gem). `open` lifts the lid.
struct ChestArt: View {
    var open = false
    var glow = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                if glow { Ellipse().fill(Theme.amber.opacity(0.45)).blur(radius: 10).frame(width: w * 1.1, height: h * 0.8) }
                // body
                ChamferRect33(cut: 2.4).fill(LinearGradient(colors: [Color(hex: 0x8A5A2E), Color(hex: 0x4E2E14)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.86, height: h * 0.5).offset(y: h * 0.2)
                // lid
                ChamferRect33(cut: 3.6).fill(LinearGradient(colors: [Color(hex: 0xA8703A), Color(hex: 0x6A3E1A)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.9, height: h * 0.32)
                    .rotationEffect(.degrees(open ? -24 : 0), anchor: .bottomLeading)
                    .offset(y: open ? -h * 0.14 : -h * 0.1)
                // gold bands
                ForEach([-0.28, 0.28] as [CGFloat], id: \.self) { x in
                    Rectangle().fill(LinearGradient(colors: [Color(hex: 0xFFE7A0), Color(hex: 0xC9962E)], startPoint: .top, endPoint: .bottom))
                        .frame(width: w * 0.08, height: h * 0.78).offset(x: w * x, y: h * 0.06)
                }
                // lock gem
                Circle().fill(Color(hex: 0x111114)).frame(width: w * 0.14, height: w * 0.14)
                    .overlay(Circle().strokeBorder(Color(hex: 0xFFE7A0), lineWidth: 1.5)).offset(y: h * 0.08)
                if open {
                    Image(systemName: "sparkles").font(.system(size: h * 0.3, weight: .bold)).foregroundStyle(Theme.amber).offset(y: -h * 0.32)
                }
            }
            .frame(width: w, height: h)
        }
    }
}

struct ChestContentsCard: View {
    var close: () -> Void
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let ar = L.lang == .ar
        let elite = store.weeklyChallenges.first { $0.cache > 0 }
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 10) {
                ChestArt(open: true, glow: true).frame(width: 110, height: 86)
                Text(ar ? "صندوق النخبة" : L.tr("ELITE CHEST")).font(Theme.display(18)).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 6) {
                    row("sparkles", ar ? "\(elite?.reward ?? 1100) شرارة مضمونة" : L.trf("{0} Sparks guaranteed", "\(elite?.reward ?? 1100)"), Theme.amber)
                    row("shippingbox.fill", ar ? "صندوق الموشور ×1، بداخله:" : L.tr("1 Prism Cache, which holds:"), Theme.magenta)
                    row("circle.fill", ar ? "٦٠٪: ٦٠–١٨٠ شرارة" : L.tr("60%: 60–180 Sparks"), Theme.dim)
                    row("circle.fill", ar ? "٢٥٪: لون طلقة جديد" : L.tr("25%: a new tracer colour"), Theme.dim)
                    row("circle.fill", ar ? "١٥٪: ١٥٠ XP" : L.tr("15%: 150 XP"), Theme.dim)
                }
                Button(ar ? "تمام" : L.tr("OK"), action: close).buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false))
                    .accessibilityIdentifier("chestClose")
            }
            .padding(18)
            .frame(width: 320)
            .background(ChamferRect33(cut: 4.8).fill(Theme.navy))
            .overlay(ChamferRect33(cut: 4.8).strokeBorder(Theme.magenta.opacity(0.6)))
        }
        .accessibilityIdentifier("chestContents")
    }
    private func row(_ s: String, _ t: String, _ c: Color) -> some View {
        Label(t, systemImage: s).font(Theme.body(11, .semibold)).foregroundStyle(c == Theme.dim ? .white.opacity(0.8) : c)
            .labelStyle(DotLabelStyle(pro: false))
    }
}

// MARK: - Ranks

private struct RanksPanel: View {
    @EnvironmentObject var store: ProfileStore
    @Binding var info: RankStep?
    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let cur = RankStep.current(level: lv.level)
        let next = RankStep.next(level: lv.level)
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 6) {
            Text(ar ? "الرتب" : L.tr("RANKS")).font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
            RankHero(cur: cur, next: next, xp: store.profile.xp, level: lv.level) { info = cur }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(RankStep.ladder) { r in
                            let have = lv.level >= r.level
                            Button { info = r; Haptics.shared.tap() } label: {
                                VStack(spacing: 3) {
                                    RankMedal(step: r, size: 34, locked: !have)
                                    Text(r.name).font(Theme.body(8.5, .heavy)).foregroundStyle(have ? .white : Theme.dim)
                                        .multilineTextAlignment(.center).lineLimit(2).frame(height: 22)
                                    Text(L.f("home.level", r.level)).font(Theme.body(8, .bold)).foregroundStyle(r.id == cur.id ? Theme.amber : Theme.dim)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 5)
                                .background(ChamferRect33(cut: 3).fill(r.id == cur.id ? r.tierColor.opacity(0.2) : Color.white.opacity(0.04)))
                                .overlay(ChamferRect33(cut: 3).strokeBorder(r.id == cur.id ? r.tierColor : .clear, lineWidth: 1.2))
                            }
                            .buttonStyle(.plain)
                            .id(r.id)
                            .accessibilityIdentifier("rank_\(r.id)")
                        }
                    }
                    .padding(.bottom, 14)
                }
                .mask(ScrollFade())
                .onAppear { proxy.scrollTo(cur.id, anchor: .center) }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MenuPanel())
    }
}

private struct RankHero: View {
    let cur: RankStep
    let next: RankStep?
    let xp: Int
    let level: Int
    var tap: () -> Void
    @State private var shine = false
    var body: some View {
        let ar = L.lang == .ar
        let from = Progression.totalXP(toLevel: cur.level)
        let to = next.map { Progression.totalXP(toLevel: $0.level) } ?? from
        let frac = next == nil ? 1 : Double(xp - from) / Double(max(1, to - from))
        Button(action: tap) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 4)
                    Circle().trim(from: 0, to: CGFloat(max(0.02, min(1, frac))))
                        .stroke(AngularGradient(colors: [cur.tierColor, .white, cur.tierColor], center: .center), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    RankMedal(step: cur, size: 44)
                        .rotation3DEffect(.degrees(shine ? 12 : -12), axis: (x: 0, y: 1, z: 0))
                }
                .frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cur.name).font(Theme.body(12.5, .heavy)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                    Text(L.f("home.level", level) + " · " + cur.tierName).font(Theme.body(9.5, .bold)).foregroundStyle(cur.tierColor)
                    if let n = next {
                        let need = Progression.xpToReach(level: n.level, from: xp)
                        Text(ar ? "باقي \(need) XP لـ \(n.name)" : L.trf("{0} XP to {1}", "\(need)", "\(n.name)")).font(Theme.body(9, .semibold)).foregroundStyle(Theme.dim)
                            .lineLimit(2).minimumScaleFactor(0.85)
                    } else {
                        Text(ar ? "أعلى رتبة!" : L.tr("Top rank!")).font(Theme.body(10, .heavy)).foregroundStyle(Theme.amber)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(ChamferRect33(cut: 3.6).fill(LinearGradient(colors: [cur.tierColor.opacity(0.24), Color.white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(ChamferRect33(cut: 3.6).strokeBorder(cur.tierColor.opacity(0.75)))
        }
        .buttonStyle(.plain)
        .onAppear { if !MotionRule.current && !SnapshotEnv.active { withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { shine = true } } }
        .accessibilityIdentifier("rankHero")
    }
}

struct RankRewardCard: View {
    let step: RankStep
    let reached: Bool
    var close: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture(perform: close)
            HStack(spacing: 16) {
                RankMedal(step: step, size: 96, locked: !reached)
                VStack(alignment: .leading, spacing: 6) {
                    Text(step.name).font(Theme.display(18)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
                    Text(L.f("home.level", step.level) + " · " + step.tierName).font(Theme.body(11, .heavy)).foregroundStyle(step.tierColor)
                    Text(reached ? (ar ? "وصلتها ✓" : L.tr("Reached ✓")) : (ar ? "مقفولة: توصلها بالمستوى \(step.level)" : L.trf("Locked: reach level {0}", "\(step.level)")))
                        .font(Theme.body(10, .bold)).foregroundStyle(reached ? Theme.lime : Theme.dim)
                    ForEach(step.rewards, id: \.self) { r in
                        Label(r.text, systemImage: Self.symbol(r.kind)).font(Theme.body(11, .semibold)).foregroundStyle(.white.opacity(0.9))
                    }
                    Button(ar ? "تمام" : L.tr("OK"), action: close).buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false)).padding(.top, 4)
                        .accessibilityIdentifier("rankRewardClose")
                }
            }
            .padding(18)
            .frame(maxWidth: 440)
            .background(ChamferRect33(cut: 4.8).fill(Theme.navy))
            .overlay(ChamferRect33(cut: 4.8).strokeBorder(step.tierColor.opacity(0.7)))
        }
        .accessibilityIdentifier("rankRewardCard")
    }
    static func symbol(_ k: RankReward.Kind) -> String {
        switch k {
        case .sparks: return "sparkles"
        case .title: return "textformat"
        case .frame: return "person.crop.square"
        case .weapon: return "scope"
        case .finish: return "paintbrush.pointed.fill"
        }
    }
}

struct RankUpCelebration: View {
    let step: RankStep
    var done: () -> Void
    @State private var t = false
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            ForEach(0..<12, id: \.self) { i in
                Capsule().fill(LinearGradient(colors: [step.tierColor, .clear], startPoint: .bottom, endPoint: .top))
                    .frame(width: 5, height: t ? 150 : 10).offset(y: t ? -110 : -20)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
            VStack(spacing: 8) {
                Text(ar ? "رتبة جديدة!" : L.tr("RANK UP!")).font(Theme.body(15, .black)).foregroundStyle(step.tierColor)
                RankMedal(step: step, size: 110).scaleEffect(t ? 1 : 0.3).rotationEffect(.degrees(t ? 0 : -40))
                Text(step.name).font(Theme.display(24)).foregroundStyle(.white)
                if step.reward > 0 { RewardChip(symbol: "sparkles", value: step.reward, unit: ar ? "شرارة" : L.tr("Sparks"), color: Theme.amber) }
                Button(ar ? "يلا" : L.tr("Nice!"), action: done).buttonStyle(NeonButtonStyle(color: Theme.lime)).padding(.top, 6)
                    .accessibilityIdentifier("rankUpDone")
            }
        }
        .onAppear {
            SFX.shared.play(.levelup); Haptics.shared.success()
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { t = true }
        }
        .accessibilityIdentifier("rankUp")
    }
}

// MARK: - Sparks flying to the counter

struct SparkFly: Identifiable { let id: UUID; let from: CGPoint; let to: CGPoint; let count: Int }

struct SparkFlyView: View {
    let fly: SparkFly
    @State private var p: CGFloat = 0
    var body: some View {
        ZStack {
            ForEach(0..<fly.count, id: \.self) { i in
                let a: CGFloat = CGFloat(i) / CGFloat(max(1, fly.count)) * 2 * .pi
                let spread: CGFloat = 26 * sin(p * .pi)
                let delay: CGFloat = CGFloat(i) * 0.03
                let q: CGFloat = max(0, min(1, (p - delay) / (1 - delay)))
                let dx: CGFloat = (fly.to.x - fly.from.x) * q + cos(a) * spread
                let lift: CGFloat = 30 * sin(q * .pi)
                let dy: CGFloat = (fly.to.y - fly.from.y) * q + sin(a) * spread - lift
                Image(systemName: "sparkle").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.amber)
                    .shadow(color: Theme.amber, radius: 4)
                    .position(x: fly.from.x + dx, y: fly.from.y + dy)
                    .opacity(q >= 1 ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear { withAnimation(.easeIn(duration: 0.75)) { p = 1 } }
    }
}

/// True while the snapshot tests render (no repeating animations, so pictures are stable).
enum SnapshotEnv { static var active = false }

// MARK: - Build 36: Progress side column (profile + level ring, season, stats, ranks: each once)

struct ProgressSide36: View {
    @Binding var info: RankStep?
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var gc = GameCenter.shared

    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let rank = RankStep.current(level: lv.level)
        let next = RankStep.next(level: lv.level)
        let tier = store.nameTier
        let ar = L.lang == .ar
        let c = store.profile.career
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 9) {
                    // who: emblem in the gold XP ring + name, title, rank
                    HStack(alignment: .center, spacing: 9) {
                        LevelRing36(size: 54)
                        VStack(alignment: .leading, spacing: 1) {
                            TierName(name: gc.isSignedIn ? gc.alias : store.profile.name, tier: tier, pro: store.ownsAnyPro, size: 13.5)
                            Text(tier.title).font(Theme.body(9.5, .heavy)).foregroundStyle(Color(hex: tier.hex)).lineLimit(1).minimumScaleFactor(0.6)
                            Text(rank.name + " · " + rank.tierName).font(Theme.body(9, .bold)).foregroundStyle(rank.tierColor).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 2).padding(.bottom, 4)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(L.f("home.level", lv.level)).font(Theme.body(10, .heavy)).foregroundStyle(.white).lineLimit(1).fixedSize()
                            Spacer(minLength: 2)
                            Text(XPText25.line(level: lv.level, into: lv.into, needed: lv.needed)).font(Theme.num(9)).foregroundStyle(Theme.dim)
                                .lineLimit(1).minimumScaleFactor(0.6).environment(\.layoutDirection, .leftToRight)
                        }
                        if let n = next {
                            Text(ar ? "باقي \(Progression.xpToReach(level: n.level, from: store.profile.xp)) XP لـ \(n.name)" : L.trf("{0} XP to {1}", "\(Progression.xpToReach(level: n.level, from: store.profile.xp))", "\(n.name)"))
                                .font(Theme.body(8.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(2).minimumScaleFactor(0.8)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    title(ar ? "مسار الموسم المجاني" : L.tr("Free season track"))
                    HStack(spacing: 5) {
                        Text("\(store.seasonTier)/\(SeasonTrack.tiers)").font(Theme.num(10)).foregroundStyle(Theme.amber)
                            .environment(\.layoutDirection, .leftToRight).fixedSize()
                        NumberBar(value: Double(store.seasonTier), total: Double(SeasonTrack.tiers), tint: Theme.amber)
                        if SeasonTrack.tier(seasonXP: store.seasonXP) > c.seasonClaimed {
                            Button(ar ? "استلم" : L.tr("Claim")) { _ = store.claimSeason(); Haptics.shared.success() }
                                .font(Theme.body(9.5, .black)).foregroundStyle(.black).lineLimit(1).fixedSize()
                                .padding(.horizontal, 7).frame(height: 22)
                                .background(Capsule().fill(Theme.amber))
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("seasonClaim")
                        }
                    }
                    title(ar ? "إحصائياتك" : L.tr("Your stats"))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)], spacing: 5) {
                        stat("sparkle", "\(c.kills)", ar ? "إسقاطات" : L.tr("Takedowns"))
                        stat("target", "\(c.weakSpots)", ar ? "نقاط ضعف" : L.tr("Weak spots"))
                        stat("ruler", "\(Int(c.longestShot))m", ar ? "أبعد رمية" : L.tr("Longest shot"))
                        stat("trophy.fill", "\(store.profile.stats.wins + c.botWins)", L.t("stats.wins"))
                        stat("percent", "\(store.profile.stats.accuracyPercent)%", L.t("stats.accuracy"))
                        stat("clock.fill", Self.playTime(c.playSeconds), ar ? "وقت اللعب" : L.tr("Play time"))
                    }
                    .accessibilityIdentifier("progressStats36")
                    title(ar ? "الرتب" : L.tr("RANKS"))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: Build36.rankColumns), spacing: 6) {
                        ForEach(RankStep.ladder) { r in
                            let have = lv.level >= r.level
                            Button { info = r; Haptics.shared.tap() } label: {
                                VStack(spacing: 3) {
                                    RankMedal(step: r, size: 34, locked: !have)
                                    Text(r.name).font(Theme.body(8.5, .heavy)).foregroundStyle(have ? .white : Theme.dim)
                                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                                        .frame(maxWidth: .infinity).frame(height: 22)
                                    Text(L.f("home.level", r.level)).font(Theme.body(8, .bold)).foregroundStyle(r.id == rank.id ? Theme.amber : Theme.dim)
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                }
                                .padding(.horizontal, 4).padding(.vertical, 5)
                                .frame(maxWidth: .infinity)
                                .background(ChamferRect33(cut: 3).fill(r.id == rank.id ? r.tierColor.opacity(0.2) : Color.white.opacity(0.04)))
                                .overlay(ChamferRect33(cut: 3).strokeBorder(r.id == rank.id ? r.tierColor : .clear, lineWidth: 1.2))
                            }
                            .buttonStyle(.plain)
                            .id(r.id)
                            .accessibilityIdentifier("rank_\(r.id)")
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 16)
            }
            .mask(ScrollFade())
            .onAppear { if lv.level > 10 { proxy.scrollTo(rank.id, anchor: .center) } }
        }
        .background(MenuPanel())
        .accessibilityIdentifier("progressSide36")
    }

    private func title(_ t: String) -> some View {
        Text(t.uppercased()).font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.teal).lineLimit(1).minimumScaleFactor(0.7)
    }

    private func stat(_ sym: String, _ v: String, _ name: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: sym).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.amber).frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(v).font(Theme.num(12)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    .environment(\.layoutDirection, .leftToRight)
                Text(name).font(Theme.body(8, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).padding(.vertical, 5)
        .background(ChamferRect33(cut: 3).fill(Color.white.opacity(0.05)))
    }

    static func playTime(_ s: Double) -> String {
        let h = Int(s) / 3600, m = (Int(s) % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}
