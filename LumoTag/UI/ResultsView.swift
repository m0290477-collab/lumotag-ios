import SwiftUI

/// Build 41 (owner IMG_0364: "everything overlaps"): the results screen is laid out in columns instead of absolute
/// positions, so nothing can sit on anything else: a smaller title on top, the player's body in its victory pose on the
/// left, the podium of the player's own best 3 runs of this mode in the middle, and the stats with CONTINUE on the
/// right. The XP bar fills from the old total to the new one and shows a level-up.
struct ResultsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @State private var t: Double = 0
    @State private var flying = false
    @State private var shownSparks: Int?
    @State private var appear = false
    @State private var barLevel = 1
    @State private var barProgress: Double = 0
    @State private var levelUp = false
    /// b43: Game Center top players of this mode (when signed in), else the player's own best runs.
    @State private var gcRows: [GameCenter.Row] = []

    var body: some View {
        let r = app.lastResult ?? MatchResult(mode: .waves, score: 0, shots: 0, hits: 0, kills: 0, wave: 1, seconds: 0, victory: false, sparks: 0, xp: 0, ranked: false)
        let p = store.profile
        GeometryReader { g in
            // build 41: iPad menus are scaled up as a whole (PadMenuScale), so no extra iPad factor here
            let s: CGFloat = max(0.8, min(1.0, g.size.height / 430))
            let panelW: CGFloat = min(330 * s, max(230, g.size.width * 0.28))
            let topH: CGFloat = 54 * s
            let bodyH: CGFloat = max(120, g.size.height - topH - 22)
            ZStack {
                Backdrop(name: "bg_results41", dim: 0.1)
                Embers()
                VStack(spacing: 6) {
                    ZStack {
                        TitlePlate(text: title(r), size: 30 * s)
                            .frame(maxWidth: min(460 * s, g.size.width * 0.42))
                            .scaleEffect(appear ? 1 : 1.3).opacity(appear ? 1 : 0)
                        HStack {
                            // b46: Cylinder-Seal share card of this run
                            if r.ranked && r.score > 0 {
                                Button { Haptics.shared.ui(); SealCard46.present(r, p) } label: {
                                    Label(T("Seal & share", "اختم وشارك"), systemImage: "seal.fill").font(Theme.label(12 * s, .bold)).foregroundStyle(Color(hex: 0xFFD27A))
                                        .padding(.horizontal, 10).frame(height: 32 * s).background(Capsule().fill(Color.black.opacity(0.55)))
                                }
                                .accessibilityIdentifier("results.seal")
                            }
                            Spacer()
                            CurrencyChip(amount: shownSparks ?? p.sparks)
                        }
                    }
                    .frame(height: topH)
                    HStack(alignment: .bottom, spacing: 14 * s) {
                        hero(r, p, s: s)
                            .frame(width: g.size.width * 0.22, height: bodyH)
                            .scaleEffect(appear ? 1 : 0.85, anchor: .bottom)
                            .opacity(appear ? 1 : 0)
                        bestRuns(r, p, s: s)
                            .frame(maxWidth: .infinity)
                            .frame(height: bodyH * 0.82)
                            .opacity(appear ? 1 : 0)
                        VStack(spacing: 10 * s) {
                            statsPanel(r, p, s: s, width: panelW - 28)
                            AmberButton(title: T("CONTINUE", "استمرار"), height: 48 * s, minWidth: panelW) { app.go(.home) }
                                .accessibilityIdentifier("results.continue")
                        }
                        .frame(width: panelW)
                        .frame(height: bodyH, alignment: .center)
                        .offset(x: appear ? 0 : 60).opacity(appear ? 1 : 0)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 22).padding(.vertical, 8)
                // reward fly-to-counter
                if flying {
                    ForEach(0..<min(8, max(1, r.sparks / 20)), id: \.self) { i in
                        FlyingCrystal(from: CGPoint(x: g.size.width - panelW * 0.7, y: g.size.height * 0.62), to: CGPoint(x: g.size.width - 120, y: 32), delay: Double(i) * 0.06)
                    }
                }
            }
        }
        .onAppear { run(r) }
        .task {
            guard !SnapshotEnv.active, GameCenter.shared.isSignedIn, r.ranked else { return }
            if let got = await GameCenter.shared.load(r.mode) { gcRows = Array(got.rows.prefix(5)) }
        }
        .accessibilityIdentifier("screen.results")
    }

    // MARK: parts

    /// The player's body in its victory pose (a raised weapon on a win / record), the victory emote at its feet.
    private func hero(_ r: MatchResult, _ p: Profile, s: CGFloat) -> some View {
        let cheer = r.isWin || app.lastNewBest
        return ZStack(alignment: .bottom) {
            SuitFigure(spec: Suits41.spec(p.wearing(.suit)), weapon: p.equippedWeapon.id, skin: p.equippedSkin, victory: cheer)
            if cheer, let v = p.wearing(.victory).flatMap({ Cosmetics.item($0) }) {
                VictorySwatch(item: v)
                    .frame(width: 60 * s, height: 60 * s)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .accessibilityIdentifier("results.hero")
    }

    /// Build 43 (owner IMG_0393: "1-2-3, who is who?"): a clear list instead of the empty podium. Signed in to Game
    /// Center: the real top players of this mode (rank, name, score; your row highlighted). Otherwise: your own best runs
    /// of this mode with the date and kills; the run just played is marked. Only places that exist are shown.
    private struct BestRow: Identifiable { let id: String; let rank: Int; let title: String; let detail: String; let value: String; let me: Bool }

    private func rows(_ r: MatchResult, _ p: Profile) -> (gc: Bool, list: [BestRow]) {
        if !gcRows.isEmpty {
            return (true, gcRows.map { BestRow(id: $0.id, rank: $0.rank, title: $0.name, detail: "", value: value(r.mode, $0.value), me: $0.me) })
        }
        let df = DateFormatter(); df.locale = Locale(identifier: L.isAR ? "ar" : "en_US"); df.setLocalizedDateFormatFromTemplate("MMMd")
        let mine = p.history.filter { $0.mode == r.mode.rawValue && ($0.score > 0 || $0.victory) }
        let sorted = r.mode.lowerIsBetter
            ? mine.filter { $0.victory }.sorted { ($0.seconds ?? 9e9) < ($1.seconds ?? 9e9) }
            : mine.sorted { $0.score > $1.score }
        let newest = p.history.first?.date
        return (false, sorted.prefix(5).enumerated().map { i, m in
            let v = r.mode.lowerIsBetter ? Clock.text(m.seconds ?? 0) : m.score.grouped
            return BestRow(id: "\(m.date)", rank: i + 1, title: df.string(from: Date(timeIntervalSince1970: m.date)),
                           detail: T("\(m.kills) kills", "\(m.kills) تدمير"), value: v, me: m.date == newest)
        })
    }
    private func value(_ m: GameMode, _ v: Int) -> String { m.lowerIsBetter ? Clock.text(Double(v) / 100) : v.grouped }

    private func bestRuns(_ r: MatchResult, _ p: Profile, s: CGFloat) -> some View {
        let got = rows(r, p)
        return VStack(alignment: .leading, spacing: 6 * s) {
            HStack(spacing: 6) {
                Image(systemName: got.gc ? "gamecontroller.fill" : "list.number").font(.system(size: 12 * s, weight: .bold)).foregroundStyle(Theme.amberHot)
                Text((got.gc ? T("TOP PLAYERS · ", "أفضل اللاعبين · ") : T("YOUR BEST RUNS · ", "أفضل جولاتك · ")) + r.mode.title)
                    .font(Theme.label(12 * s, .heavy)).foregroundStyle(Theme.amberHot).lineLimit(1).minimumScaleFactor(0.6)
            }
            ForEach(got.list) { row in
                HStack(spacing: 8 * s) {
                    Text("\(row.rank)").font(Theme.number(15 * s)).foregroundStyle(row.rank <= 3 ? Color(hex: Self.stepColors[row.rank - 1]) : Theme.dim)
                        .frame(width: 26 * s)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.title).font(Theme.label(12 * s, .bold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                        if !row.detail.isEmpty { Text(row.detail).font(Theme.label(9.5 * s)).foregroundStyle(Theme.dim).lineLimit(1) }
                    }
                    Spacer(minLength: 4)
                    if row.me {
                        Text(got.gc ? T("YOU", "إنت") : T("THIS RUN", "هالجولة")).font(Theme.label(9 * s, .heavy)).foregroundStyle(.black)
                            .lineLimit(1).fixedSize().padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Theme.teal))
                    }
                    Text(row.value).font(Theme.number(15 * s)).foregroundStyle(row.me ? Theme.teal : Theme.text).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 10 * s).frame(height: 40 * s)
                .background(Plate(cut: 6).fill(row.me ? Theme.teal.opacity(0.16) : Color.black.opacity(0.45)))
                .overlay(Plate(cut: 6).stroke(row.me ? Theme.teal.opacity(0.8) : Color.white.opacity(0.1), lineWidth: row.me ? 1.5 : 1))
                .accessibilityIdentifier("results.row\(row.rank)")
            }
            if got.list.isEmpty {
                Text(r.ranked ? T("Finish a run to set your first best.", "كمّل جولة حتى تسجل أفضل نتيجة.") : T("This run does not count for bests.", "هالجولة ما تنحسب بالأفضل."))
                    .font(Theme.label(11 * s)).foregroundStyle(Theme.dim)
            }
            Spacer(minLength: 0)
        }
        .padding(10 * s)
        .frame(maxWidth: 380 * s)
        .background(Plate(cut: 10).fill(Color.black.opacity(0.35)))
        .environment(\.layoutDirection, L.layout)
        .accessibilityIdentifier("results.best")
    }

    /// Podium faces of the old results backdrop (1376 x 768 px; still used by the Ranks screen).
    static let faces: [CGPoint] = [CGPoint(x: 688, y: 612), CGPoint(x: 408, y: 636), CGPoint(x: 960, y: 644)]
    static let stepColors: [UInt32] = [0xFFB43C, 0xC9D2D8, 0xC97A3A]

    private func statsPanel(_ r: MatchResult, _ p: Profile, s: CGFloat, width: CGFloat) -> some View {
        GlassPanel(tint: Theme.amber) {
            VStack(spacing: 6 * s) {
                ResultStat41(label: T("Score", "النقاط"), amount: Double(r.score) * t, s: s) { Int($0).grouped }
                if r.mode == .bossRush && r.victory {
                    ResultStat41(label: T("Time", "الوقت"), amount: r.seconds * t, s: s) { Clock.text($0) }
                } else if r.mode == .waves || r.mode == .survival {
                    ResultStat41(label: T("Wave", "الموجة"), amount: Double(r.wave) * t, s: s) { "\(Int($0))" }
                } else if r.mode == .station {
                    ResultStat41(label: T("Phase", "المرحلة"), amount: Double(r.wave) * t, s: s) { "\(Int($0))" }
                }
                ResultStat41(label: T("Kills", "التدمير"), amount: Double(r.kills) * t, s: s) { "\(Int($0))" }
                ResultStat41(label: T("Accuracy", "الدقة"), amount: Double(r.accuracy) * t, s: s) { "\(Int($0))%" }
                HStack(spacing: 8) {
                    CrystalIcon(size: 24 * s)
                    CountUp(value: Double(r.sparks) * t) { "+\(Int($0))" }.font(Theme.number(21 * s)).foregroundStyle(Theme.text)
                        .lineLimit(1).fixedSize()
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("+\(p.x.lastXP) XP").font(Theme.label(12 * s, .bold)).foregroundStyle(Theme.teal).lineLimit(1).fixedSize()
                        if app.lastLP > 0 && p.settings.leagueNotes {
                            Text("+\(app.lastLP) LP").font(Theme.label(11 * s, .bold)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 6 * s)
                .background(Plate(cut: 6).fill(Theme.amber.opacity(0.12)))
                .overlay(Plate(cut: 6).stroke(Theme.amber.opacity(0.6), lineWidth: 1))
                xpBar(s: s)
            }
            .frame(width: width)
        }
        .environment(\.layoutDirection, L.layout)
        .accessibilityIdentifier("results.stats")
    }

    private func xpBar(s: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(T("LV ", "مستوى ") + "\(barLevel)").font(Theme.label(12 * s, .bold)).foregroundStyle(Theme.text).lineLimit(1).fixedSize()
                Spacer(minLength: 2)
                if levelUp {
                    Text(T("LEVEL UP!", "مستوى جديد!")).font(Theme.label(12 * s, .heavy)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
                        .transition(.scale.combined(with: .opacity))
                }
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                GeometryReader { g in
                    Capsule().fill(levelUp ? Theme.amberHot : Theme.teal)
                        .frame(width: max(4, g.size.width * CGFloat(min(1, max(0, barProgress)))))
                }
            }
            .frame(height: 7 * s)
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityIdentifier("results.xpbar")
    }

    private func title(_ r: MatchResult) -> String {
        if r.victory { return T("VICTORY", "نصر") }
        if app.lastNewBest { return T("NEW RECORD", "رقم جديد") }
        if r.mode == .waves { return T("WAVE ", "موجة ") + "\(r.wave)" }
        return T("DEFEATED", "خسرت")
    }

    private func run(_ r: MatchResult) {
        let after = store.profile.xp
        let before = max(0, after - store.profile.x.lastXP)
        let l0 = Progression.level(before), l1 = Progression.level(after)
        let p1 = Progression.progress(after)
        if SnapshotEnv.active {
            t = 1; appear = true; barLevel = l1; barProgress = p1; levelUp = l1 > l0
            return
        }
        barLevel = l0
        barProgress = Progression.progress(before)
        shownSparks = app.lastSparksBefore
        withAnimation(.spring(duration: 0.6)) { appear = true }
        SFX.shared.play(r.victory ? "spin_win" : "ability_on", volume: 0.8)
        withAnimation(.easeOut(duration: 1.4).delay(0.4)) { t = 1 }
        // XP bar: fills from the old total; on a level-up it fills, flashes LEVEL UP and starts the new level
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if l1 > l0 {
                withAnimation(.easeIn(duration: 0.6)) { barProgress = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                    barLevel = l1
                    barProgress = 0
                    withAnimation(.spring(duration: 0.4)) { levelUp = true }
                    Haptics.shared.reward()
                    SFX.shared.play("spin_win", volume: 0.7)
                    withAnimation(.easeOut(duration: 0.7)) { barProgress = p1 }
                }
            } else {
                withAnimation(.easeOut(duration: 0.9)) { barProgress = p1 }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            guard r.sparks > 0 else { shownSparks = nil; return }
            flying = true
            Haptics.shared.reward()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                withAnimation(.easeOut(duration: 0.4)) { shownSparks = nil }
                SFX.shared.play("spin_tick", volume: 0.6)
            }
        }
    }
}

/// One stat line of the results panel (sizes follow the screen).
struct ResultStat41: View {
    let label: String
    let amount: Double
    let s: CGFloat
    let format: (Double) -> String
    var body: some View {
        HStack {
            Text(label).font(Theme.label(15 * s, .medium)).foregroundStyle(Theme.text.opacity(0.9)).lineLimit(1)
            Spacer(minLength: 4)
            CountUp(value: amount, make: format).font(Theme.number(18 * s)).foregroundStyle(Theme.amberHot).lineLimit(1).fixedSize()
        }
    }
}

enum SnapshotEnv { static var active = false }

struct StatRow: View {
    let label: String
    let amount: Double
    let format: (Double) -> String
    var body: some View {
        HStack {
            Text(label).font(Theme.label(17, .medium)).foregroundStyle(Theme.text.opacity(0.9))
            Spacer()
            CountUp(value: amount, make: format).font(Theme.number(20)).foregroundStyle(Theme.amberHot)
        }
    }
}

/// A number that counts up when its value animates.
struct CountUp: View, Animatable {
    var value: Double
    let make: (Double) -> String
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(make(value)) }
}

