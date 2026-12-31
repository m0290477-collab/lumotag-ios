import SwiftUI

// MARK: - Player card (avatar + frame + name card + title + level ring + league crest)

struct PlayerCard: View {
    let profile: Profile
    /// Shows one cosmetic in place of the worn one (store preview).
    var override: Cosmetic?
    private func pick(_ c: Cosmetic.Cat) -> Cosmetic? {
        if let o = override, o.cat == c { return o }
        return Cosmetics.item(profile.wearing(c) ?? "\(c.rawValue).default")
    }
    var body: some View {
        let bg = pick(.background), fr = pick(.frame), av = pick(.avatar), card = pick(.card), title = pick(.title)
        let tier = League.tier(profile.league.lp)
        ZStack {
            if let b = bg { BackgroundArt(item: b, animate: false) } else { LinearGradient(colors: [Theme.gunmetal, Theme.ink.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing) }
            HStack(spacing: 12) {
                ZStack {
                    Circle().trim(from: 0, to: CGFloat(profile.levelProgress)).stroke(Theme.amberHot, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90)).frame(width: 84, height: 84)
                    Circle().fill(av?.color2 ?? Theme.gunmetal).frame(width: 62, height: 62)
                    Image(systemName: av?.symbol ?? "person.fill").font(.system(size: 28, weight: .bold)).foregroundStyle(av?.color ?? Theme.text)
                    Circle().stroke(AngularGradient(colors: [fr?.color ?? Theme.steel, fr?.color2 ?? Theme.gunmetal, fr?.color ?? Theme.steel], center: .center), lineWidth: 5)
                        .frame(width: 70, height: 70)
                    Text("\(profile.level)").font(Theme.number(12)).foregroundStyle(.black)
                        .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Theme.amberHot)).offset(y: 40)
                }
                .frame(width: 88, height: 96)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if let code = Flags38.code(of: profile.wearing(.flag)) { Text(Flags38.emoji(code)).font(.system(size: 20)) }
                        Text(profile.name).font(Theme.title(22)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        if let ch = profile.wearing(.charm), !Cosmetics.isDefault(ch), let c = Cosmetics.item(ch) {
                            SpaceArt(kind: c.symbol, c1: c.color, c2: c.color2).frame(width: 22, height: 22)
                        }
                    }
                    if let t = title { Text(t.name).font(Theme.label(13, .bold)).foregroundStyle(t.color) }
                    HStack(spacing: 6) {
                        LeagueCrest(tier: tier, size: 22)
                        Text(League.tierName(tier)).font(Theme.label(12, .heavy)).foregroundStyle(League.color(tier))
                    }
                    if let c = card {
                        RoundedRectangle(cornerRadius: 3).fill(LinearGradient(colors: [c.color, c.color2], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 150, height: 6)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .clipShape(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true))
        .overlay(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true).stroke((fr?.color ?? Theme.steel).opacity(0.7), lineWidth: 1.5))
        .environment(\.layoutDirection, L.layout)
        .accessibilityIdentifier("playerCard")
    }
}

struct LeagueCrest: View {
    let tier: Int
    var size: CGFloat = 40
    var body: some View {
        ZStack {
            Image(systemName: tier >= 16 ? "crown.fill" : (tier == 15 ? "star.circle.fill" : "shield.fill"))
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [League.color(tier), League.color(tier).opacity(0.55)], startPoint: .top, endPoint: .bottom))
                .shadow(color: League.color(tier).opacity(0.7), radius: size * 0.2)
            if tier < 15 {
                Text(["III", "II", "I"][tier % 3]).font(.system(size: size * 0.32, weight: .black)).foregroundStyle(.black.opacity(0.75)).offset(y: -size * 0.02)
            }
        }
        .frame(width: size * 1.2, height: size * 1.2)
    }
}

// MARK: - Profile / Account screen

