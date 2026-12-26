import SwiftUI

// Build 19 menus: tidy Home cards, Challenges & Ranks, the daily wheel with gifts, Standings, and the reorganised
// Store (Featured · Pro · Finishes · Tracers · Hit effects · Charms · Rewards · Babylon Shop). Same build-8 look.

// MARK: - Small pieces

struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 9, weight: .black, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE7A0), Color(hex: 0xE2B04A)], startPoint: .top, endPoint: .bottom)))
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityLabel("Pro")
    }
}

/// A slow light sweep across rare / Pro cards (off with Reduce motion).
struct Shimmer: ViewModifier {
    var on: Bool
    @State private var phase: CGFloat = -1
    func body(content: Content) -> some View {
        content.overlay {
            if on && !MotionRule.current {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.45)
                        .offset(x: phase * g.size.width)
                        .blendMode(.screen)
                }
                .allowsHitTesting(false)
                .onAppear { withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { phase = 1.4 } }
            }
        }
    }
}

extension View {
    func shimmer(_ on: Bool) -> some View { modifier(Shimmer(on: on)) }
}

struct CoverIfOpaque: ViewModifier {
    var opaque: Bool
    func body(content: Content) -> some View {
        if opaque { content.coversBackdrop() } else { content }
    }
}

/// Rank badge: the rank's own symbol on a disc in its tier colour.
struct RankEmblem: View {
    let step: RankStep
    var size: CGFloat = 30
    var locked = false
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [step.tierColor.opacity(locked ? 0.25 : 0.95), step.tierColor.opacity(locked ? 0.1 : 0.45)], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(step.tierColor.opacity(locked ? 0.35 : 1), lineWidth: 1.5)
            Image(systemName: locked ? "lock.fill" : step.symbol).font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(locked ? Theme.dim : .black.opacity(0.75))
        }
        .frame(width: size, height: size)
    }
}

struct CharmChip: View {
    let charm: Charm
    var size: CGFloat = 22
    var body: some View {
        ZStack {
            Circle().fill(Color(hex: charm.hex).opacity(0.22))
            Circle().strokeBorder(Color(hex: charm.hex), lineWidth: 1.2)
            Image(systemName: charm.symbol).font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(Color(hex: charm.hex))
        }
        .frame(width: size, height: size)
    }
}

