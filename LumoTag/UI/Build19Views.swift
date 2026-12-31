import SwiftUI

// Build 19 menus: tidy Home cards, Challenges & Ranks, the daily wheel with gifts, Standings, and the reorganised
// Store (Featured · Pro · Finishes · Tracers · Hit effects · Charms · Rewards · Babylon Shop). Same build-8 look.

// MARK: - Small pieces

struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 9, weight: .bold, design: .default))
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

/// Rank badge (build 20: the illustrated medal, see RankMedal).
struct RankEmblem: View {
    let step: RankStep
    var size: CGFloat = 30
    var locked = false
    var body: some View { RankMedal(step: step, size: size, locked: locked) }
}

struct CharmChip: View {
    let charm: Charm
    var size: CGFloat = 22
    var body: some View {
        // build 22: the charm's own drawn emblem on an enamel medallion (was an SF Symbol placeholder)
        EmblemCanvas(art: EmblemArt.id(for: charm), hex: charm.hex)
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
                // build 20: your avatar in your frame (rank medal when none is chosen)
                ZStack {
                    if let av = store.equippedLook(.avatar) { AvatarArt(look: av, size: 32) } else { RankEmblem(step: rank, size: 34) }
                    if let fr = store.equippedLook(.frame) { FrameArt(look: fr, size: 42) }
                }
                .frame(width: 42, height: 42)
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
                    Text(XPText25.line(level: lv.level, into: lv.into, needed: lv.needed)).font(Theme.num(9.5)).foregroundStyle(Theme.dim).environment(\.layoutDirection, .leftToRight)
                }
                NumberBar(value: XPText25.frac(level: lv.level, into: lv.into, needed: lv.needed), total: 1, tint: Theme.teal)
                if let n = next {
                    Text(ar ? "الرتبة الجاية: \(n.name) · مستوى \(n.level)" : L.trf("Next: {0} · Lv {1}", "\(n.name)", "\(n.level)"))
                        .font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Divider().overlay(Color.white.opacity(0.12))
            // today at a glance
            VStack(alignment: .leading, spacing: 4) {
                row(ar ? "تحديات اليوم" : L.tr("Today"), "\(dDone)/\(daily.count)", Double(dDone), Double(daily.count), Theme.amber)
                row(ar ? "تحديات الأسبوع" : L.tr("This week"), "\(wDone)/\(weekly.count)", Double(wDone), Double(weekly.count), Theme.magenta)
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
                    Text(ar ? "التحديات والرتب" : L.tr("Challenges & ranks")).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    if ready > 0 { Text("\(ready)").font(Theme.body(11, .black)).foregroundStyle(.black).frame(width: 18, height: 18).background(Circle().fill(Theme.amber)) }
                }
                .font(Theme.body(11, .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 9).frame(height: 32)
                .background(ChamferRect33(cut: 3).fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("progressButton")
            if store.canSpin() {
                Button { spin() } label: {
                    Label(L.t("spin.ready"), systemImage: "gift.fill").font(Theme.body(11, .heavy))
                        .frame(maxWidth: .infinity).frame(height: 30)
                        .background(ChamferRect33(cut: 3).fill(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing)))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dailyBanner")
            }
        }
        .padding(10)
        .background {
            ZStack {
                MenuPanel()
                // build 20: the chosen player-card background, dimmed so the text stays readable
                if let bg = store.equippedLook(.background) {
                    BackgroundArt(look: bg).opacity(0.45).clipShape(ChamferRect33(cut: 3.6))
                }
            }
        }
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
        .background(ChamferRect33(cut: 3).fill(Color.white.opacity(0.05)))
    }
}

// build 24: HomePlayPanel moved to Build24Views.swift (mode groups, two-line subtitles)

// MARK: - Challenges & ranks: build 20 version in Build20Progress.swift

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
    // build 28: livelier spin — pointer flick on every tick, glow while it turns, celebration / near miss
    @State private var pointerKick = 0.0
    @State private var outcome: SpinOutcome28?
    @State private var celebrate = 0
    @State private var flying = false
    @State private var shownSparks: Int?
    @State private var counterBump = false
    /// Build 36: the prize card (also shown when the sheet was closed mid-spin and opened again).
    @State private var reveal = false
    @State private var revealBefore: Int?