struct ProfileView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var cat: Cosmetic.Cat = .avatar

    var body: some View {
        let p = store.profile
        GeometryReader { g in
            ZStack {
                MenuBackdrop(fallback: "bg_armory", dim: 0.45)
                VStack(spacing: 8) {
                    HStack(alignment: .top) {
                        BackButton(title: T("PROFILE", "الملف الشخصي")) { app.go(.home) }
                        Spacer()
                        CurrencyChip(amount: p.sparks)
                    }
                    HStack(alignment: .top, spacing: 14) {
                        VStack(spacing: 10) {
                            PlayerCard(profile: p).frame(height: 120)
                            statsPanel(p)
                        }
                        .frame(width: min(380, g.size.width * 0.42))
                        VStack(alignment: .leading, spacing: 8) {
                            lookers
                            ScrollView(.vertical, showsIndicators: false) {
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                                    ForEach(Cosmetics.list(cat).filter { p.ownsCos($0.id) }) { c in
                                        CosmeticCard(item: c, price: 0, owned: true, worn: (p.wearing(cat) ?? "\(cat.rawValue).default") == c.id)
                                            .onTapGesture { Haptics.shared.tick(); store.wear(c.id) }
                                    }
                                }
                                historyPanel(p).padding(.top, 8)
                            }
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 10)
            }
        }
        .accessibilityIdentifier("screen.profile")
    }

    private var lookers: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach([Cosmetic.Cat.flag, .avatar, .frame, .card, .background, .title, .beam, .hit, .kill, .glove, .emote, .charm, .muzzle]) { c in
                    Button { Haptics.shared.tick(); cat = c } label: {
                        Label(c.title, systemImage: c.icon).font(Theme.label(12, .bold))
                            .foregroundStyle(cat == c ? Color.black : Theme.text)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(cat == c ? Theme.teal : Color.black.opacity(0.5)))
                    }
                }
            }
        }
    }

    private func statsPanel(_ p: Profile) -> some View {
        GlassPanel(tint: Theme.teal) {
            VStack(spacing: 6) {
                HStack {
                    Text(T("LEVEL ", "المستوى ") + "\(p.level)").font(Theme.title(18)).foregroundStyle(Theme.amberHot)
                    Spacer()
                    Text("\(p.xp % 1_000) / 1,000 XP").font(Theme.number(12)).foregroundStyle(Theme.dim)
                }
                ProgressView(value: p.levelProgress).tint(Theme.amberHot)
                statRow(T("Matches", "الجولات"), p.matches.grouped)
                statRow(T("Drones down", "درونات مطيّحة"), p.kills.grouped)
                statRow(T("Accuracy", "الدقة"), p.shots == 0 ? "–" : "\(Int((Double(p.hits) / Double(p.shots) * 100).rounded()))%")
                statRow(T("Best wave", "أعلى موجة"), "\(p.bestWave)")
                statRow(T("Wins", "الانتصارات"), "\(p.history.filter(\.victory).count) / \(p.history.count)")
                statRow(T("Collection", "المجموعة"), "\(p.cos.count) / \(Cosmetics.all.count)")
            }
        }
    }

    private func statRow(_ a: String, _ b: String) -> some View {
        HStack {
            Text(a).font(Theme.label(13)).foregroundStyle(Theme.dim)
            Spacer()
            Text(b).font(Theme.number(13)).foregroundStyle(Theme.text)
        }
    }

    private func historyPanel(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(T("MATCH HISTORY", "سجل الجولات")).font(Theme.label(12, .heavy)).foregroundStyle(Theme.teal)
            if p.history.isEmpty {
                Text(T("Play a match to start your history.", "العب جولة حتى يبدأ سجلك.")).font(Theme.label(13)).foregroundStyle(Theme.dim)
            }
            ForEach(p.history.prefix(10)) { h in
                HStack(spacing: 10) {
                    Image(systemName: h.victory ? "checkmark.seal.fill" : "xmark.seal").foregroundStyle(h.victory ? Theme.teal : Theme.dim)
                    Text(GameMode(rawValue: h.mode)?.title ?? h.mode).font(Theme.label(12, .bold)).foregroundStyle(Theme.text).frame(width: 120, alignment: .leading)
                    Text(h.score.grouped).font(Theme.number(12)).foregroundStyle(Theme.amberHot).frame(width: 70, alignment: .trailing)
                    Text("\(h.kills) " + T("kills", "تطييح")).font(Theme.label(11)).foregroundStyle(Theme.dim)
                    Text("\(h.accuracy)%").font(Theme.label(11)).foregroundStyle(Theme.dim)
                    Spacer()
                    Text(Date(timeIntervalSince1970: h.date), style: .relative).font(Theme.label(10)).foregroundStyle(Theme.dim)
                }
                .padding(.vertical, 3)
            }
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("history")
    }
}

