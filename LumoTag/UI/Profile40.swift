import SwiftUI
import PhotosUI
import UIKit

// MARK: - Build 40 Profile (owner 17:13 / 17:20 PST): wide banner, own photo, titles, 3 pinned badges, weapon mastery,
// per-mode stats with a chart, achievements wall, favourite weapon in 3D, victory pose, share card.

enum ProfileTab: String, CaseIterable, Identifiable {
    case overview, mastery, achievements, look, history
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return T("OVERVIEW", "نظرة عامة")
        case .mastery: return T("MASTERY", "الإتقان")
        case .achievements: return T("BADGES", "الأوسمة")
        case .look: return T("LOOK", "المظهر")
        case .history: return T("HISTORY", "السجل")
        }
    }
}

struct ProfileView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var tab: ProfileTab = .overview
    @State private var cat: Cosmetic.Cat = .suit
    @State private var pick: PhotosPickerItem?
    init(tab: ProfileTab = .overview) { _tab = State(initialValue: tab) }

    @State private var codex = false
    var body: some View {
        let p = store.profile
        GeometryReader { g in
            ZStack {
                MenuBackdrop(fallback: "bg_armory", dim: 0.5)
                ScreenAmbience(kind: .profile)
                VStack(spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        BackButton(title: T("PROFILE", "الملف الشخصي")) { app.go(.home) }
                        Spacer()
                        // build 41 (owner IMG_0367): a full 1200 x 630 card with a proper title and icon in the share sheet
                        Button { Haptics.shared.ui(); ShareItem41.present(store.profile) } label: {
                            Label(T("Share", "شارك"), systemImage: "square.and.arrow.up").font(Theme.label(12, .bold)).foregroundStyle(Theme.text)
                                .padding(.horizontal, 10).frame(height: 34).background(Plate(cut: 7).fill(Color.black.opacity(0.55)))
                        }
                        .accessibilityIdentifier("profile.share")
                        // b46: Cuneiform Codex (lore tablets opened by mastery and drones destroyed)
                        Button { Haptics.shared.ui(); codex = true } label: {
                            Label("\(Codex46.openCount(p))", systemImage: "books.vertical.fill").font(Theme.label(12, .bold)).foregroundStyle(Color(hex: 0xFFD27A))
                                .padding(.horizontal, 10).frame(height: 34).background(Plate(cut: 7).fill(Color.black.opacity(0.55)))
                        }
                        .accessibilityLabel(T("Codex", "الألواح"))
                        .accessibilityIdentifier("profile.codex")
                        CurrencyChip(amount: p.sparks)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        leftColumn(p).frame(width: min(360, g.size.width * 0.4))
                        VStack(alignment: .leading, spacing: 6) {
                            tabs
                            ScrollView(.vertical, showsIndicators: false) { content(p, g.size).padding(.bottom, 12) }
                        }
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 10)
            }
        }
        .onAppear { if let t = app.profileTab { tab = t; if t == .look { cat = .suit }; app.profileTab = nil } }
        .fullScreenCover(isPresented: $codex) { CodexSheet46().environmentObject(store) }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self) {
                    await MainActor.run {
                        if store.setPhoto(d) { app.say(T("Photo set. Friends see it in rooms and matches.", "انحطت الصورة. أصدقاءك يشوفوها بالغرف والمباريات.")) }
                        else { app.say(T("That picture could not be used.", "هاي الصورة ما تنفع.")) }
                        pick = nil
                    }
                }
            }
        }
        .accessibilityIdentifier("screen.profile")
    }

    // MARK: left: banner + card + badges + photo

    private func leftColumn(_ p: Profile) -> some View {
        VStack(spacing: 8) {
            // build 41 (owner IMG_0366): banner and name card are one header; the default banner has real art
            ProfileHeader41(profile: p).frame(height: 156)
            HStack(spacing: 8) {
                PhotosPicker(selection: $pick, matching: .images) {
                    Label(p.x40.hasPhoto ? T("Change photo", "غيّر الصورة") : T("Add photo", "أضف صورة"), systemImage: "camera.fill")
                        .font(Theme.label(11, .bold)).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 10).frame(height: 30).background(Capsule().fill(Theme.teal))
                }
                .accessibilityIdentifier("profile.photo")
                if p.x40.hasPhoto {
                    Button { store.update { $0.x40.usePhoto.toggle() } } label: {
                        Text(p.x40.usePhoto ? T("Use avatar", "رجّع الرمز") : T("Use photo", "استعمل الصورة")).font(Theme.label(11, .bold)).foregroundStyle(Theme.text)
                            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 10).frame(height: 30).background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                    Button { store.removePhoto() } label: {
                        Image(systemName: "trash").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.danger)
                            .frame(width: 30, height: 30).background(Circle().fill(Color.black.opacity(0.55)))
                    }
                }
                Spacer(minLength: 0)
            }
            Text(T("Your photo stays on this phone and is shown only to friends you play with. They can hide or report it.",
                   "صورتك تبقى بجهازك وتنعرض بس للأصدقاء اللي تلعب وياهم. يكدرون يخفوها أو يبلّغون عنها."))
                .font(Theme.label(9.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            pinnedRow(p)
        }
    }

    private func pinnedRow(_ p: Profile) -> some View {
        HStack(spacing: 8) {
            Text(T("PINNED", "المثبّتة")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
            ForEach(0..<3, id: \.self) { i in
                if i < p.x40.pins.count, let a = Achievements40.item(p.x40.pins[i]) {
                    MedalView(a: a, size: 30)
                } else {
                    Circle().stroke(Theme.steel.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3])).frame(width: 30, height: 30)
                }
            }
            Spacer(minLength: 0)
            Button { tab = .achievements } label: {
                Text(T("Choose", "اختر")).font(Theme.label(11, .bold)).foregroundStyle(Theme.amberHot)
            }
        }
        .padding(8)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(ProfileTab.allCases) { t in
                Button { Haptics.shared.tick(); withAnimation(.easeOut(duration: 0.15)) { tab = t } } label: {
                    Text(t.title).font(Theme.label(11, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(tab == t ? Color.black : Theme.text)
                        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 28)
                        .background(Plate(cut: 5).fill(tab == t ? AnyShapeStyle(Theme.amberHot) : AnyShapeStyle(Color.black.opacity(0.5))))
                }
                .buttonStyle(PressScale())
                .accessibilityIdentifier("profile.tab." + t.rawValue)
            }
        }
    }

    @ViewBuilder private func content(_ p: Profile, _ size: CGSize) -> some View {
        switch tab {
        case .overview: overview(p)
        case .mastery: MasteryPanel(profile: p)
        case .achievements: AchievementWall(profile: p, pinnable: true) { store.togglePin($0) }
        case .look: look(p)
        case .history: historyPanel(p)
        }
    }

    // MARK: overview

    private func overview(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GlassPanel(tint: p.band.color) {
                VStack(spacing: 6) {
                    HStack {
                        Text(T("LEVEL ", "المستوى ") + "\(p.level)").font(Theme.title(18)).foregroundStyle(p.band.color).lineLimit(1).fixedSize()
                        Text(p.band.name).font(Theme.label(11, .heavy)).foregroundStyle(p.band.color.opacity(0.8)).lineLimit(1)
                        Spacer()
                        let i = Progression.into(p.xp)
                        Text("\(i.have.compact) / \(i.need.compact) XP").font(Theme.number(12)).foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
                    }
                    ProgressView(value: p.levelProgress).tint(p.band.color)
                    let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                    LazyVGrid(columns: cols, spacing: 6) {
                        statTile(T("Matches", "الجولات"), p.matches.compact)
                        statTile(T("Drones down", "درونات مطيّحة"), p.kills.compact)
                        statTile(T("Accuracy", "الدقة"), p.shots == 0 ? "–" : "\(Int((Double(p.hits) / Double(p.shots) * 100).rounded()))%")
                        statTile(T("Best wave", "أعلى موجة"), "\(p.bestWave)")
                        statTile(T("Wins", "الانتصارات"), "\(p.wins) / \(p.matches)")
                        statTile(T("Time played", "وقت اللعب"), p.playTimeText)
                        statTile(T("Collection", "المجموعة"), "\(p.cos.count + p.ownedSkins.count)")
                        statTile(T("Badges", "الأوسمة"), "\(Achievements40.unlocked(p).count)/\(Achievements40.all.count)")
                        statTile(T("Prestige", "برستيج"), "\(p.x.prestige)")
                    }
                    Text(T("A win: wave 6+ in Waves/Survival, 3,000+ in Time Attack, the goal reached in every other mode.", "الفوز: موجة ٦+ بالموجات/النجاة، ٣٬٠٠٠+ بسباق الوقت، وبباقي الأطوار توصل للهدف."))
                        .font(Theme.label(9.5)).foregroundStyle(Theme.dim).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
            ModeChart41(profile: p)
        }
    }

    private func statTile(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(Theme.label(9.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
            Text(b).font(Theme.number(15)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(Plate(cut: 5).fill(Color.white.opacity(0.05)))
    }

    // MARK: look

    private static let lookCats: [Cosmetic.Cat] = [.suit, .avatar, .frame, .banner, .card, .namecolor, .title, .victory, .background, .flag,
                                                   .beam, .trail, .hit, .kill, .crosshair, .hud, .glove, .emote, .charm, .muzzle, .music]

    private func look(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.lookCats) { c in
                        Button { Haptics.shared.tick(); cat = c } label: {
                            Label(c.title, systemImage: c.icon).font(Theme.label(11, .bold)).lineLimit(1)
                                .foregroundStyle(cat == c ? Color.black : Theme.text)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(Capsule().fill(cat == c ? Theme.teal : Color.black.opacity(0.5)))
                        }
                    }
                }
            }
            if cat == .suit { suitGrid(p) } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(Cosmetics.list(cat).filter { p.ownsCos($0.id) }) { c in
                    CosmeticCard(item: c, price: 0, owned: true, worn: (p.wearing(cat) ?? "\(cat.rawValue).default") == c.id)
                        .onTapGesture { Haptics.shared.tick(); store.wear(c.id); if c.cat == .music { SFX.shared.playMusic(Music40.track(c.id)) } }
                }
            }
            }
            Text(T("Get more in the Store, crates, the season pass and by playing.", "تحصل أكثر من المتجر والصناديق وتذكرة الموسم واللعب."))
                .font(Theme.label(10)).foregroundStyle(Theme.dim)
        }
    }

    /// Build 41 (owner items 8/9): every body, owned ones to wear, the rest with how to get them.
    private func suitGrid(_ p: Profile) -> some View {
        let worn = p.wearing(.suit) ?? "suit.default"
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
            ForEach(Cosmetics.list(.suit)) { c in
                let own = p.ownsCos(c.id)
                VStack(spacing: 3) {
                    SuitFigure(spec: Suits41.spec(c.id), weapon: worn == c.id ? p.equippedWeapon.id : nil, skin: p.equippedSkin)
                        .frame(height: 96)
                        .opacity(own ? 1 : 0.55)
                    Text(c.name).font(Theme.label(10, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    if worn == c.id {
                        Text(T("WEARING", "لابسه")).font(Theme.label(9, .heavy)).foregroundStyle(Theme.teal)
                    } else if own {
                        Text(T("Tap to wear", "اضغط حتى تلبسه")).font(Theme.label(9)).foregroundStyle(Theme.dim)
                    } else {
                        Text(Suits41.how(c)).font(Theme.label(9, .semibold)).foregroundStyle(Theme.amberHot).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .padding(5)
                .tierFrame(c.rarity, selected: worn == c.id)
                .onTapGesture {
                    Haptics.shared.tick()
                    if own { store.wear(c.id) }
                    else if c.price > 0 { app.storeTab = StoreTab.frames.rawValue; app.go(.store) }
                    else { app.say(Suits41.how(c)) }
                }
                .accessibilityIdentifier("look.suit." + c.id)
            }
        }
    }

    // MARK: history

    private func historyPanel(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if p.history.isEmpty {
                Text(T("Play a match to start your history.", "العب جولة حتى يبدأ سجلك.")).font(Theme.label(13)).foregroundStyle(Theme.dim)
            }
            HStack(spacing: 8) {
                Text("").frame(width: 16)
                Text(T("MODE", "الطور")).frame(maxWidth: .infinity, alignment: .leading)
                Text(T("SCORE", "النقاط")).frame(width: 54, alignment: .trailing)
                Text(T("KILLS", "تدمير")).frame(width: 36, alignment: .trailing)
                Text(T("ACC", "الدقة")).frame(width: 34, alignment: .trailing)
                Text(T("TIME", "المدة")).frame(width: 40, alignment: .trailing)
                Text(T("WHEN", "متى")).frame(width: 52, alignment: .trailing)
            }
            .font(Theme.label(9, .heavy)).foregroundStyle(Theme.dim)
            ForEach(p.history) { h in
                HStack(spacing: 8) {
                    Image(systemName: h.win ? "checkmark.seal.fill" : "xmark.seal").font(.system(size: 12)).foregroundStyle(h.win ? Theme.teal : Theme.dim).frame(width: 16)
                    Text(GameMode(rawValue: h.mode)?.title ?? h.mode).font(Theme.label(11, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(h.score.compact).font(Theme.number(11)).foregroundStyle(Theme.amberHot).lineLimit(1).frame(width: 54, alignment: .trailing)
                    Text("\(h.kills)").font(Theme.number(11)).foregroundStyle(Theme.text).lineLimit(1).frame(width: 36, alignment: .trailing)
                    Text("\(h.accuracy)%").font(Theme.number(11)).foregroundStyle(Theme.dim).lineLimit(1).frame(width: 34, alignment: .trailing)
                    Text(h.seconds.map { String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) } ?? "–").font(Theme.number(11)).foregroundStyle(Theme.dim).lineLimit(1).frame(width: 40, alignment: .trailing)
                    Text(Self.ago(h.date)).font(Theme.label(10)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7).frame(width: 52, alignment: .trailing)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("history")
    }

    /// "5m ago" / "2h ago" / "3d ago" (one short word, never two lines).
    static func ago(_ t: Double, now: Date = Date()) -> String {
        let s = max(0, Int(now.timeIntervalSince1970 - t))
        if s < 3_600 { return T("\(max(1, s / 60))m ago", "قبل \(max(1, s / 60))د") }
        if s < 86_400 { return T("\(s / 3_600)h ago", "قبل \(s / 3_600)س") }
        return T("\(s / 86_400)d ago", "قبل \(s / 86_400)ي")
    }

}

/// The picture that Share sends: banner, player card, level, key stats, the game name.
struct ShareCard40: View {
    let profile: Profile
    var body: some View {
        let p = profile
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .leading) {
                if let b = Cosmetics.item(p.wearing(.banner) ?? "banner.default") { BannerArt(item: b) }
                Wordmark(size: 22, flare: false).padding(.leading, 12)
            }
            .frame(height: 50)
            PlayerCard(profile: p).frame(height: 112)
            HStack(spacing: 14) {
                shareStat(T("Level", "المستوى"), "\(p.level)")
                shareStat(T("Drones", "درونات"), p.kills.compact)
                shareStat(T("Best wave", "أعلى موجة"), "\(p.bestWave)")
                shareStat(T("Badges", "الأوسمة"), "\(Achievements40.unlocked(p).count)")
            }
            .padding(.horizontal, 10)
            Text("Babylon AR · " + T("laser battles in your room", "معارك ليزر بغرفتك")).font(Theme.label(11, .semibold)).foregroundStyle(Theme.dim).padding(.horizontal, 10)
        }
        .padding(12)
        .frame(width: 420)
        .background(LinearGradient(colors: [Color(hex: 0x1A222A), Color(hex: 0x07090B)], startPoint: .top, endPoint: .bottom))
        .preferredColorScheme(.dark)
    }
    private func shareStat(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).font(Theme.label(10, .semibold)).foregroundStyle(Theme.dim)
            Text(b).font(Theme.number(18)).foregroundStyle(Theme.text)
        }
    }
}

// MARK: - Mastery

struct MasteryPanel: View {
    let profile: Profile
    var body: some View {
        let p = profile
        let fav = Catalog.weapon(p.favouriteWeapon)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Ellipse().fill(RadialGradient(colors: [fav.beamColor.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 90)).frame(height: 40).offset(y: 40)
                    WeaponStage(weapon: fav, skin: p.skin(for: fav.id))
                }
                .frame(width: 210, height: 118)
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("FAVOURITE WEAPON", "السلاح المفضل")).font(Theme.label(10, .heavy)).foregroundStyle(Theme.dim)
                    Text(fav.name).font(Theme.title(18)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    let lv = p.mastery(fav.id)
                    Text(T("Mastery ", "الإتقان ") + "\(lv) · " + Mastery40.title(lv)).font(Theme.label(12, .heavy)).foregroundStyle(Mastery40.color(lv))
                    Text(T("Each mastery level gives shards. Levels come from drones destroyed with that weapon.", "كل مستوى إتقان يعطيك شظايا. المستويات تجي من الدرونات اللي تطيّحها بذاك السلاح."))
                        .font(Theme.label(9.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(8)
            .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
            ForEach(Catalog.weapons) { w in row(w, p) }
        }
    }
    private func row(_ w: Weapon, _ p: Profile) -> some View {
        let k = p.x40.weaponKills[w.id] ?? 0
        let lv = Mastery40.level(k)
        let next = Mastery40.next(k)
        let prev = lv == 0 ? 0 : Mastery40.kills[lv - 1]
        let frac = next.map { Double(k - prev) / Double(max(1, $0 - prev)) } ?? 1
        return HStack(spacing: 8) {
            Art.image(Art.thumb(w.id, p.skin(for: w.id))).resizable().scaledToFit().frame(width: 70, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(w.name).font(Theme.label(11, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer()
                    Text(T("LV ", "مستوى ") + "\(lv)").font(Theme.number(11)).foregroundStyle(Mastery40.color(lv)).lineLimit(1).fixedSize()
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.1))
                        Capsule().fill(Mastery40.color(max(1, lv))).frame(width: max(3, g.size.width * CGFloat(frac)))
                    }
                }
                .frame(height: 4)
                .environment(\.layoutDirection, .leftToRight)
                HStack(spacing: 8) {
                    Text(T("Kills ", "تدمير ") + k.compact).font(Theme.label(9.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    Text(T("Matches ", "مباريات ") + "\(p.x40.weaponMatches[w.id] ?? 0)").font(Theme.label(9.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    Spacer()
                    if let n = next {
                        Text(T("Next: \(n) kills · +\(Mastery40.reward(lv + 1)) shards", "الجاي: \(n) تدمير · +\(Mastery40.reward(lv + 1)) شظية")).font(Theme.label(9.5, .semibold)).foregroundStyle(Theme.teal).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        Text(T("MASTERED", "متقن")).font(Theme.label(9.5, .heavy)).foregroundStyle(Rarity.mythic.color)
                    }
                }
            }
        }
        .padding(6)
        .background(Plate(cut: 6).fill(Color.black.opacity(0.4)))
    }
}

// MARK: - Per-mode stats chart

struct ModeStatsChart: View {
    let profile: Profile
    @State private var mode: GameMode = .waves
    var body: some View {
        let p = profile
        let played = GameMode.allCases.filter { (p.x40.modePlays[$0.rawValue] ?? 0) > 0 || p.bests[$0.rawValue] != nil }
        let list = played.isEmpty ? [GameMode.waves, .timeAttack, .bossRush] : played
        let fromHistory: [Int] = Array(p.history.filter { $0.mode == mode.rawValue }.map { $0.score }.reversed())
        let scores: [Int] = p.x40.modeScores[mode.rawValue] ?? fromHistory
        let top = max(1, scores.max() ?? 1)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(T("PER MODE", "حسب الطور")).font(Theme.label(11, .heavy)).foregroundStyle(Theme.teal)
                Spacer()
                Text(T("Plays ", "لعبات ") + "\(p.x40.modePlays[mode.rawValue] ?? 0)").font(Theme.label(10)).foregroundStyle(Theme.dim)
                Text(T("Best ", "الأفضل ") + (p.bests[mode.rawValue].map { mode.lowerIsBetter ? Clock.text(Double($0) / 100) : $0.compact } ?? "–"))
                    .font(Theme.number(11)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(list) { m in
                        Button { mode = m } label: {
                            Text(m.title).font(Theme.label(10, .bold)).lineLimit(1)
                                .foregroundStyle(mode == m ? Color.black : Theme.text)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(mode == m ? m.tint : Color.black.opacity(0.5)))
                        }
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 4) {
                if scores.isEmpty {
                    Text(T("Play this mode to see your last 12 scores here.", "العب هالطور حتى تشوف آخر ١٢ نتيجة هنا.")).font(Theme.label(11)).foregroundStyle(Theme.dim)
                        .frame(maxWidth: .infinity, minHeight: 70)
                } else {
                    ForEach(Array(scores.enumerated()), id: \.offset) { i, v in
                        VStack(spacing: 2) {
                            Text(v.compact).font(Theme.number(8)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.5)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(LinearGradient(colors: [mode.tint, mode.tint.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                                .frame(height: max(4, 62 * CGFloat(v) / CGFloat(top)))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 80, alignment: .bottom)
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(10)
        .background(Plate(cut: 8).fill(Color.black.opacity(0.45)))
        .accessibilityIdentifier("modeChart")
    }
}

// MARK: - Achievements wall (also a screen from Home)

struct AchievementWall: View {
    let profile: Profile
    var pinnable = false
    var pin: (String) -> Void = { _ in }
    var body: some View {
        let p = profile
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(T("\(Achievements40.unlocked(p).count) of \(Achievements40.all.count) badges", "\(Achievements40.unlocked(p).count) من \(Achievements40.all.count) وسام"))
                    .font(Theme.label(11, .heavy)).foregroundStyle(Theme.amberHot)
                Spacer()
                if pinnable { Text(T("Tap a badge you earned to pin it (3 max)", "اضغط على وسام ربحته حتى تثبّته (٣ بالأكثر)")).font(Theme.label(9.5)).foregroundStyle(Theme.dim) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(Achievements40.all) { a in
                    let done = a.done(p)
                    let pinned = p.x40.pins.contains(a.id)
                    VStack(spacing: 3) {
                        MedalView(a: a, done: done, size: 38)
                        Text(a.title).font(Theme.label(10, .bold)).foregroundStyle(done ? Theme.text : Theme.dim).lineLimit(1).minimumScaleFactor(0.6)
                        Text(a.detail).font(Theme.label(8.5)).foregroundStyle(Theme.dim).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                            .frame(height: 22)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.1))
                                Capsule().fill(a.color).frame(width: max(2, g.size.width * CGFloat(a.progress(p))))
                            }
                        }
                        .frame(height: 3)
                        .environment(\.layoutDirection, .leftToRight)
                    }
                    .padding(5)
                    .background(Plate(cut: 6).fill(pinned ? a.color.opacity(0.22) : Color.black.opacity(0.4)))
                    .overlay(Plate(cut: 6).stroke(pinned ? a.color : Theme.steel.opacity(0.15), lineWidth: pinned ? 1.5 : 1))
                    .onTapGesture { if pinnable && done { Haptics.shared.tick(); pin(a.id) } }
                    .accessibilityIdentifier("badge." + a.id)
                }
            }
        }
    }
}

struct AchievementsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    var body: some View {
        ZStack {
            MenuBackdrop(fallback: "bg_results", dim: 0.5)
            ScreenAmbience(kind: .profile)
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    BackButton(title: T("ACHIEVEMENTS", "الإنجازات")) { app.go(.home) }
                    Spacer()
                    CurrencyChip(amount: store.profile.sparks)
                }
                ScrollView(.vertical, showsIndicators: false) {
                    AchievementWall(profile: store.profile, pinnable: true) { store.togglePin($0) }.padding(.bottom, 12)
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 10)
        }
        .accessibilityIdentifier("screen.achievements")
    }
}