    init() {}
    /// Snapshot tests: open on a finished spin (slice index) with its celebration / near-miss line.
    init(demoResult i: Int, reveal: Bool = false) {
        _reveal = State(initialValue: reveal)   // build 36: snapshot of the prize card
        _result = State(initialValue: i)
        _outcome = State(initialValue: SpinOutcome28.of(i))
        _celebrate = State(initialValue: SpinOutcome28.of(i) == .bigWin ? 1 : 0)
        _angle = State(initialValue: WheelLayout(count: SpinReward.wheel.count, radius: 120).target(for: i, turns: 0))
    }

    var body: some View {
        let n = SpinReward.wheel.count
        let ar = L.lang == .ar
        ZStack {
            ArenaBackdrop()
            // build 28: Sparks counter (the reward flies into it)
            VStack {
                HStack {
                    Spacer()
                    HStack(spacing: 5) {
                        SparkIcon36(size: 17)
                        Text("\(shownSparks ?? store.profile.sparks)").font(Theme.num(15)).foregroundStyle(.white).monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .overlay(Capsule().strokeBorder(Theme.goldHi.opacity(counterBump ? 1 : 0.35), lineWidth: counterBump ? 2 : 1))
                    .scaleEffect(counterBump ? 1.18 : 1)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("spinSparksCounter")
                }
                Spacer()
            }
            .padding(.top, 14).padding(.trailing, 22)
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
                        .fill(rare == .common ? (i % 2 == 0 ? Theme.navy : Color(hex: 0x19191D)) : Color(hex: Obsidian33.gold).opacity(0.10 + 0.09 * Double(rare.rawValue)))   // build 33: stone slices, rarer = more gold
                        // labels stay upright while the wheel turns (counter-rotated by the same angle)
                        segmentLabel(SpinReward.wheel[i])
                            .rotationEffect(.degrees(-layout.centre(i) - angle))
                            .offset(y: -layout.labelRadius)
                            .rotationEffect(.degrees(layout.centre(i)))
                    }
                    Circle().strokeBorder(Theme.teal, lineWidth: 4)
                    Circle().fill(Theme.navy).frame(width: 40).overlay(SparkIcon36(size: 20, glow: true))
                }
                .frame(width: 240, height: 240)
                // the wheel always turns clockwise, in Arabic too (RTL mirrored it, so the pointer could land wrong)
                .environment(\.layoutDirection, .leftToRight)
                .rotationEffect(.degrees(angle))
                .background(Circle().fill(Theme.amber.opacity(spinning ? 0.35 : 0)).blur(radius: 22).frame(width: 270, height: 270))
                .overlay(alignment: .top) {
                    Image(systemName: "arrowtriangle.down.fill").font(.system(size: 26)).foregroundStyle(.white)
                        .shadow(color: Theme.amber, radius: spinning ? 6 : 0)
                        .rotationEffect(.degrees(pointerKick), anchor: .top)
                        .offset(y: -12)
                }
                .overlay { if outcome == .bigWin && celebrate > 0 { SpinBurst28(key: celebrate) } }
                .accessibilityIdentifier("spinWheel")

                VStack(alignment: .leading, spacing: 8) {
                    Text(L.t("spin.title").uppercased()).font(Obsidian33.serif(22, .semibold)).foregroundStyle(.white)
                    Text(ar ? "لفة مجانية وحدة كل يوم. الجوائز الكبيرة نادرة، والهدايا أشياء حقيقية من اللعبة." : L.tr("One free spin a day. Big prizes are rare; gifts are real items from the game."))
                        .font(Theme.body(11)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    oddsTable
                    if let r = result {
                        VStack(alignment: .leading, spacing: 3) {
                            if outcome == .bigWin {
                                Text(ar ? "فوز كبير!" : L.tr("BIG WIN!")).font(Obsidian33.serif(20, .semibold))
                                    .foregroundStyle(Theme.goldHi).shadow(color: Theme.amber, radius: 8)
                                    .accessibilityIdentifier("spinBigWin")
                            }
                            HStack(spacing: 6) {
                                rewardIcon(SpinReward.wheel[r], size: 18).font(.system(size: 18))
                                Text(note ?? L.f("spin.won", SpinReward.wheel[r].label)).font(Theme.title(15)).foregroundStyle(Theme.teal).lineLimit(2).minimumScaleFactor(0.7)
                            }
                            if case .nearMiss(let j)? = outcome {
                                Text(ar ? "قريبة! «\(oddsName(SpinReward.wheel[j]))» كانت جنبها. جرّب باچر." : L.trf("So close! {0} was right next to it. Try again tomorrow.", oddsName(SpinReward.wheel[j])))
                                    .font(Theme.body(11, .bold)).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                                    .accessibilityIdentifier("spinNearMiss")
                            }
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
                                Text((ar ? "اللفة الجاية بعد " : L.tr("Next spin in ")) + ResetClock.format(left, ar: ar)).environment(\.layoutDirection, .leftToRight)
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
            // build 28: the reward flies from the wheel into the Sparks counter
            if flying, let r = result {
                GeometryReader { g in
                    rewardIcon(SpinReward.wheel[r], size: 30).font(.system(size: 30, weight: .bold))
                        .shadow(color: Theme.goldHi, radius: 10)
                        .modifier(FlyToCorner28(size: g.size))
                }
                .allowsHitTesting(false)
            }
            if reveal, let r = result {
                SpinReveal36(reward: SpinReward.wheel[r], note: note, big: outcome == .bigWin) { collect() }
                    .transition(.opacity)
                    .zIndex(5)
            }
        }
        .interactiveDismissDisabled(spinning || reveal)
        .onAppear(perform: restoreToday)
    }

    /// Build 36: today's spin is remembered, so the wheel opens on the slice it landed on (not on a slice edge) and an
    /// unseen prize is revealed even if the sheet was closed during the spin.
    private func restoreToday() {
        guard result == nil, !spinning, !store.canSpin(), let e = SpinMemory36.today(Progression.dayKey(Date())),
              e.index >= 0, e.index < SpinReward.wheel.count else { return }
        result = e.index
        note = e.note
        outcome = SpinOutcome28.of(e.index)
        angle = layout.target(for: e.index, turns: 0)
        if !e.seen { reveal = true; revealBefore = nil }
    }

    /// Collect: close the card, count the Sparks up in the counter, remember it was seen.
    private func collect() {
        SpinMemory36.markSeen()
        withAnimation(.easeOut(duration: 0.2)) { reveal = false }
        let to = store.profile.sparks
        let from = revealBefore ?? to
        revealBefore = nil
        guard to != from else { shownSparks = nil; return }
        let steps = 18
        for k in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04 * Double(k)) {
                shownSparks = from + (to - from) * k / steps
                if k == steps {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { counterBump = true }
                    SFX.shared.play(.perk, volume: 0.5)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { withAnimation { counterBump = false }; shownSparks = nil }
                }
            }
        }
    }

    /// Every slice with its real chance (App Store guideline 3.1.1: odds shown).
    private var oddsTable: some View {
        let ar = L.lang == .ar
        return VStack(alignment: .leading, spacing: 3) {
            Text(ar ? "الاحتمالات" : L.tr("Odds")).font(Theme.body(10, .heavy)).foregroundStyle(Theme.teal)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 3) {
                ForEach(0..<SpinReward.wheel.count, id: \.self) { i in
                    let r = SpinReward.wheel[i]
                    HStack(spacing: 4) {
                        rewardIcon(r, size: 11).font(.system(size: 9, weight: .bold)).frame(width: 12)
                        Text(oddsName(r)).font(Theme.body(9.5, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Text(String(format: "%g%%", SpinReward.percent(i))).font(Theme.num(9.5)).foregroundStyle(SpinReward.rarity(i).color)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
        }
        .padding(7)
        .background(ChamferRect33(cut: 3).fill(Color.black.opacity(0.25)))
        .accessibilityIdentifier("spinOdds")
    }

    private func oddsName(_ r: SpinReward) -> String {
        let ar = L.lang == .ar
        switch r {
        case .sparks(let n): return ar ? "\(n) شرارة" : L.trf("{0} Sparks", "\(n)")
        case .xp(let n): return "\(n) XP"
        case .cache: return ar ? "صندوق" : L.tr("Cache")
        case .gift(let k): return k == .tracer ? (ar ? "هدية: لون طلقة" : L.tr("Gift: tracer")) : (ar ? "هدية: شكل/تأثير" : L.tr("Gift: finish / effect"))
        }
    }

    private func segmentLabel(_ r: SpinReward) -> some View {
        VStack(spacing: 1) {
            rewardIcon(r, size: 17).font(.system(size: 14, weight: .bold))
            Text(segmentText(r)).font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1).fixedSize()
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func segmentText(_ r: SpinReward) -> String {
        switch r {
        case .sparks(let n): return "\(n)"
        case .xp(let n): return "\(n)"
        case .cache: return L.lang == .ar ? "صندوق" : L.tr("BOX")
        case .gift: return L.lang == .ar ? "هدية" : L.tr("GIFT")
        }
    }

    @ViewBuilder private func rewardIcon(_ r: SpinReward, size: CGFloat = 14) -> some View {
        switch r {
        case .sparks: SparkIcon36(size: size)   // build 36: the one Sparks gem
        case .xp: Image(systemName: "bolt.fill").foregroundStyle(Theme.teal)
        case .cache: Image(systemName: "shippingbox.fill").foregroundStyle(Theme.magenta)
        case .gift: Image(systemName: "gift.fill").foregroundStyle(Theme.amber)
        }
    }

    private func go() {
        let before = store.profile.sparks
        guard let i = store.spin() else { return }
        let won = store.lastSpinNote
        SpinMemory36.save(.init(day: Progression.dayKey(Date()), index: i, note: won, seen: false))
        let o = SpinOutcome28.of(i)
        spinning = true
        result = nil
        outcome = nil
        shownSparks = before
        SFX.shared.play(.drumDum)
        Haptics.shared.heavy()
        let target = layout.target(for: i, turns: SpinOutcome28.turns)
        let start = angle.truncatingRemainder(dividingBy: 360)
        angle = start
        let duration = SpinOutcome28.duration
        let creep = SpinOutcome28.creep(o, sweep: layout.sweep)
        // long ease-out: fast start, the last slices crawl past the pointer (a near miss creeps on toward the rare
        // slice, then settles back onto the real one)
        withAnimation(.timingCurve(0.15, 0.9, 0.25, 1, duration: duration)) { angle = target + creep }
        if creep > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) { angle = target }
            }
        }
        for t in WheelTicks.times(from: start, to: target + creep, sweep: layout.sweep, duration: duration) {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                SFX.shared.play(.spinTick, volume: 0.7)
                Haptics.shared.tap()
                pointerKick = -16
                withAnimation(.spring(response: 0.16, dampingFraction: 0.45)) { pointerKick = 0 }
            }
        }
        let end = duration + (creep > 0 ? 0.6 : 0.1)
        DispatchQueue.main.asyncAfter(deadline: .now() + end) {
            spinning = false
            result = i
            note = won
            outcome = o
            if o == .bigWin { celebrate += 1 }
            if case .nearMiss = o { SFX.shared.play(.spinMiss, volume: 0.6) }
            // build 36: a prize card with Collect (the card plays the win sound + haptic); the counter counts up on Collect
            revealBefore = before
            withAnimation(.easeOut(duration: 0.2)) { reveal = true }
        }
    }
}

/// Build 28: confetti / light burst around the wheel on a big win.
struct SpinBurst28: View {
    var key: Int
    @State private var t: CGFloat = 0
    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.goldHi.opacity(Double(1 - t)), lineWidth: 6 * (1 - t) + 1)
                .frame(width: 240 + 160 * t, height: 240 + 160 * t)
            ForEach(0..<28, id: \.self) { k in
                let a = Double(k) / 28 * 2 * .pi
                let r = 120 + 140 * t * CGFloat(0.7 + Double(k % 4) * 0.12)
                ChamferRect33(cut: 0.9)
                    .fill([Theme.goldHi, Theme.amber, Theme.teal, Theme.magenta, Color.white][k % 5])
                    .frame(width: 6, height: 11)
                    .rotationEffect(.degrees(Double(k) * 37 + Double(t) * 360))
                    .offset(x: CGFloat(cos(a)) * r, y: CGFloat(sin(a)) * r + 60 * t * t)
                    .opacity(Double(1 - t))
            }
        }
        .allowsHitTesting(false)
        .id(key)
        .onAppear { t = 0; withAnimation(.easeOut(duration: 1.6)) { t = 1 } }
    }
}

