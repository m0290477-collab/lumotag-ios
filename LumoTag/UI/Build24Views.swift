import SwiftUI

// MARK: - Build 24: coloured names (level tier + PRO)

/// A player's name in their tier colour (top tiers shimmer gold / lapis), with the PRO badge when they own a Pro pack.
struct TierName: View {
    var name: String
    var tier: NameTier
    var pro: Bool = false
    var size: CGFloat = 14
    var bot: Bool = false
    @State private var phase: CGFloat = -1

    var body: some View {
        HStack(spacing: 4) {
            if bot {
                Image(systemName: "cpu").font(.system(size: size * 0.75, weight: .bold)).foregroundStyle(Color(hex: 0x9AA6B8))
                Text(name).font(Theme.title(size)).foregroundStyle(Color(hex: 0x9AA6B8)).lineLimit(1).minimumScaleFactor(0.6)
                BotTag()
            } else {
                text
                if pro { ProBadge() }
            }
        }
    }

    @ViewBuilder private var text: some View {
        let base = Text(name).font(Theme.title(size)).lineLimit(1).minimumScaleFactor(0.6)
        if tier.animated && !MotionRule.current && !SnapshotEnv.active {
            base.foregroundStyle(Color(hex: tier.hex))
                .overlay {
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, Color(hex: 0x4F7BFF).opacity(0.9), .white.opacity(0.9), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.6)
                            .offset(x: phase * g.size.width)
                    }
                    .mask(base)
                }
                .onAppear { withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { phase = 1.4 } }
        } else {
            base.foregroundStyle(Color(hex: tier.hex))
        }
    }
}

/// "BOT" tag beside every robot name (robots are never shown as real players).
struct BotTag: View {
    var body: some View {
        Text("BOT").font(.system(size: 8.5, weight: .black, design: .rounded)).foregroundStyle(.black)
            .padding(.horizontal, 4).padding(.vertical, 1)
            .background(Capsule().fill(Color(hex: 0x9AA6B8)))
            .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Build 24: match HUD pieces

/// Top panel for training / robot modes: mode name, clock, the mode's own line and progress bars (you vs robots).
struct ArenaTopPanel: View {
    var hud: SoloGame.HUD
    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                Text(hud.arenaTitle ?? "").font(Theme.title(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                if hud.timeLeft > 0 && hud.timeLeft < 3000 {
                    Label(SoloModeMenu.clock(Double(hud.timeLeft)), systemImage: "timer").font(Theme.body(12, .heavy))
                        .foregroundStyle(hud.timeLeft <= 10 ? Theme.magenta : Theme.amber)
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
            if let line = hud.arenaLine {
                Text(line).font(Theme.body(11, .heavy)).foregroundStyle(Theme.amber).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("arenaLine")
            }
            if let a = hud.arenaFrac {
                HStack(spacing: 4) {
                    bar(a, Theme.cyan)
                    if let b = hud.arenaFracB { bar(b, Color(hex: 0xFF4A4A)) }
                }
                .frame(width: 200)
            }
            if let r = hud.respawnIn {
                Text(L.lang == .ar ? "ترجع بعد \(r)" : L.trf("Back in {0}", "\(r)")).font(Theme.body(11, .heavy)).foregroundStyle(Theme.magenta)
            }
        }
        .accessibilityIdentifier("arenaPanel")
    }

    private func bar(_ v: Double, _ c: Color) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.15))
                Capsule().fill(c).frame(width: g.size.width * CGFloat(max(0, min(1, v))))
            }
        }
        .frame(height: 6)
    }
}

/// "Pick up" button for a floor weapon you are near / looking at.
struct PickupPrompt: View {
    var name: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").font(.system(size: 13, weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(L.lang == .ar ? "شيل" : L.tr("Pick up")).font(Theme.body(11, .black))
                    Text(name).font(Theme.body(9.5, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 10).frame(width: 120, height: 40)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0xFFC13D)))
        }
        .accessibilityIdentifier("pickupButton")
    }
}

// MARK: - Build 24: PLAY panel with mode groups (Home)