/// A thin bar with the numbers beside it.
struct NumberBar: View {
    var value: Double
    var total: Double
    var tint: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(tint).frame(width: g.size.width * CGFloat(max(0, min(1, value / max(1, total)))))
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Home cards

struct HomeProfileCard: View {
    var spin: () -> Void
    var progress: () -> Void
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var gc = GameCenter.shared

    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let rank = RankStep.current(level: lv.level)
        let next = RankStep.next(level: lv.level)
        let ar = L.lang == .ar
        let daily = store.dailyChallenges, weekly = store.weeklyChallenges
        let dDone = daily.filter { store.dailyProgress($0) >= $0.goal }.count
        let wDone = weekly.filter { store.dailyProgress($0) >= $0.goal }.count
        let ready = store.claimableCount
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                RankEmblem(step: rank, size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(gc.isSignedIn ? gc.alias : store.profile.name).font(Theme.title(14)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        if let c = ProCatalog.charm(id: store.profile.charmID), store.ownsCharm(c) { CharmChip(charm: c, size: 16) }
                    }
                    Text(rank.name).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(rank.tierColor).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(L.f("home.level", lv.level)).font(Theme.body(10, .heavy)).foregroundStyle(.white)
                    Spacer()
                    Text("\(lv.into) / \(lv.needed) XP").font(Theme.num(9.5)).foregroundStyle(Theme.dim).environment(\.layoutDirection, .leftToRight)
                }
                NumberBar(value: Double(lv.into), total: Double(lv.needed), tint: Theme.teal)
                if let n = next {
                    Text(ar ? "الرتبة الجاية: \(n.name) · مستوى \(n.level)" : "Next: \(n.name) · Lv \(n.level)")
                        .font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Divider().overlay(Color.white.opacity(0.12))
            // today at a glance
            VStack(alignment: .leading, spacing: 4) {
                row(ar ? "تحديات اليوم" : "Today", "\(dDone)/\(daily.count)", Double(dDone), Double(daily.count), Theme.amber)
                row(ar ? "تحديات الأسبوع" : "This week", "\(wDone)/\(weekly.count)", Double(wDone), Double(weekly.count), Theme.magenta)
            }
            HStack(spacing: 5) {
                stat("trophy.fill", "\(store.profile.stats.wins)", L.t("stats.wins"))
                stat("water.waves", "\(store.profile.stats.bestWave)", L.t("stats.bestWave"))
                stat("scope", "\(store.profile.stats.accuracyPercent)%", L.t("stats.accuracy"))
            }
            Spacer(minLength: 0)
            Button { Haptics.shared.tap(); progress() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checklist")
                    Text(ar ? "التحديات والرتب" : "Challenges & ranks").lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    if ready > 0 { Text("\(ready)").font(Theme.body(11, .black)).foregroundStyle(.black).frame(width: 18, height: 18).background(Circle().fill(Theme.amber)) }
                }
                .font(Theme.body(11, .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 9).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("progressButton")
            if store.canSpin() {
                Button { spin() } label: {
                    Label(L.t("spin.ready"), systemImage: "gift.fill").font(Theme.body(11, .heavy))
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing)))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dailyBanner")
            }
        }
        .padding(10)
        .background(MenuPanel())
        .accessibilityIdentifier("homeProfile")
    }

    private func row(_ name: String, _ value: String, _ v: Double, _ t: Double, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name).font(Theme.body(10, .heavy)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(value).font(Theme.num(10)).foregroundStyle(tint).environment(\.layoutDirection, .leftToRight)
            }
            NumberBar(value: v, total: t, tint: tint)
        }
    }

    private func stat(_ sym: String, _ value: String, _ name: String) -> some View {
        VStack(spacing: 1) {
            Image(systemName: sym).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.teal)
            Text(value).font(Theme.num(12)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(name).font(Theme.body(8.5, .bold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
    }
}

/// The one action area: the ways to play, then PLAY.
struct HomePlayPanel: View {
    var play: () -> Void
    var body: some View {
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 6) {
            Text(ar ? "العب" : "PLAY").font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.teal)
            mode("scope", ar ? "فردي ضد الدرونات" : "Solo vs drones", ar ? "موجات، زعماء، 5 أطوار" : "Waves, bosses, 5 modes", Color(hex: 0xFF8A3D))
            mode("person.3.fill", ar ? "نفس الغرفة" : "Same room", ar ? "من 2 لـ 6 أصدقاء، بدون إنترنت" : "2-6 friends, no internet", Color(hex: 0xFF4F7B))
            mode("globe.asia.australia.fill", ar ? "أونلاين" : "Online", ar ? "لاعبين حقيقيين بـ Game Center" : "Real players via Game Center", Color(hex: 0x1FB2E6))
            Spacer(minLength: 4)
            Button(L.t("home.play")) { play() }
                .buttonStyle(PlayButtonStyle())
                .accessibilityIdentifier("playButton")
        }
        .padding(10)
        .background(MenuPanel())
    }

    private func mode(_ sym: String, _ title: String, _ sub: String, _ tint: Color) -> some View {
        Button { Haptics.shared.tap(); play() } label: {
            HStack(spacing: 8) {
                Image(systemName: sym).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(RoundedRectangle(cornerRadius: 8).fill(tint))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(Theme.body(11.5, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                    Text(ArabicText.westernDigits(sub)).font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Challenges & ranks

struct ProgressSheet: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Theme.navy.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text((ar ? "التحديات والرتب" : "Challenges & ranks").uppercased()).font(Theme.display(MenuMetrics.title)).foregroundStyle(.white)
                    Spacer()
                    CircleIconButton(symbol: "xmark") { dismiss() }.accessibilityIdentifier("closeSheet")
                }
                HStack(alignment: .top, spacing: 10) {
                    challengeColumn(ar ? "تحديات اليوم" : "TODAY", store.dailyChallenges, weekly: false)
                    challengeColumn(ar ? "تحديات الأسبوع" : "THIS WEEK", store.weeklyChallenges, weekly: true)
                    RanksColumn()
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
        }
        .coversBackdrop()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progressSheet")
    }

    private func challengeColumn(_ title: String, _ list: [DailyChallenge], weekly: Bool) -> some View {
        let ar = L.lang == .ar
        return VStack(alignment: .leading, spacing: 6) {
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
                VStack(spacing: 5) { ForEach(list) { c in ChallengeRow(c: c) } }
            }
            if weekly {
                Text(ar ? "تحدي النخبة يعطي صندوق إضافي." : "The elite challenge also gives a cache.").font(Theme.body(9.5)).foregroundStyle(Theme.dim)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MenuPanel())
    }
}

struct ChallengeRow: View {
    let c: DailyChallenge
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let p = store.dailyProgress(c)
        let done = p >= c.goal
        let claimed = store.isClaimed(c)
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top, spacing: 5) {
                Text(c.tier.name).font(.system(size: 8.5, weight: .black, design: .rounded)).foregroundStyle(.black)
                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(c.tier.color))
                Text(ArabicText.westernDigits(c.title)).font(Theme.body(10, .bold)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                NumberBar(value: Double(p), total: Double(c.goal), tint: done ? Theme.lime : c.tier.color)
                Text(c.progressText(p)).font(Theme.num(9.5)).foregroundStyle(done ? Theme.lime : Theme.dim).environment(\.layoutDirection, .leftToRight)
                    .fixedSize()
                Button {
                    if store.claimDaily(c) { SFX.shared.play(.cache); Haptics.shared.success() }
                } label: {
                    HStack(spacing: 2) {
                        if claimed { Image(systemName: "checkmark") } else { Text("✦\(c.reward)" + (c.cache > 0 ? " +📦" : "")) }
                    }
                    .font(Theme.num(10)).frame(minWidth: 52).padding(.vertical, 3)
                    .background(Capsule().fill(done && !claimed ? Theme.amber : Color.white.opacity(0.08)))
                    .foregroundStyle(done && !claimed ? Color.black : (claimed ? Theme.lime : Theme.dim))
                    .environment(\.layoutDirection, .leftToRight)
                }
                .buttonStyle(.plain)
                .disabled(!done || claimed)
                .accessibilityLabel(claimed ? (ar ? "تم الاستلام" : "Claimed") : (done ? (ar ? "استلم" : "Claim") : (ar ? "مو مكتمل" : "Not done")))
                .accessibilityIdentifier("daily_\(c.kind.rawValue)\(c.weekly ? "_w" : "")")
            }
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 9).fill(done && !claimed ? Theme.amber.opacity(0.1) : Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(done && !claimed ? Theme.amber.opacity(0.6) : .clear))
    }
}