/// Build 28: moves a view from the wheel centre to the top-right Sparks counter, shrinking on the way.
struct FlyToCorner28: ViewModifier {
    var size: CGSize
    @State private var go = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(go ? 0.45 : 1.3)
            .position(x: go ? size.width - 70 : size.width / 2 - 160, y: go ? 30 : size.height / 2)
            .onAppear { withAnimation(.easeIn(duration: 0.7)) { go = true } }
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
            case .waves: return ar ? "الأمواج" : L.tr("Waves")
            case .defend: return ar ? "احمِ الزقورة" : L.tr("Defend")
            case .timeAttack: return ar ? "سباق الوقت" : L.tr("Time Attack")
            case .bossRush: return ar ? "تحدي الزعماء" : L.tr("Boss Rush")
            case .online: return ar ? "أونلاين" : L.tr("Online")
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
                        ForEach(BoardMode.allCases.filter { $0 != .online }) { m in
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
                        toggle(ar ? "كل الوقت" : L.tr("All time"), !weekly) { weekly = false }
                        toggle(ar ? "الأسبوع" : L.tr("Week"), weekly) { weekly = true }
                    }
                    Spacer()
                    if gc.isSignedIn {
                        Menu {
                            Button(ar ? "العالم" : L.tr("Global")) { scope = .global }
                            Button(ar ? "الأصدقاء" : L.tr("Friends")) { scope = .friends }
                            Button(ar ? "حولي" : L.tr("Around me")) { scope = .aroundMe }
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
        case .global: return ar ? "العالم" : L.tr("Global")
        case .friends: return ar ? "الأصدقاء" : L.tr("Friends")
        case .aroundMe: return ar ? "حولي" : L.tr("Around me")
        }
    }