/// The ways to play, grouped (Training · Solo · Vs bots · Same room · Online). Subtitles wrap to two lines.
struct HomePlayPanel: View {
    var open: (ArenaGroup) -> Void
    @State private var group: ArenaGroup = .solo
    init(play: @escaping () -> Void) { self.open = { _ in play() } }
    init(open: @escaping (ArenaGroup) -> Void) { self.open = open }

    var body: some View {
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 6) {
            Text(ar ? "العب" : L.tr("PLAY")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.teal)
            HStack(spacing: 3) {
                ForEach(ArenaGroup.playable) { g in
                    Button { Haptics.shared.tap(); group = g } label: {
                        Image(systemName: g.symbol).font(.system(size: 12, weight: .bold))
                            .frame(maxWidth: .infinity).frame(height: 26)
                            .foregroundStyle(group == g ? .white : .white.opacity(0.6))
                            .background(RoundedRectangle(cornerRadius: 7).fill(group == g ? Theme.teal.opacity(0.3) : Color.white.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(group == g ? Theme.teal : .clear))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(g.title)
                    .accessibilityIdentifier("playGroup_\(g.rawValue)")
                }
            }
            Text(group.title.uppercased()).font(Theme.body(9.5, .black)).foregroundStyle(.white.opacity(0.7))
            ScrollView(showsIndicators: false) {
                VStack(spacing: 5) {
                    ForEach(rows(group), id: \.0) { r in row(r.1, r.0, r.2, r.3) }
                }
            }
            Spacer(minLength: 4)
            Button(L.t("home.play")) { open(group) }
                .buttonStyle(PlayButtonStyle())
                .accessibilityIdentifier("playButton")
        }
        .padding(10)
        .background(MenuPanel())
    }

    private func rows(_ g: ArenaGroup) -> [(String, String, String, Color)] {
        let ar = L.lang == .ar
        switch g {
        case .training:
            return ArenaMode.allCases.filter { $0.group == .training }.map { ($0.title, $0.symbol, $0.subtitle, Color(hex: $0.hex)) }
                + [(L.t("home.practice"), "circle.circle", ar ? "حلقات 60 ثانية" : L.tr("60 s of rings"), Color(hex: 0x2EE6C8)),
                   (ar ? "المدى البعيد" : L.tr("Long Range"), "scope", ar ? "أهداف على 50/75/100 م" : L.tr("Targets at 50/75/100 m"), Color(hex: 0x5BE36B))]
        case .solo:
            return [(ar ? "فردي ضد الدرونات" : L.tr("Solo vs drones"), "scope", ar ? "موجات، زعماء، 5 أطوار" : L.tr("Waves, bosses, 5 modes"), Color(hex: 0xFF8A3D))]
        case .bots:
            return ArenaMode.allCases.filter { $0.group == .bots }.map { ($0.title, $0.symbol, $0.subtitle, Color(hex: $0.hex)) }
        case .room:
            return [(ar ? "نفس الغرفة" : L.tr("Same room"), "person.3.fill", ar ? "من 2 لـ 6 أصدقاء، بدون إنترنت" : L.tr("2–6 friends, no internet"), Color(hex: 0xFF4F7B))]
        case .online:
            return [(ar ? "أونلاين" : L.tr("Online"), "globe.asia.australia.fill", ar ? "لاعبين حقيقيين بـ Game Center" : L.tr("Real players via Game Center"), Color(hex: 0x1FB2E6))]
        }
    }

    private func row(_ sym: String, _ title: String, _ sub: String, _ tint: Color) -> some View {
        Button { Haptics.shared.tap(); open(group) } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: sym).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: 7).fill(tint))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Theme.body(11, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    // build 24: two lines and a little scaling instead of a cut-off subtitle
                    Text(ArabicText.westernDigits(sub)).font(Theme.body(9, .semibold)).foregroundStyle(Theme.dim)
                        .lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Build 24: mode cards (choose screen) + intro card with difficulty / drill

struct ArenaModeGrid: View {
    var group: ArenaGroup
    var pick: (ArenaMode) -> Void
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let modes = ArenaMode.allCases.filter { $0.group == group }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(modes) { m in
                    Button { Haptics.shared.tap(); SFX.shared.play(.tap); pick(m) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: m.symbol).font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .center).padding(.top, 14)
                            Spacer(minLength: 0)
                            Text(m.title.uppercased()).font(Theme.display(MenuMetrics.heading)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
                            Text(m.subtitle).font(Theme.body(MenuMetrics.caption, .semibold)).foregroundStyle(.white.opacity(0.85))
                                .lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                            if let best = bestText(m) {
                                Text(best).font(Theme.body(10, .heavy)).foregroundStyle(Theme.amber).lineLimit(1)
                            }
                        }
                        .padding(10)
                        .frame(width: 168, height: 210)
                        .background(RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(hex: m.hex), Color(hex: m.hex).opacity(0.45)], startPoint: .top, endPoint: .bottom)))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.35)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("arena_\(m.rawValue)")
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func bestText(_ m: ArenaMode) -> String? {
        let ar = L.lang == .ar
        let keys = m == .aimDrills ? DrillKind.allCases.map { "\(m.rawValue).\($0.rawValue)" } : [m.rawValue]
        let best = keys.compactMap { store.profile.career.arenaBest[$0] }.max()
        return best.map { (ar ? "أحسن: " : L.tr("Best: ")) + "\($0)" }
    }
}