private struct RanksColumn: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let cur = RankStep.current(level: lv.level)
        let next = RankStep.next(level: lv.level)
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 6) {
            Text(ar ? "الرتب" : "RANKS").font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal)
            // current rank + XP to the next one
            HStack(spacing: 8) {
                RankEmblem(step: cur, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cur.name).font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    if let n = next {
                        let need = Progression.xpToReach(level: n.level, from: store.profile.xp)
                        NumberBar(value: Double(Progression.totalXP(toLevel: n.level) - need - Progression.totalXP(toLevel: cur.level)),
                                  total: Double(Progression.totalXP(toLevel: n.level) - Progression.totalXP(toLevel: cur.level)), tint: n.tierColor)
                        Text(ar ? "باقي \(need) XP لـ \(n.name)" : "\(need) XP to \(n.name)").font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        Text(ar ? "أعلى رتبة!" : "Top rank!").font(Theme.body(10, .heavy)).foregroundStyle(Theme.amber)
                    }
                }
            }
            .padding(7)
            .background(RoundedRectangle(cornerRadius: 10).fill(cur.tierColor.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(cur.tierColor.opacity(0.7)))
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(RankStep.ladder) { r in
                            let have = lv.level >= r.level
                            HStack(spacing: 7) {
                                RankEmblem(step: r, size: 22, locked: !have)
                                Text(r.name).font(Theme.body(10.5, .heavy)).foregroundStyle(have ? .white : Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer(minLength: 2)
                                Text(L.f("home.level", r.level)).font(Theme.body(9.5, .bold)).foregroundStyle(Theme.dim).lineLimit(1)
                                if r.reward > 0 {
                                    Text("✦\(r.reward)").font(Theme.num(10)).foregroundStyle(have ? Theme.lime : Theme.amber)
                                        .frame(width: 48, alignment: .trailing).environment(\.layoutDirection, .leftToRight)
                                } else { Color.clear.frame(width: 48, height: 1) }
                            }
                            .padding(.horizontal, 6).padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 7).fill(r.id == cur.id ? cur.tierColor.opacity(0.18) : .clear))
                            .id(r.id)
                        }
                    }
                }
                .onAppear { proxy.scrollTo(cur.id, anchor: .center) }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MenuPanel())
    }
}