    private func toggle(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button { a(); Haptics.shared.tap() } label: {
            Text(t).font(Theme.body(11, .heavy))
                .padding(.horizontal, 10).frame(height: 28)
                .obsidianSelect33(on)   // build 33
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
                Text(ar ? "اللاعب" : L.tr("PLAYER"))
                Spacer()
                Text(ar ? "النتيجة" : L.tr("SCORE"))
            }
            .font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim).padding(.horizontal, 10).padding(.bottom, 4)
            if loading {
                ProgressView().tint(Theme.gold).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if entries.isEmpty {
                emptyState
            } else {
                // build 36: top three on a podium, the rest as rows; few players = an inviting strip, not an empty box
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 6) {
                        StandingsPodium36(entries: Array(entries.prefix(3)))
                            .padding(.horizontal, 12).padding(.top, 2)
                        let rest = Array(entries.dropFirst(3))
                        ForEach(Array(rest.enumerated()), id: \.offset) { _, e in line(e.0, e.1, e.2, e.3) }
                        if entries.count < 6 { inviteStrip }
                    }
                    .padding(.bottom, 10)
                }
                .mask(ScrollFade())
                if !gc.isSignedIn { signInStrip }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Build 36: an engraved invite under a short board.
    private var inviteStrip: some View {
        HStack(spacing: 10) {
            Cuneiform35(seed: 7, edgeTrailing: true).frame(width: 22, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(weekly ? (ar ? "كون الأول هالأسبوع" : L.tr("Be the first this week")) : (ar ? "كون الأول بالعالم" : L.tr("Climb to the top")))
                    .font(Obsidian33.serif(13, .semibold)).foregroundStyle(Color(hex: Obsidian33.goldHi)).lineLimit(1).minimumScaleFactor(0.7)
                Text(ar ? "كل جولة تحسب. العب وخلي اسمك فوق." : L.tr("Every run counts. Play and put your name up here."))
                    .font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(2).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Button(L.t("home.play")) { play() }
                .font(Theme.body(11, .heavy)).foregroundStyle(Color(hex: Obsidian33.goldHi))
                .padding(.horizontal, 12).frame(height: 28)
                .background(ChamferRect33(cut: 4).fill(Color.black.opacity(0.45)))
                .overlay(ChamferRect33(cut: 4).strokeBorder(Obsidian33.line, lineWidth: 1))
                .buttonStyle(.plain)
                .accessibilityIdentifier("standingsInvitePlay")
        }
        .padding(8)
        .background(ChamferRect33(cut: 4).fill(Color.white.opacity(0.035)))
        .overlay(ChamferRect33(cut: 4).strokeBorder(Obsidian33.lineFaint, lineWidth: 1))
        .accessibilityIdentifier("standingsInvite")
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            StandingsPodium36(entries: []).frame(maxWidth: 360)
            Text(ar ? "ماكو نتايج بعد بهذا النمط" : L.tr("No scores in this mode yet")).font(Obsidian33.serif(15, .semibold)).foregroundStyle(.white)
            Text(ar ? "العب جولة وخلي اسمك أول واحد بالقائمة." : L.tr("Play a round and put your name at the top.")).font(Theme.body(11)).foregroundStyle(Theme.dim)
            Button(L.t("home.play")) { play() }.buttonStyle(PlayButtonStyle()).frame(width: 180)
                .accessibilityIdentifier("standingsPlay")
            if !gc.isSignedIn { signInStrip.frame(maxWidth: 360) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var signInStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "gamecontroller.fill").foregroundStyle(Theme.teal)
            Text(ar ? "سجّل بـ Game Center حتى تشوف الترتيب العالمي" : L.tr("Sign in to Game Center for world rankings")).font(Theme.body(10.5, .semibold)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button(ar ? "تسجيل الدخول" : L.tr("Sign in")) { gc.signIn() }
                .font(Theme.body(11, .heavy)).foregroundStyle(.black)
                .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(Theme.teal))
                .accessibilityIdentifier("gcSignInRankings")
        }
        .padding(8)
        .background(ChamferRect33(cut: 3.6).fill(Color.white.opacity(0.06)))
    }