struct LevelBar: View {
    let level: Int
    let progress: Double
    var body: some View {
        HStack(spacing: 8) {
            Text(T("LV ", "مستوى ") + "\(level)").font(Theme.label(12, .bold)).foregroundStyle(Theme.text)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                GeometryReader { g in Capsule().fill(Theme.teal).frame(width: max(4, g.size.width * CGFloat(progress))) }
            }
            .frame(height: 6)
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

struct TitlePlate: View {
    let text: String
    /// Build 41: the results title is smaller (owner IMG_0364).
    var size: CGFloat = 54
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .black).width(.expanded))
            .foregroundStyle(LinearGradient(colors: [Theme.amberHot, Color(hex: 0xF28A1E), Color(hex: 0xB8540E)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Theme.amber.opacity(0.8), radius: 10)
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, size * 0.63).padding(.vertical, size * 0.15)
            .background(Hex(cut: 16).fill(LinearGradient(colors: [Color(hex: 0x22292F), Color(hex: 0x0D1114)], startPoint: .top, endPoint: .bottom)))
            .overlay(Hex(cut: 16).stroke(Theme.amber, lineWidth: 2))
            .overlay(Hex(cut: 16).inset(by: -6).stroke(Theme.steel.opacity(0.35), lineWidth: 1))
            .frame(maxWidth: 560)
    }
}

struct FlyingCrystal: View {
    let from: CGPoint
    let to: CGPoint
    let delay: Double
    @State private var go = false
    var body: some View {
        CrystalIcon(size: 28)
            .position(go ? to : from)
            .scaleEffect(go ? 0.6 : 1.1)
            .opacity(go ? 0 : 1)
            .onAppear { withAnimation(.easeIn(duration: 0.6).delay(delay)) { go = true } }
            .allowsHitTesting(false)
    }
}