// MARK: - Leagues

struct LeaguesView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel

    var body: some View {
        let p = store.profile
        let tier = League.tier(p.league.lp)
        GeometryReader { g in
            ZStack {
                Backdrop(name: "bg_results", dim: 0.5)
                VStack(spacing: 8) {
                    HStack(alignment: .top) {
                        BackButton(title: T("LEAGUES", "الدوريات")) { app.go(.home) }
                        Spacer()
                        SeasonClock()
                    }
                    HStack(alignment: .top, spacing: 14) {
                        tierPanel(p, tier).frame(width: min(330, g.size.width * 0.36))
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 10) {
                                weekPanel(p)
                                weekendPanel(p)
                                ladder(tier)
                            }
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 10)
            }
        }
        .onAppear { store.rollLeague() }
        .accessibilityIdentifier("screen.leagues")
    }

    private func tierPanel(_ p: Profile, _ tier: Int) -> some View {
        GlassPanel(tint: League.color(tier)) {
            VStack(spacing: 8) {
                LeagueCrest(tier: tier, size: 70)
                Text(League.tierName(tier)).font(Theme.title(30)).foregroundStyle(League.color(tier))
                Text("\(p.league.lp) LP").font(Theme.number(18)).foregroundStyle(Theme.text)
                if let next = League.nextAt(p.league.lp) {
                    let lo = League.floorLP(tier)
                    ProgressView(value: Double(p.league.lp - lo), total: Double(max(1, next - lo))).tint(League.color(tier))
                    Text(T("\(next - p.league.lp) LP to ", "\(next - p.league.lp) نقطة لـ ") + League.tierName(League.tier(next)))
                        .font(Theme.label(12)).foregroundStyle(Theme.dim)
                }
                Text(T("Each ranked run gives League Points (best 10 runs a day count). Quitting gives nothing.",
                       "كل جولة مصنفة تعطي نقاط دوري (أفضل ١٠ جولات باليوم). الانسحاب ما يعطي شي."))
                    .font(Theme.label(11)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                Text(T("Runs today: ", "جولات اليوم: ") + "\(p.league.runsToday)/10").font(Theme.label(12, .bold)).foregroundStyle(Theme.teal)
                AmberButton(title: T("PLAY RANKED", "العب مصنف"), height: 46, minWidth: 220) { app.go(.modes) }
                    .accessibilityIdentifier("leagues.play")
            }
        }
    }

    private func weekPanel(_ p: Profile) -> some View {
        GlassPanel(tint: Theme.teal) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(T("THIS WEEK", "هذا الأسبوع")).font(Theme.title(18)).foregroundStyle(Theme.text)
                    Spacer()
                    Text("\(p.league.weekLP) LP").font(Theme.number(16)).foregroundStyle(Theme.amberHot)
                }
                Text(T("Weekly table resets Monday 00:00 UTC. Top 10% of your tier move up a division, bottom 20% move down.",
                       "جدول الأسبوع يتصفّر الاثنين ٠٠:٠٠ UTC. أعلى ١٠٪ بفئتك يصعدون درجة، وأقل ٢٠٪ ينزلون."))
                    .font(Theme.label(12)).foregroundStyle(Theme.dim)
                Text(Flags.leaguesGC ? T("Live table on Game Center.", "الجدول مباشر على Game Center.")
                                     : T("Game Center league tables are coming; your points are kept on this phone until then.", "جداول الدوري على Game Center جاية؛ نقاطك محفوظة على جهازك لحد ذاك الوقت."))
                    .font(Theme.label(11, .semibold)).foregroundStyle(Theme.teal)
            }
        }
    }

    private func weekendPanel(_ p: Profile) -> some View {
        let open = League.weekendOpen(Date())
        let left = max(0, League.weekendTries - p.league.tourneyTries)
        return GlassPanel(tint: Theme.amber) {
            HStack(spacing: 12) {
                Image(systemName: "trophy.fill").font(.system(size: 34)).foregroundStyle(Theme.amberHot)
                VStack(alignment: .leading, spacing: 4) {
                    Text(T("WEEKEND CUP", "كأس نهاية الأسبوع")).font(Theme.title(18)).foregroundStyle(Theme.text)
                    Text(T("Friday to Sunday (UTC): Time Attack, 3 tries, your best score counts.", "من الجمعة للأحد (UTC): سباق الوقت، ٣ محاولات، أحسن نتيجة تنحسب."))
                        .font(Theme.label(12)).foregroundStyle(Theme.dim)
                    Text(T("Best: ", "الأفضل: ") + p.league.tourneyBest.grouped + " · " + T("Tries left: ", "المحاولات الباقية: ") + "\(left)")
                        .font(Theme.label(12, .bold)).foregroundStyle(Theme.teal)
                }
                Spacer()
                AmberButton(title: open ? T("ENTER", "ادخل") : T("FRI–SUN", "جمعة–أحد"), height: 44, minWidth: 140, enabled: open && left > 0) {
                    app.weekendRun = true
                    app.go(.match(.timeAttack))
                }
                .accessibilityIdentifier("leagues.weekend")
            }
        }
    }

    private func ladder(_ tier: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(T("SEASON REWARDS", "جوائز الموسم")).font(Theme.label(12, .heavy)).foregroundStyle(Theme.teal)
            ForEach([0, 3, 6, 9, 12, 15, 16], id: \.self) { t in
                let r = League.seasonReward(t)
                HStack(spacing: 10) {
                    LeagueCrest(tier: t, size: 20)
                    Text(t >= 15 ? League.tierName(t) : T(League.names[t / 3].0.uppercased(), League.names[t / 3].1)).font(Theme.label(13, .bold)).foregroundStyle(League.color(t))
                        .frame(width: 110, alignment: .leading)
                    HStack(spacing: 3) { CrystalIcon(size: 13); Text(r.0.grouped).font(Theme.number(12)).foregroundStyle(Theme.amberHot) }
                        .environment(\.layoutDirection, .leftToRight)
                    if let id = r.1, let c = Cosmetics.item(id) { Text("+ " + c.name).font(Theme.label(12)).foregroundStyle(Theme.text) }
                    Spacer()
                    if Self.band(t) == Self.band(tier) {
                        Text(T("YOU", "أنت")).font(Theme.label(10, .heavy)).foregroundStyle(.black).padding(.horizontal, 6).background(Capsule().fill(Theme.teal))
                    }
                }
                .padding(.vertical, 2)
            }
            Text(T("Seasons last 4 weeks. At the end everyone drops a tier (Legend to Diamond I, Master to Diamond II).",
                   "الموسم ٤ أسابيع. بالنهاية الكل ينزل فئة (الأسطورة لماس I، الأستاذ لماس II)."))
                .font(Theme.label(11)).foregroundStyle(Theme.dim)
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
    }
}

extension LeaguesView {
    /// Reward band of a tier: 0 Bronze ... 4 Diamond, 5 Master, 6 Legend.
    static func band(_ t: Int) -> Int { t >= 16 ? 6 : (t == 15 ? 5 : min(4, t / 3)) }
}

struct SeasonClock: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { tl in
            let s = max(0, Int(League.seasonEnds(tl.date).timeIntervalSince(tl.date)))
            HStack(spacing: 6) {
                Image(systemName: "hourglass").foregroundStyle(Theme.amberHot)
                Text(T("Season ends in ", "الموسم يخلص بعد ") + "\(s / 86_400)d \((s / 3_600) % 24)h").font(Theme.number(13)).foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Capsule().fill(Color.black.opacity(0.55)))
        }
    }
}