/// Short intro card: rules, icon, difficulty (robots) or drill (aim drills), Start.
struct ArenaIntroCard: View {
    var mode: ArenaMode
    var start: (BotDifficulty, DrillKind) -> Void
    var close: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var diff: BotDifficulty = .normal
    @State private var drill: DrillKind = .flick

    var body: some View {
        let ar = L.lang == .ar
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { close() }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 8) {
                    Image(systemName: mode.symbol).font(.system(size: 44, weight: .bold)).foregroundStyle(Color(hex: mode.hex))
                    Text(mode.title).font(Theme.title(18)).foregroundStyle(.white).multilineTextAlignment(.center)
                    if mode.usesRobots {
                        Label(ar ? "روبوتات بس — بدون دم" : L.tr("Robots only — no blood"), systemImage: "cpu").font(Theme.body(10, .heavy)).foregroundStyle(Theme.dim)
                    }
                }
                .frame(width: 150)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(mode.rules, id: \.self) { r in
                        Label(r, systemImage: "checkmark.circle.fill").font(Theme.body(12, .semibold)).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if mode.hasDifficulty {
                        Text(ar ? "الصعوبة" : L.tr("Difficulty")).font(Theme.body(10, .heavy)).foregroundStyle(Theme.teal)
                        HStack(spacing: 4) {
                            ForEach(BotDifficulty.allCases) { d in
                                let open = d.unlocked(botWins: store.profile.career.botWins)
                                Button { if open { diff = d; Haptics.shared.tap() } } label: {
                                    HStack(spacing: 3) {
                                        if !open { Image(systemName: "lock.fill").font(.system(size: 9)) }
                                        Text(d.name).font(Theme.body(11, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                                    }
                                    .frame(maxWidth: .infinity).frame(height: 30)
                                    .foregroundStyle(diff == d ? .black : .white.opacity(open ? 1 : 0.45))
                                    .background(RoundedRectangle(cornerRadius: 8).fill(diff == d ? Theme.teal : Color.white.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("difficulty_\(d.rawValue)")
                            }
                        }
                        Text(ar ? "النخبة تنفتح بعد 3 فوز على «صعب»، والأسطورة بعد 10. المكافأة أكبر كل ما تصعب." :
                                L.tr("Elite opens after 3 wins on Hard, Legend after 10. Harder = bigger rewards."))
                            .font(Theme.body(9.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    }
                    if mode == .aimDrills {
                        Picker("", selection: $drill) { ForEach(DrillKind.allCases, id: \.self) { Text($0.name).tag($0) } }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("drillPicker")
                    }
                    if !mode.givesXP {
                        Text(ar ? "التدريب ما يعطي خبرة (حتى محد يزرعها)، بس يسجّل أحسن نتيجة." : L.tr("Training gives no XP (no farming); it keeps your personal best."))
                            .font(Theme.body(9.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button(L.t("common.back")) { close() }
                            .font(Theme.body(13, .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                        Spacer()
                        Button(ar ? "ابدأ" : L.tr("Start")) { start(diff, drill) }
                            .buttonStyle(PlayButtonStyle())
                            .frame(width: 170)
                            .accessibilityIdentifier("arenaStart")
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 640)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.navy))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color(hex: mode.hex).opacity(0.6)))
            .padding(16)
        }
    }
}

/// Tabs on the choose-mode screen.
struct ModeGroupTabs: View {
    @Binding var group: ArenaGroup
    var body: some View {
        HStack(spacing: 4) {
            ForEach(ArenaGroup.playable) { g in
                Button { Haptics.shared.tap(); withAnimation(.easeOut(duration: 0.15)) { group = g } } label: {
                    Label(g.title, systemImage: g.symbol).font(Theme.body(MenuMetrics.body, .heavy)).lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, 10).frame(height: 30)
                        .foregroundStyle(group == g ? .white : .white.opacity(0.65))
                        .background(Capsule().fill(group == g ? Theme.teal.opacity(0.3) : Color.white.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(group == g ? Theme.teal : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("modeTab_\(g.rawValue)")
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Build 24: Home profile panel (rich)

struct HomeProfileCard24: View {
    var spin: () -> Void
    var progress: () -> Void
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var gc = GameCenter.shared

    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let rank = RankStep.current(level: lv.level)
        let ar = L.lang == .ar
        let c = store.profile.career
        let tier = store.nameTier
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    ZStack {
                        if let av = store.equippedLook(.avatar) { AvatarArt(look: av, size: 32) } else { RankEmblem(step: rank, size: 34) }
                        if let fr = store.equippedLook(.frame) { FrameArt(look: fr, size: 42) }
                    }
                    .frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        TierName(name: gc.isSignedIn ? gc.alias : store.profile.name, tier: tier, pro: store.ownsAnyPro, size: 14)
                        Text(tier.title).font(Theme.body(9.5, .heavy)).foregroundStyle(Color(hex: tier.hex)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(rank.name + " · " + rank.tierName).font(Theme.body(9, .bold)).foregroundStyle(rank.tierColor).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(L.f("home.level", lv.level)).font(Theme.body(10, .heavy)).foregroundStyle(.white)
                        Spacer(minLength: 2)
                        Text(XPText25.line(level: lv.level, into: lv.into, needed: lv.needed)).font(Theme.num(9)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    NumberBar(value: XPText25.frac(level: lv.level, into: lv.into, needed: lv.needed), total: 1, tint: Theme.teal)
                }
                // season track
                section(ar ? "مسار الموسم المجاني" : L.tr("Free season track")) {
                    HStack(spacing: 4) {
                        Text("\(store.seasonTier)/\(SeasonTrack.tiers)").font(Theme.num(10)).foregroundStyle(Theme.amber)
                            .environment(\.layoutDirection, .leftToRight)
                        NumberBar(value: Double(store.seasonTier), total: Double(SeasonTrack.tiers), tint: Theme.amber)
                        if SeasonTrack.tier(seasonXP: store.seasonXP) > c.seasonClaimed {
                            Button(ar ? "استلم" : L.tr("Claim")) { _ = store.claimSeason(); Haptics.shared.success() }
                                .font(Theme.body(9.5, .black)).foregroundStyle(.black)
                                .padding(.horizontal, 6).frame(height: 20)
                                .background(Capsule().fill(Theme.amber))
                                .accessibilityIdentifier("seasonClaim")
                        }
                    }
                }
                // today's challenges as small cards
                section(ar ? "تحديات اليوم" : L.tr("Today's challenges")) {
                    ForEach(store.dailyChallenges.prefix(3)) { ch in
                        let p = min(store.dailyProgress(ch), ch.goal)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(ch.title).font(Theme.body(9, .semibold)).foregroundStyle(.white.opacity(0.9)).lineLimit(2).minimumScaleFactor(0.8)
                                Spacer(minLength: 2)
                                Label("\(ch.reward)", systemImage: "sparkles").font(Theme.num(8.5)).foregroundStyle(Theme.amber).labelStyle(.titleAndIcon)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                            NumberBar(value: Double(p), total: Double(ch.goal), tint: p >= ch.goal ? Theme.lime : Theme.amber)
                        }
                        .padding(5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.05)))
                    }
                    let w = store.weeklyChallenges
                    let wd = w.filter { store.dailyProgress($0) >= $0.goal }.count
                    HStack {
                        Text(ar ? "الأسبوع" : L.tr("This week")).font(Theme.body(9, .heavy)).foregroundStyle(.white.opacity(0.8))
                        Spacer(minLength: 2)
                        Text("\(wd)/\(w.count)").font(Theme.num(9)).foregroundStyle(Theme.magenta).environment(\.layoutDirection, .leftToRight)
                        Image(systemName: "flame.fill").font(.system(size: 9)).foregroundStyle(Theme.amber)
                        Text("\(store.profile.streak)").font(Theme.num(9)).foregroundStyle(Theme.amber).environment(\.layoutDirection, .leftToRight)
                    }
                }
                // stats grid
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                    stat("sparkle", "\(c.kills)", ar ? "إسقاطات" : L.tr("Takedowns"))
                    stat("target", "\(c.weakSpots)", ar ? "نقاط ضعف" : L.tr("Weak spots"))
                    stat("ruler", "\(Int(c.longestShot))m", ar ? "أبعد رمية" : L.tr("Longest"))
                    stat("trophy.fill", "\(store.profile.stats.wins + c.botWins)", L.t("stats.wins"))
                    stat("percent", "\(store.profile.stats.accuracyPercent)%", L.t("stats.accuracy"))
                    stat("clock.fill", playTime(c.playSeconds), ar ? "وقت اللعب" : L.tr("Play time"))
                }
                // leagues
                HStack(spacing: 4) {
                    let wl = WealthLeague.of(earned: TesterMode.active ? 1_000_000 : c.sparksEarned)
                    chip("crown.fill", wl.name, Color(hex: wl.hex))
                    chip("square.grid.3x3.fill", (ar ? "مجموعة " : L.tr("Collector ")) + "\(store.collectorPercent)%", Theme.teal)
                }
                // last matches
                if !c.recent.isEmpty {
                    section(ar ? "آخر المباريات" : L.tr("Last matches")) {
                        ForEach(Array(c.recent.suffix(3).reversed())) { m in
                            HStack(spacing: 4) {
                                Circle().fill(m.won ? Theme.lime : Color(hex: 0xFF5A5A)).frame(width: 6, height: 6)
                                Text(MatchName.of(m.mode)).font(Theme.body(9, .bold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer(minLength: 2)
                                Text("\(m.score)").font(Theme.num(9)).foregroundStyle(Theme.dim).environment(\.layoutDirection, .leftToRight)
                            }
                        }
                    }
                }
                Button { Haptics.shared.tap(); progress() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checklist")
                        Text(ar ? "التحديات والرتب" : L.tr("Challenges & ranks")).lineLimit(1).minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                        if store.claimableCount > 0 {
                            Text("\(store.claimableCount)").font(Theme.body(11, .black)).foregroundStyle(.black).frame(width: 18, height: 18).background(Circle().fill(Theme.amber))
                        }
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
            // build 24: the right edge has the same 10 pt padding as the left (text was touching / cut at the edge)
            .padding(.horizontal, 10).padding(.vertical, 10)
        }
        .background {
            ZStack {
                MenuPanel()
                if let bg = store.equippedLook(.background) {
                    BackgroundArt(look: bg).opacity(0.45).clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onAppear { store.rollSeason() }
        .accessibilityIdentifier("homeProfile")
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(Theme.body(8.5, .black)).foregroundStyle(Theme.teal).lineLimit(1).minimumScaleFactor(0.7)
            c()
        }
    }

    private func stat(_ sym: String, _ value: String, _ name: String) -> some View {
        VStack(spacing: 1) {
            Image(systemName: sym).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.teal)
            Text(value).font(Theme.num(11)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                .environment(\.layoutDirection, .leftToRight)
            Text(name).font(Theme.body(7.5, .bold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.05)))
    }

    private func chip(_ sym: String, _ text: String, _ tint: Color) -> some View {
        Label(text, systemImage: sym).font(Theme.body(9, .heavy)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 22)
            .background(Capsule().fill(Color.white.opacity(0.07)))
    }

    private func playTime(_ s: Double) -> String {
        let h = Int(s) / 3600, m = (Int(s) % 3600) / 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}

enum MatchName {
    static func of(_ key: String) -> String {
        if let m = ArenaMode(rawValue: key) { return m.title }
        if let s = SoloModeKind(rawValue: key) { return s.title }
        let ar = L.lang == .ar
        switch key {
        case "party": return ar ? "نفس الغرفة" : L.tr("Same room")
        case "online": return ar ? "أونلاين" : L.tr("Online")
        default: return key
        }
    }
}

// MARK: - Build 24: name tier picker, tester mode, delete account (Settings)

struct NameTierPicker: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let lv = store.level
        let c = store.profile.career
        VStack(alignment: .leading, spacing: 6) {
            ForEach(NameTier.allCases) { t in
                let open = NameTier.unlocked(level: lv, career: c).contains(t)
                Button { if open { store.profile.career.nameTier = t.rawValue; Haptics.shared.tap() } } label: {
                    HStack(spacing: 8) {
                        TierName(name: t.title, tier: t, size: 12)
                        Spacer(minLength: 4)
                        if open {
                            if store.nameTier == t { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime) }
                        } else {
                            Text(requirement(t)).font(Theme.body(9, .semibold)).foregroundStyle(Theme.dim).multilineTextAlignment(.trailing)
                                .lineLimit(2).minimumScaleFactor(0.8)
                            Image(systemName: "lock.fill").foregroundStyle(Theme.dim)
                        }
                    }
                    .padding(.horizontal, 8).frame(minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(open ? 0.07 : 0.03)))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("nameTier_\(t.rawValue)")
            }
        }
    }

    private func requirement(_ t: NameTier) -> String {
        let ar = L.lang == .ar
        let g = t.goals
        var parts = [ar ? "مستوى \(t.level)" : L.trf("Lv {0}", "\(t.level)")]
        if g.kills > 0 { parts.append(ar ? "\(g.kills) إسقاط" : L.trf("{0} takedowns", "\(g.kills)")) }
        if g.longShots > 0 { parts.append(ar ? "\(g.longShots) رمية ≥75م" : L.trf("{0} shots ≥75 m", "\(g.longShots)")) }
        if g.streak > 0 { parts.append(ar ? "سلسلة \(g.streak) فوز" : L.trf("{0} win streak", "\(g.streak)")) }
        return parts.joined(separator: " · ")
    }
}

/// Settings › Account: tester mode (TestFlight / sandbox only), delete account & data.
struct Build24AccountSection: View {
    @EnvironmentObject var store: ProfileStore
    @State private var testerOn = TesterMode.enabled
    @State private var confirm1 = false
    @State private var confirm2 = false
    @State private var deleted = false
    // build 25: reset to zero (two steps) and the hidden tester card (7 taps on the version, flag builds only)
    @State private var reset1 = false
    @State private var reset2 = false
    @State private var resetDone = false
    @State private var versionTaps = 0

    var body: some View {
        let ar = L.lang == .ar
        VStack(alignment: .leading, spacing: 10) {
            card(ar ? "لون الاسم واللقب" : L.tr("Name colour & title")) {
                NameTierPicker()
                Text(ar ? "الألوان العالية تحتاج سنين لعب: مستوى + إسقاطات + رميات بعيدة + سلسلة فوز." :
                        L.tr("The top colours take years of play: level + takedowns + long shots + win streaks."))
                    .font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            card(ar ? "تقدّمي" : L.tr("My progress")) {
                Button(role: .destructive) { reset1 = true } label: {
                    Label(ar ? "صفّر تقدّمي (من الصفر)" : L.tr("Reset my progress to zero"), systemImage: "arrow.counterclockwise.circle.fill")
                        .font(Theme.body(MenuMetrics.body, .heavy))
                }
                .accessibilityIdentifier("resetProgress")
                Text(resetDone ? (ar ? "تم. رجعت مستوى 1 وبدون شرارات أو فتوحات." : L.tr("Done. You're back to level 1 with no Sparks or unlocks.")) :
                        (ar ? "يرجّعك مستوى 1: الخبرة، الشرارات، الأسلحة والأشكال المفتوحة، الإحصائيات والتحديات كلها تصير صفر. اسمك وإعداداتك يبقون. أطقم Pro المشتراة بفلوس ترجع بـ «استرجاع المشتريات»." :
                            L.tr("Back to level 1: XP, Sparks, unlocked weapons and looks, stats and challenges all go to zero. Your name and settings stay. Pro packs bought with money come back with Restore Purchases.")))
                    .font(Theme.body(MenuMetrics.caption)).foregroundStyle(resetDone ? Theme.lime : Theme.dim).fixedSize(horizontal: false, vertical: true)
                Text((ar ? "الإصدار " : L.tr("Version ")) + AppVersion25.text)
                    .font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim)
                    .onTapGesture { if TesterMode.compiledIn { versionTaps += 1 } }
                    .accessibilityIdentifier("versionLabel")
            }
            if TesterMode.available && (versionTaps >= ProgressReset25.testerTaps || testerOn) {
                card(ar ? "وضع المختبر (TestFlight بس)" : L.tr("Tester mode (TestFlight only)")) {
                    Toggle(ar ? "المختبر: افتح كل شي" : L.tr("Tester: unlock all"), isOn: $testerOn)
                        .font(Theme.body(MenuMetrics.body, .heavy))
                        .accessibilityIdentifier("testerToggle")
                        .onChange(of: testerOn) { _, v in
                            if v { TesterMode.enabled = true; TesterMode.apply(to: store) } else { TesterMode.restoreNormal(to: store) }
                        }
                    if TesterMode.hasBackup {
                        Button(ar ? "رجّع التقدّم الطبيعي" : L.tr("Back to normal progress")) {
                            TesterMode.restoreNormal(to: store); testerOn = false
                        }
                        .font(Theme.body(MenuMetrics.body, .heavy)).foregroundStyle(Theme.amber)
                        .accessibilityIdentifier("testerRestore")
                    }
                    Text(ar ? "يشتغل بس بنسخ TestFlight والمطوّر. يفتح كل الأسلحة والأشكال والألوان والأوضاع ويعطي 999,999 شرارة وأعلى مستوى. ولا شي منه يروح لـ Game Center، والمشتريات الحقيقية ما تتغيّر. بنسخة المتجر ما يطلع أبداً." :
                            L.tr("Only in TestFlight and developer builds. Unlocks every weapon, finish, colour and mode, gives 999,999 Sparks and the top level. Nothing from it reaches Game Center and real purchases are untouched. It never exists in the App Store version."))
                        .font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            card(ar ? "حذف الحساب والبيانات" : L.tr("Delete account & data")) {
                Button(role: .destructive) { confirm1 = true } label: {
                    Label(ar ? "احذف حسابي وكل بياناتي" : L.tr("Delete my account & data"), systemImage: "trash.fill").font(Theme.body(MenuMetrics.body, .heavy))
                }
                .accessibilityIdentifier("deleteAccount")
                Text(ar ? "يمسح كل شي على هذا الجهاز: المستوى، الشرارات، الإحصائيات، الإعدادات، قائمة الحظر، الجولة المحفوظة. مشترياتك تبقى بحساب Apple وترجع بـ «استرجاع المشتريات». تاريخ لوحات الصدارة بـ Game Center تديره Apple." :
                        L.tr("Erases everything on this device: level, Sparks, stats, settings, block list, saved match. Your purchases stay with your Apple ID and come back with Restore Purchases. Game Center leaderboard history is managed by Apple."))
                    .font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                Link(ar ? "بيانات Game Center عند Apple" : L.tr("Your Game Center data at Apple"), destination: URL(string: "https://privacy.apple.com/")!)
                    .font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.teal)
            }
        }
        .alert(ar ? "تصفّر تقدّمك؟" : L.tr("Reset your progress?"), isPresented: $reset1) {
            Button(ar ? "كمّل" : L.tr("Continue"), role: .destructive) { reset2 = true }
            Button(L.t("common.back"), role: .cancel) {}
        } message: {
            Text(ar ? "المستوى والشرارات وكل الفتوحات ترجع صفر." : L.tr("Level, Sparks and every unlock go back to zero."))
        }
        .alert(ar ? "متأكد؟ ما ينرجع" : L.tr("Are you sure? This can't be undone"), isPresented: $reset2) {
            Button(ar ? "صفّر" : L.tr("Reset to zero"), role: .destructive) {
                TesterMode.wipe()          // no tester copy can come back over it
                testerOn = false
                store.profile = ProgressReset25.fresh(from: store.profile)
                resetDone = true
                Task { @MainActor in await PurchaseStore.shared.refreshEntitlements() }
            }
            Button(L.t("common.back"), role: .cancel) {}
        }
        .alert(ar ? "تحذف كل شي؟" : L.tr("Delete everything?"), isPresented: $confirm1) {
            Button(ar ? "كمّل" : L.tr("Continue"), role: .destructive) { confirm2 = true }
            Button(L.t("common.back"), role: .cancel) {}
        } message: {
            Text(ar ? "تقدّمك كله ينمسح من هذا الجهاز." : L.tr("All your progress on this device will be erased."))
        }
        .alert(ar ? "متأكد؟ ما ينرجع" : L.tr("Are you sure? This can't be undone"), isPresented: $confirm2) {
            Button(ar ? "احذف نهائياً" : L.tr("Delete permanently"), role: .destructive) {
                AccountWipe.wipe()
                BlockList.clear()
                var p = Profile()
                p.name = ProfileStore.defaultName()
                store.profile = p     // back to first run (age gate, safety, terms)
                deleted = true
                // bought items live with the Apple ID: put them straight back (non-consumables only)
                Task { @MainActor in await PurchaseStore.shared.refreshEntitlements() }
            }
            Button(L.t("common.back"), role: .cancel) {}
        }
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.teal)
            c()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
    }
}

// MARK: - Build 24: HUD layout preview (used by the layout snapshot test)

/// The fill-screen match controls at their HUDLayout spots over a plain backdrop (no AR needed).
struct HUDLayoutPreview: View {
    var lefty = false
    var body: some View {
        GeometryReader { g in
            let ins = UIEdgeInsetsLike(top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
            let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
            let l = HUDLayout.make(screen: full, insets: ins, lefty: lefty, leftFire: true, treasure: false, fireScale: 1, offsetX: 0, offsetY: 0)
            let dx = -ins.left, dy = -ins.top
            ZStack {
                Rectangle().strokeBorder(Color.white.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    .frame(width: full.width * 0.5, height: full.height * 0.5)
                    .position(x: full.width / 2 + dx, y: full.height / 2 + dy)
                Crosshair(locked: false, spread: 0, hitPulse: 0, hidden: false).position(x: full.width / 2 + dx, y: full.height / 2 + dy)
                HUDRound(size: l.fireRight.width - 2, tint: Color(hex: 0xFF4A4A)) { Image(systemName: "scope").font(.system(size: 30, weight: .bold)) }
                    .position(x: l.fireRight.midX + dx, y: l.fireRight.midY + dy)
                if let lf = l.fireLeft {
                    HUDRound(size: 70, tint: Color(hex: 0xFF4A4A)) { Image(systemName: "scope").font(.system(size: 24, weight: .bold)) }
                        .position(x: lf.midX + dx, y: lf.midY + dy)
                }
                HUDRound(size: l.aim.width, tint: Theme.cyan) { Text("AIM").font(.system(size: 11, weight: .heavy)) }
                    .position(x: l.aim.midX + dx, y: l.aim.midY + dy)
                ZoomChip(step: 1, aiming: false) {}.position(x: l.zoom.midX + dx, y: l.zoom.midY + dy)
                HUDRound(size: l.reload.width, tint: Theme.amber) { Image(systemName: "arrow.triangle.2.circlepath") }
                    .position(x: l.reload.midX + dx, y: l.reload.midY + dy)
                AmmoView(rounds: 29, mag: 30, reload: nil, weapon: "w_ar", name: "Saqr")
                    .frame(width: l.ammo.width, height: l.ammo.height).position(x: l.ammo.midX + dx, y: l.ammo.midY + dy)
                RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)).frame(width: l.switchRow.width, height: l.switchRow.height)
                    .position(x: l.switchRow.midX + dx, y: l.switchRow.midY + dy)
            }
        }
        .background(LinearGradient(colors: [Color(hex: 0x6B7790), Color(hex: 0x2B3350)], startPoint: .top, endPoint: .bottom))
    }
}