extension Progression {
    static func totalXP(toLevel l: Int) -> Int { l <= 1 ? 0 : (1..<l).reduce(0) { $0 + cost(for: $1) } }
    static func xpToReach(level l: Int, from xp: Int) -> Int { max(0, totalXP(toLevel: l) - xp) }
}

// MARK: - Daily wheel

struct DailySpinView: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var angle: Double = 0
    @State private var result: Int?
    @State private var note: String?
    @State private var spinning = false
    private let layout = WheelLayout(count: SpinReward.wheel.count, radius: 120)

    var body: some View {
        let n = SpinReward.wheel.count
        let ar = L.lang == .ar
        ZStack {
            ArenaBackdrop()
            HStack(spacing: 22) {
                ZStack {
                    ForEach(0..<n, id: \.self) { i in
                        let a0 = Double(i) * layout.sweep - 90, a1 = Double(i + 1) * layout.sweep - 90
                        let rare = SpinReward.rarity(i)
                        Path { p in
                            p.move(to: CGPoint(x: 120, y: 120))
                            p.addArc(center: CGPoint(x: 120, y: 120), radius: 118, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
                            p.closeSubpath()
                        }
                        .fill(rare == .common ? (i % 2 == 0 ? Theme.navy : Color(hex: 0x16306B)) : rare.color.opacity(0.32))
                        // labels stay upright while the wheel turns (counter-rotated by the same angle)
                        segmentLabel(SpinReward.wheel[i])
                            .rotationEffect(.degrees(-layout.centre(i) - angle))
                            .offset(y: -layout.labelRadius)
                            .rotationEffect(.degrees(layout.centre(i)))
                    }
                    Circle().strokeBorder(Theme.teal, lineWidth: 4)
                    Circle().fill(Theme.navy).frame(width: 40).overlay(Image(systemName: "sparkles").foregroundStyle(Theme.amber))
                }
                .frame(width: 240, height: 240)
                // the wheel always turns clockwise, in Arabic too (RTL mirrored it, so the pointer could land wrong)
                .environment(\.layoutDirection, .leftToRight)
                .rotationEffect(.degrees(angle))
                .overlay(alignment: .top) { Image(systemName: "arrowtriangle.down.fill").font(.system(size: 24)).foregroundStyle(.white).offset(y: -12) }
                .accessibilityIdentifier("spinWheel")

                VStack(alignment: .leading, spacing: 8) {
                    Text(L.t("spin.title").uppercased()).font(.system(size: 22, weight: .black, design: .rounded)).italic().foregroundStyle(.white)
                    Text(ar ? "لفة مجانية وحدة كل يوم. الجوائز الكبيرة نادرة، والهدايا أشياء حقيقية من اللعبة." : "One free spin a day. Big prizes are rare; gifts are real items from the game.")
                        .font(Theme.body(11)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    oddsTable
                    if let r = result {
                        HStack(spacing: 6) {
                            rewardIcon(SpinReward.wheel[r]).font(.system(size: 18))
                            Text(note ?? L.f("spin.won", SpinReward.wheel[r].label)).font(Theme.title(15)).foregroundStyle(Theme.teal).lineLimit(2).minimumScaleFactor(0.7)
                        }
                        .accessibilityIdentifier("spinResult")
                    }
                    if store.canSpin() || spinning {
                        Button(spinning ? L.t("spin.spinning") : L.t("spin.go")) { go() }
                            .buttonStyle(PlayButtonStyle(enabled: !spinning))
                            .disabled(spinning)
                            .accessibilityIdentifier("spinGo")
                    } else {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            let left = ResetClock.nextDaily(after: ctx.date).timeIntervalSince(ctx.date)
                            HStack(spacing: 6) {
                                Image(systemName: "clock")
                                Text((ar ? "اللفة الجاية بعد " : "Next spin in ") + ResetClock.format(left, ar: ar)).environment(\.layoutDirection, .leftToRight)
                            }
                            .font(Theme.body(14, .heavy)).foregroundStyle(.white.opacity(0.8))
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Parallelogram().fill(Color.white.opacity(0.15)))
                        }
                        .accessibilityIdentifier("spinCountdown")
                    }
                    Button(L.t("common.close")) { dismiss() }.font(Theme.body(13, .heavy)).foregroundStyle(.white)
                        .accessibilityIdentifier("closeSheet")
                }
                .frame(width: 300)
            }
        }
    }

    /// Every slice with its real chance (App Store guideline 3.1.1: odds shown).
    private var oddsTable: some View {
        let ar = L.lang == .ar
        return VStack(alignment: .leading, spacing: 3) {
            Text(ar ? "الاحتمالات" : "Odds").font(Theme.body(10, .heavy)).foregroundStyle(Theme.teal)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 3) {
                ForEach(0..<SpinReward.wheel.count, id: \.self) { i in
                    let r = SpinReward.wheel[i]
                    HStack(spacing: 4) {
                        rewardIcon(r).font(.system(size: 9, weight: .bold)).frame(width: 12)
                        Text(oddsName(r)).font(Theme.body(9.5, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Text(String(format: "%g%%", SpinReward.percent(i))).font(Theme.num(9.5)).foregroundStyle(SpinReward.rarity(i).color)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.25)))
        .accessibilityIdentifier("spinOdds")
    }

    private func oddsName(_ r: SpinReward) -> String {
        let ar = L.lang == .ar
        switch r {
        case .sparks(let n): return ar ? "\(n) شرارة" : "\(n) Sparks"
        case .xp(let n): return "\(n) XP"
        case .cache: return ar ? "صندوق" : "Cache"
        case .gift(let k): return k == .tracer ? (ar ? "هدية: لون طلقة" : "Gift: tracer") : (ar ? "هدية: شكل/تأثير" : "Gift: finish / effect")
        }
    }

    private func segmentLabel(_ r: SpinReward) -> some View {
        VStack(spacing: 1) {
            rewardIcon(r).font(.system(size: 14, weight: .bold))
            Text(segmentText(r)).font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1).fixedSize()
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func segmentText(_ r: SpinReward) -> String {
        switch r {
        case .sparks(let n): return "\(n)"
        case .xp(let n): return "\(n)"
        case .cache: return L.lang == .ar ? "صندوق" : "BOX"
        case .gift: return L.lang == .ar ? "هدية" : "GIFT"
        }
    }

    @ViewBuilder private func rewardIcon(_ r: SpinReward) -> some View {
        switch r {
        case .sparks: Image(systemName: "sparkles").foregroundStyle(Theme.goldHi)
        case .xp: Image(systemName: "bolt.fill").foregroundStyle(Theme.teal)
        case .cache: Image(systemName: "shippingbox.fill").foregroundStyle(Theme.magenta)
        case .gift: Image(systemName: "gift.fill").foregroundStyle(Theme.amber)
        }
    }

    private func go() {
        guard let i = store.spin() else { return }
        let won = store.lastSpinNote
        spinning = true
        result = nil
        SFX.shared.play(.drumDum)
        let target = layout.target(for: i, turns: 5)
        let start = angle.truncatingRemainder(dividingBy: 360)
        angle = start
        let duration = 3.2
        withAnimation(.timingCurve(0.15, 0.9, 0.25, 1, duration: duration)) { angle = target }
        for t in WheelTicks.times(from: start, to: target, sweep: layout.sweep, duration: duration) {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { SFX.shared.play(.drumTek, volume: 0.6); Haptics.shared.tap() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1) {
            spinning = false
            result = i
            note = won
            SFX.shared.play(.drumDum)
            SFX.shared.play(.cache)
            Haptics.shared.success()
        }
    }
}

// MARK: - Standings

struct RankingsView: View {
    var play: () -> Void = {}
    @EnvironmentObject var store: ProfileStore
    @ObservedObject var gc = GameCenter.shared
    @State private var mode: BoardMode = .waves
    @State private var weekly = false
    @State private var scope: GameCenter.Scope = .global
    @State private var rows: [GameCenter.Row]?
    @State private var loading = false
    private var ar: Bool { L.lang == .ar }

    enum BoardMode: String, CaseIterable, Identifiable {
        case waves, defend, timeAttack, bossRush, online
        var id: String { rawValue }
        var name: String {
            let ar = L.lang == .ar
            switch self {
            case .waves: return ar ? "الأمواج" : "Waves"
            case .defend: return ar ? "احمِ الزقورة" : "Defend"
            case .timeAttack: return ar ? "سباق الوقت" : "Time Attack"
            case .bossRush: return ar ? "تحدي الزعماء" : "Boss Rush"
            case .online: return ar ? "أونلاين" : "Online"
            }
        }
        var symbol: String {
            switch self {
            case .waves: return "water.waves"
            case .defend: return "shield.lefthalf.filled"
            case .timeAttack: return "timer"
            case .bossRush: return "flame.fill"
            case .online: return "globe.asia.australia.fill"
            }
        }
    }

    private var board: GCBoard {
        switch mode {
        case .waves: return weekly ? .wavesWeekly : .waves
        case .defend: return .defend
        case .timeAttack: return .timeAttack
        case .bossRush: return .bossRush
        case .online: return .online
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(BoardMode.allCases) { m in
                            Button { mode = m; Haptics.shared.tap() } label: { Label(m.name, systemImage: m.symbol) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: mode.symbol)
                            Text(mode.name).lineLimit(1)
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                        .font(Theme.body(12, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 12).frame(height: 30)
                        .background(Capsule().fill(Theme.gold))
                    }
                    .accessibilityIdentifier("rankModeMenu")
                    if mode == .waves {
                        toggle(ar ? "كل الوقت" : "All time", !weekly) { weekly = false }
                        toggle(ar ? "الأسبوع" : "Week", weekly) { weekly = true }
                    }
                    Spacer()
                    if gc.isSignedIn {
                        Menu {
                            Button(ar ? "العالم" : "Global") { scope = .global }
                            Button(ar ? "الأصدقاء" : "Friends") { scope = .friends }
                            Button(ar ? "حولي" : "Around me") { scope = .aroundMe }
                        } label: {
                            Label(scopeName, systemImage: "person.2.fill").font(Theme.body(11, .heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 10).frame(height: 28)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                        }
                        .accessibilityIdentifier("rankScopeMenu")
                    }
                }
                list
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(MenuPanel())
            sideCard.frame(width: 220).frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .task(id: "\(board.rawValue)|\(scope.rawValue)|\(gc.isSignedIn)") { await reload() }
        .accessibilityIdentifier("standings")
    }

    private var scopeName: String {
        switch scope {
        case .global: return ar ? "العالم" : "Global"
        case .friends: return ar ? "الأصدقاء" : "Friends"
        case .aroundMe: return ar ? "حولي" : "Around me"
        }
    }

    private func toggle(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button { a(); Haptics.shared.tap() } label: {
            Text(t).font(Theme.body(11, .heavy)).foregroundStyle(on ? .black : .white)
                .padding(.horizontal, 10).frame(height: 28)
                .background(Capsule().fill(on ? Theme.teal : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var list: some View {
        let entries: [(Int, String, String, Bool)] = {
            if let rows, gc.isSignedIn { return rows.map { ($0.rank, $0.name, $0.score, $0.me) } }
            return localRows.enumerated().map { ($0.offset + 1, store.profile.name, $0.element, true) }
        }()
        VStack(spacing: 0) {
            HStack {
                Text("#").frame(width: 32)
                Text(ar ? "اللاعب" : "PLAYER")
                Spacer()
                Text(ar ? "النتيجة" : "SCORE")
            }
            .font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim).padding(.horizontal, 10).padding(.bottom, 4)
            if loading {
                ProgressView().tint(Theme.gold).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if entries.isEmpty {
                emptyState
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) { ForEach(Array(entries.enumerated()), id: \.offset) { _, e in line(e.0, e.1, e.2, e.3) } }
                }
                if !gc.isSignedIn { signInStrip }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: mode.symbol).font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.teal)
            Text(ar ? "ماكو نتايج بعد بهذا النمط" : "No scores in this mode yet").font(Theme.body(14, .heavy)).foregroundStyle(.white)
            Text(ar ? "العب جولة وخلي اسمك أول واحد بالقائمة." : "Play a round and put your name at the top.").font(Theme.body(11)).foregroundStyle(Theme.dim)
            Button(L.t("home.play")) { play() }.buttonStyle(PlayButtonStyle()).frame(width: 180)
                .accessibilityIdentifier("standingsPlay")
            if !gc.isSignedIn { signInStrip.frame(maxWidth: 360) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var signInStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "gamecontroller.fill").foregroundStyle(Theme.teal)
            Text(ar ? "سجّل بـ Game Center حتى تشوف الترتيب العالمي" : "Sign in to Game Center for world rankings").font(Theme.body(10.5, .semibold)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button(ar ? "تسجيل الدخول" : "Sign in") { gc.signIn() }
                .font(Theme.body(11, .heavy)).foregroundStyle(.black)
                .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(Theme.teal))
                .accessibilityIdentifier("gcSignInRankings")
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
    }

    private var sideCard: some View {
        let lv = Progression.level(for: store.profile.xp).level
        let rank = RankStep.current(level: lv)
        let st = store.profile.stats
        let got = store.profile.achievements.count
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                PlayerAvatar(size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(gc.isSignedIn ? gc.alias : store.profile.name).font(Theme.body(13, .heavy)).foregroundStyle(.white).lineLimit(1)
                    Text(rank.name).font(Theme.body(10, .heavy)).foregroundStyle(rank.tierColor).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Text(ar ? "أفضل نتايجك" : "Your bests").font(Theme.body(10, .heavy)).foregroundStyle(Theme.teal)
            best("water.waves", L.t("stats.bestWave"), "\(st.bestWave)")
            best("star.fill", ar ? "أعلى نقاط" : "Best score", "\(st.bestScore)")
            best("shield.lefthalf.filled", ar ? "احمِ الزقورة" : "Defend", store.profile.modeBest["defend"].map { "\($0)" } ?? "—")
            best("timer", ar ? "سباق الوقت" : "Time Attack", store.profile.modeBest["timeAttack"].map { "\($0)" } ?? "—")
            best("trophy.fill", L.t("stats.wins"), "\(st.wins)")
            Spacer(minLength: 0)
            Button {
                if gc.isSignedIn { gc.showDashboard(nil) } else { gc.signIn() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "rosette")
                    Text(ar ? "الإنجازات" : "Achievements")
                    Spacer(minLength: 0)
                    Text("\(got)/\(Achievement.all.count)").font(Theme.num(11)).environment(\.layoutDirection, .leftToRight)
                }
                .font(Theme.body(11.5, .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.teal.opacity(0.2)))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.teal.opacity(0.7)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("gcDashboard")
        }
        .padding(10)
        .background(MenuPanel())
    }

    private func best(_ sym: String, _ name: String, _ v: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: sym).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.teal).frame(width: 16)
            Text(name).font(Theme.body(10.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1)
            Spacer(minLength: 2)
            Text(v).font(Theme.num(12)).foregroundStyle(.white).environment(\.layoutDirection, .leftToRight)
        }
    }

    private func reload() async {
        guard gc.isSignedIn else { rows = nil; return }
        loading = true
        let r = await gc.load(board, scope: scope)
        await MainActor.run { rows = r; loading = false }
    }

    private var localRows: [String] {
        let m: SoloModeKind
        switch mode {
        case .defend: m = .defend
        case .timeAttack: m = .timeAttack
        case .bossRush: m = .bossRush
        case .online: return store.profile.modeWins["_online"].map { [ar ? "\($0) ساحة" : "\($0) arenas"] } ?? []
        case .waves: m = .waves
        }
        var runs = store.profile.runs.filter { $0.modeKind == m }
        if mode == .waves && weekly { let wk = ResetClock.weekKey(Date()); runs = runs.filter { ResetClock.weekKey($0.date) == wk } }
        if m == .bossRush {
            return runs.sorted { ProfileStore.rushRank($0) > ProfileStore.rushRank($1) }.prefix(20).map { r in
                (r.won == true ? r.seconds.map { SoloModeMenu.clock($0) } : nil) ?? "\(r.wave)/5" }
        }
        return runs.sorted { $0.score > $1.score }.prefix(20).map { "\($0.score)" }
    }

    private func line(_ rank: Int, _ name: String, _ score: String, _ me: Bool) -> some View {
        HStack(spacing: 10) {
            Text("\(rank)").font(Theme.num(14)).foregroundStyle(rank <= 3 ? Theme.amber : Theme.dim).frame(width: 32)
            Circle().fill(me ? Theme.teal : Color.white.opacity(0.2)).frame(width: 22, height: 22)
                .overlay(Text(String(name.prefix(1)).uppercased()).font(Theme.body(11, .black)).foregroundStyle(.black))
            Text(name).font(Theme.body(12.5, .heavy)).foregroundStyle(me ? Theme.teal : .white).lineLimit(1)
            Spacer()
            Text(score).font(Theme.num(14)).foregroundStyle(.white).environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(me ? Theme.lapis.opacity(0.35) : Color.white.opacity(0.04)))
    }
}

/// Fades the ends of a horizontal strip so a cut-off card reads as "scroll for more".
struct EdgeFade: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                               .init(color: .black, location: 0.96), .init(color: .clear, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
    }
}