    private var sideCard: some View {
        let lv = Progression.level(for: store.profile.xp).level
        let rank = RankStep.current(level: lv)
        let got = store.profile.achievements.count
        // build 36: bests from the saved runs too (the board showed 550 pts while "Best score" said 0)
        let b = StandingsBests36.of(store.profile)
        let myRank: Int? = {
            if let rows, gc.isSignedIn { return rows.first { $0.me }?.rank }
            return localRows.isEmpty ? nil : 1
        }()
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 9) {
                ZStack {
                    if gc.avatar != nil { PlayerAvatar(size: 44) } else { RankEmblem(step: rank, size: 46) }
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(gc.isSignedIn ? gc.alias : store.profile.name).font(Theme.body(13, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(rank.name).font(Theme.body(10, .heavy)).foregroundStyle(rank.tierColor).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(ar ? "مركزك" : L.tr("Your place")).font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim).lineLimit(1)
                Spacer(minLength: 2)
                Text(myRank.map { "#\($0)" } ?? "—").font(Obsidian33.serif(20, .semibold)).goldText33()
                    .environment(\.layoutDirection, .leftToRight)
                Text(mode.name).font(Theme.body(9, .bold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(ChamferRect33(cut: 3).fill(Color.white.opacity(0.05)))
            .accessibilityIdentifier("standingsPlace")
            Text(ar ? "أفضل نتايجك" : L.tr("Your bests")).font(Theme.body(10, .heavy)).foregroundStyle(Theme.teal)
            best("water.waves", L.t("stats.bestWave"), "\(b.bestWave)")
            best("star.fill", ar ? "أعلى نقاط" : L.tr("Best score"), "\(b.bestScore)")
            best("shield.lefthalf.filled", ar ? "احمِ الزقورة" : L.tr("Defend"), b.defend.map { "\($0)" } ?? "—")
            best("timer", ar ? "سباق الوقت" : L.tr("Time Attack"), b.timeAttack.map { "\($0)" } ?? "—")
            best("flame.fill", ar ? "تحدي الزعماء" : L.tr("Boss Rush"), b.bossRushWave.map { "\($0)/5" } ?? "—")
            if b.recentWaves.count >= 2 {
                Text(ar ? "آخر جولات الأمواج" : L.tr("Last Waves runs")).font(Theme.body(9, .heavy)).foregroundStyle(Theme.dim)
                MiniBars36(values: b.recentWaves)
            }
            Spacer(minLength: 0)
            Button {
                if gc.isSignedIn { gc.showDashboard(nil) } else { gc.signIn() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "rosette")
                    Text(ar ? "الإنجازات" : L.tr("Achievements")).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("\(got)/\(Achievement.all.count)").font(Theme.num(11)).environment(\.layoutDirection, .leftToRight)
                }
                .font(Theme.body(11.5, .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 10).frame(height: 32)
                .background(ChamferRect33(cut: 3).fill(Theme.teal.opacity(0.2)))
                .overlay(ChamferRect33(cut: 3).strokeBorder(Theme.teal.opacity(0.7)))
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
        case .online: return store.profile.modeWins["_online"].map { [ar ? "\($0) ساحة" : L.trf("{0} arenas", "\($0)")] } ?? []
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
            PodiumMedal36(place: min(rank, 4), me: me, name: name, size: 24)   // build 36: emblem, not a letter dot
            Text(name).font(Theme.body(12.5, .heavy)).foregroundStyle(me ? Theme.teal : .white).lineLimit(1)
            Spacer()
            Text(score).font(Theme.num(14)).foregroundStyle(.white).environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(ChamferRect33(cut: 3).fill(me ? Theme.lapis.opacity(0.35) : Color.white.opacity(0.04)))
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
