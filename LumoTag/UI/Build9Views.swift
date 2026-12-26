import AVFoundation
import SwiftUI

// MARK: - Rank ladder (by level, with one-time Sparks rewards)

struct RankStep: Identifiable {
    let id: Int
    let level: Int
    let en: String
    let ar: String
    let reward: Int
    var name: String { L.lang == .ar ? ar : en }
    static let ladder: [RankStep] = [
        RankStep(id: 0, level: 1, en: "Sumerian Soldier", ar: "جندي سومري", reward: 0),
        RankStep(id: 1, level: 5, en: "Guardian of Ur", ar: "حارس أور", reward: 200),
        RankStep(id: 2, level: 10, en: "Knight of Babylon", ar: "فارس بابل", reward: 400),
        RankStep(id: 3, level: 18, en: "Lion of Ishtar", ar: "أسد عشتار", reward: 800),
        RankStep(id: 4, level: 30, en: "King of the Two Rivers", ar: "ملك الرافدين", reward: 1500),
    ]
    static func current(level: Int) -> RankStep { ladder.last { level >= $0.level } ?? ladder[0] }
    static func next(level: Int) -> RankStep? { ladder.first { level < $0.level } }
}

extension ProfileStore {
    /// Pays every reached rank's reward once (kept in a hidden counter so it survives restarts).
    @discardableResult
    func payRanks() -> Int {
        let lv = Progression.level(for: profile.xp).level
        let paid = profile.modeWins["_rankPaid"] ?? 0
        let reached = RankStep.ladder.filter { lv >= $0.level }.count
        guard reached > paid else { return 0 }
        let add = RankStep.ladder[paid..<reached].reduce(0) { $0 + $1.reward }
        var p = profile
        p.modeWins["_rankPaid"] = reached
        p.sparks += add
        profile = p
        return add
    }
}

struct RankBadge: View {
    let step: RankStep
    var size: CGFloat = 44
    var body: some View {
        ZStack {
            ZigguratShape(steps: 3).fill(LinearGradient(colors: [Theme.lapis, Theme.lapisDeep], startPoint: .top, endPoint: .bottom))
            ZigguratShape(steps: 3).stroke(Theme.gold, lineWidth: 1.2)
            Text("\(step.id + 1)").font(Theme.num(size * 0.42)).foregroundStyle(Theme.goldHi).offset(y: size * 0.08)
        }
        .frame(width: size, height: size * 0.8)
    }
}

// MARK: - Player card (Home), build 8 style: name, level, stats; rank + today's challenges sit behind one button

struct ProfileCard: View {
    var spin: () -> Void = {}
    var progress: () -> Void = {}
    @EnvironmentObject var store: ProfileStore
    @ObservedObject var gc = GameCenter.shared
    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let rank = RankStep.current(level: lv.level)
        let ar = L.lang == .ar
        let ready = store.dailyChallenges.filter { store.dailyProgress($0) >= $0.goal && !store.profile.dailyClaimed.contains($0.id) }.count
        VStack(alignment: .leading, spacing: 5) {
            Text(gc.isSignedIn ? gc.alias : store.profile.name).font(Theme.title(15)).foregroundStyle(.white).lineLimit(1)
            Text(rank.name).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.teal).lineLimit(1)
            ProgressView(value: Double(lv.into), total: Double(max(1, lv.needed))).tint(Theme.teal)
            Text("\(lv.into) / \(lv.needed) XP").font(Theme.body(10)).foregroundStyle(Theme.dim)
            Divider().overlay(Color.white.opacity(0.15))
            statRow("trophy.fill", L.t("stats.wins"), "\(store.profile.stats.wins)")
            statRow("water.waves", L.t("stats.bestWave"), "\(store.profile.stats.bestWave)")
            statRow("scope", L.t("stats.tags"), "\(store.profile.stats.tags)")
            Spacer(minLength: 0)
            Button { Haptics.shared.tap(); progress() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checklist")
                    Text(ar ? "تحديات اليوم والرتب" : "Challenges & ranks").lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    if ready > 0 { Text("\(ready)").font(Theme.body(11, .black)).foregroundStyle(.black).frame(width: 18, height: 18).background(Circle().fill(Theme.amber)) }
                }
                .font(Theme.body(11, .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
            }
            .accessibilityIdentifier("progressButton")
            if store.canSpin() {
                Button { spin() } label: {
                    Label(L.t("spin.ready"), systemImage: "gift.fill").font(Theme.body(11.5, .heavy))
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [Theme.amber, Theme.magenta], startPoint: .leading, endPoint: .trailing)))
                        .foregroundStyle(.black)
                }
                .accessibilityIdentifier("dailyBanner")
            }
        }
        .padding(10)
        .frame(width: 172)
        .frame(maxHeight: .infinity)
        .background(MenuPanel())
    }
    private func statRow(_ sym: String, _ name: String, _ value: String) -> some View {
        HStack {
            Image(systemName: sym).foregroundStyle(Theme.teal).frame(width: 18)
            Text(name).font(Theme.body(10.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1)
            Spacer()
            Text(value).font(Theme.num(12)).foregroundStyle(.white)
        }
    }
}

/// Sheet: today's challenges (claim Sparks) and the rank ladder. Plain build 8 lists.
struct ProgressSheet: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let ar = L.lang == .ar
        let lv = Progression.level(for: store.profile.xp).level
        ZStack {
            Theme.navy.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text((ar ? "التحديات والرتب" : "Challenges & ranks").uppercased()).font(Theme.display(MenuMetrics.title)).foregroundStyle(.white)
                    Spacer()
                    CircleIconButton(symbol: "xmark") { dismiss() }.accessibilityIdentifier("closeSheet")
                }
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ar ? "تحديات اليوم" : "TODAY'S CHALLENGES").font(Theme.body(12, .heavy)).foregroundStyle(Theme.teal)
                        ForEach(store.dailyChallenges) { c in DailyRow(c: c) }
                        Text(ar ? "تتجدد كل يوم." : "New ones every day.").font(Theme.body(10)).foregroundStyle(Theme.dim)
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(MenuPanel())
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ar ? "الرتب" : "RANKS").font(Theme.body(12, .heavy)).foregroundStyle(Theme.teal)
                            ForEach(RankStep.ladder) { r in
                                HStack(spacing: 8) {
                                    Image(systemName: lv >= r.level ? "checkmark.circle.fill" : "lock.fill")
                                        .foregroundStyle(lv >= r.level ? Theme.teal : Theme.dim).frame(width: 20)
                                    Text(r.name).font(Theme.body(12, .heavy)).foregroundStyle(lv >= r.level ? .white : Theme.dim).lineLimit(1)
                                    Spacer()
                                    Text(L.f("home.level", r.level)).font(Theme.body(11, .bold)).foregroundStyle(Theme.dim)
                                    if r.reward > 0 { Text("✦\(r.reward)").font(Theme.body(11, .heavy)).foregroundStyle(Theme.amber) }
                                }
                            }
                        }
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(MenuPanel())
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progressSheet")
    }
}

private struct DailyRow: View {
    let c: DailyChallenge
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let p = store.dailyProgress(c)
        let done = p >= c.goal
        let claimed = store.profile.dailyClaimed.contains(c.id)
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(c.title).font(Theme.body(10, .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
                ProgressView(value: Double(p), total: Double(c.goal)).tint(done ? Theme.teal : Theme.gold)
            }
            Button {
                if store.claimDaily(c) { SFX.shared.play(.cache); Haptics.shared.success() }
            } label: {
                Text(claimed ? "✓" : "✦\(c.reward)").font(Theme.num(11)).frame(minWidth: 44).padding(.vertical, 3)
                    .background(Capsule().fill(done && !claimed ? Theme.gold : Color.white.opacity(0.08)))
                    .foregroundStyle(done && !claimed ? Color.black : Theme.dim)
            }
            .disabled(!done || claimed)
            .accessibilityIdentifier("daily_\(c.kind.rawValue)")
        }
    }
}

// MARK: - Settings rows

struct GameCenterRow: View {
    @ObservedObject var gc = GameCenter.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 10) {
            PlayerAvatar(size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Game Center").font(Theme.body(13, .heavy))
                Text(gc.isSignedIn ? gc.alias : (L.lang == .ar ? "ضيف (بدون Game Center)" : "Guest (no Game Center)"))
                    .font(Theme.body(11)).foregroundStyle(Theme.dim)
            }
            Spacer()
            if gc.isSignedIn {
                Button(L.lang == .ar ? "لوحة Game Center" : "Game Center") { gc.showDashboard(nil) }
                    .font(Theme.body(12, .heavy)).foregroundStyle(Theme.gold)
            } else {
                // build 18: always offered; when Apple will not show its sheet again, a hint says where to sign in
                Button(L.lang == .ar ? "تسجيل الدخول" : "Sign in") { gc.signIn() }
                    .font(Theme.body(12, .heavy)).foregroundStyle(Theme.gold)
                    .accessibilityIdentifier("gcSignIn")
            }
        }
        if let h = gc.hint, !gc.isSignedIn {
            Text(h).font(Theme.body(10.5)).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("gcHint")
        }
        }
    }
}

struct TitlePicker: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let unlocked = PlayerTitle.unlocked(store.profile)
        let cur = PlayerTitle.current(store.profile, chosen: store.profile.titleID)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(PlayerTitle.all) { t in
                    let have = unlocked.contains(t)
                    Button { if have { store.profile.titleID = t.id; Haptics.shared.tap() } } label: {
                        HStack(spacing: 4) {
                            if !have { Image(systemName: "lock.fill").font(.system(size: 9)) }
                            Text(t.name).font(Theme.body(11, .bold)).lineLimit(1)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(cur == t ? Theme.gold.opacity(0.85) : Color.white.opacity(have ? 0.1 : 0.04)))
                        .foregroundStyle(cur == t ? .black : (have ? .white : Theme.dim))
                    }
                    .disabled(!have)
                }
            }
        }
    }
}

/// Live rear-camera preview behind the button-layout editor (only while it is open; nothing is recorded).
struct CameraBackdrop: View {
    var body: some View {
        ZStack {
            HeritageBackdrop(motes: false)
            if !AppEnv.no3D && AVCaptureDevice.authorizationStatus(for: .video) == .authorized { CameraPreview() }
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
        let session = AVCaptureSession()
        private let q = DispatchQueue(label: "babylon.camera.preview")
        func start() {
            preview?.session = session
            preview?.videoGravity = .resizeAspectFill
            q.async { [session] in
                session.beginConfiguration()
                session.sessionPreset = .high
                if session.inputs.isEmpty, let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) {
                    session.addInput(input)
                }
                session.commitConfiguration()
                session.startRunning()
            }
        }
        func stop() { q.async { [session] in session.stopRunning() } }
        override func layoutSubviews() {
            super.layoutSubviews()
            if let c = preview?.connection, c.isVideoRotationAngleSupported(0) {
                let o = window?.windowScene?.interfaceOrientation ?? .landscapeRight
                c.videoRotationAngle = o == .landscapeLeft ? 180 : 0
            }
        }
    }
    func makeUIView(context: Context) -> PreviewView { let v = PreviewView(); v.start(); return v }
    func updateUIView(_ v: PreviewView, context: Context) {}
    static func dismantleUIView(_ v: PreviewView, coordinator: ()) { v.stop() }
}

/// Small stall log (Settings › HUD › Hang watchdog).
struct HangOverlay: View {
    @ObservedObject var dog = HangWatchdog.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("watchdog · worst \(dog.worstMS) ms").font(.system(size: 10, weight: .bold, design: .monospaced))
            ForEach(dog.stalls.suffix(4), id: \.self) { Text($0).font(.system(size: 9, design: .monospaced)) }
        }
        .foregroundStyle(dog.stalls.isEmpty ? Color.green : Color.yellow)
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.6)))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.trailing, 140).padding(.bottom, 4)
        .allowsHitTesting(false)
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Entry gate (build 12): one short build-8-style screen: age group, safety + terms, go.
// Game Center is not part of the gate; it signs in quietly in the background and is an optional button later.

struct EntryGate: View {
    var onDone: () -> Void
    @EnvironmentObject var store: ProfileStore
    @State private var year: Int?
    @State private var month: Int?
    @State private var agreed = false
    @State private var locked = false
    @State private var known: AgeBracket?

    private var ar: Bool { L.lang == .ar }
    private let gate = AgeGate()

    private var bracket: AgeBracket? {
        if let k = known, k.canPlay { return k }
        guard let y = year, let m = month else { return nil }
        return AgeGate.bracket(year: y, month: m)
    }
    private var canGo: Bool { agreed && bracket != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 10) {
                LumoMark(size: 84)
                Text(L.t("app.name")).font(Theme.title(28)).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(L.t("app.tagline")).font(Theme.body(13)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                Menu {
                    ForEach(Lang.allCases, id: \.self) { l in Button(l.label) { store.setLang(l) } }
                } label: {
                    Label(store.profile.settings.lang.label, systemImage: "globe")
                        .font(Theme.body(14, .bold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .foregroundStyle(.white)
                .accessibilityIdentifier("langMenu")
            }
            .frame(width: 220)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if locked { lockedView } else { form }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MenuPanel(tint: Theme.amber))
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
        .onAppear {
            known = gate.stored
            if known == .under12 { locked = !gate.canAsk(); if !locked { known = nil } }
        }
    }

    private var lockedView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(ar ? "هاللعبة لعمر ١٢ سنة وفوق" : "This game is for ages 12 and up", systemImage: "figure.and.child.holdinghands")
                .font(Theme.title(20)).foregroundStyle(Theme.amber)
            Text(ar ? "اسأل أبوك أو أمك عن ألعاب تناسب عمرك. نشوفك من تكبر!" : "Ask a parent about games that suit your age. See you when you're older!")
                .font(Theme.body(14, .medium)).foregroundStyle(.white)
        }
    }

    @ViewBuilder private var form: some View {
        Label(L.t("safety.title"), systemImage: "figure.stand").font(Theme.title(20)).foregroundStyle(Theme.amber)
        if known?.canPlay != true {
            HStack(spacing: 10) {
                Text(ar ? "مواليد:" : "Born:").font(Theme.body(14, .heavy)).foregroundStyle(.white)
                Menu {
                    let y0 = Calendar.current.component(.year, from: Date())
                    ForEach(Array(stride(from: y0, through: y0 - 100, by: -1)), id: \.self) { y in Button(String(y)) { year = y } }
                } label: { pickLabel(year.map { String($0) } ?? (ar ? "السنة" : "Year")) }
                .accessibilityIdentifier("ageYear")
                Menu {
                    ForEach(1...12, id: \.self) { m in Button(monthName(m)) { month = m } }
                } label: { pickLabel(month.map { monthName($0) } ?? (ar ? "الشهر" : "Month")) }
                .accessibilityIdentifier("ageMonth")
            }
            Text(ar ? "ما نحفظ تاريخ ميلادك، بس فئة العمر على جهازك." : "We don't keep the date, only an age group on this iPhone.")
                .font(Theme.body(11)).foregroundStyle(Theme.dim)
        }
        ForEach(1...5, id: \.self) { i in
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: ["square.dashed", "figure.stand", "person.2.fill", "light.beacon.max.fill", "clock"][i - 1])
                    .frame(width: 22).foregroundStyle(Theme.amber)
                Text(L.t("safety.\(i)")).font(Theme.body(13, .medium)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if bracket == .teen {
            Text(ar ? "لولي الأمر: اللعب أونلاين للأصدقاء والدعوات بس، وماكو دردشة كتابة. المشتريات عن طريق Apple (اطلب للشراء يشتغل)."
                    : "For parents: online play is friends and invites only, with no text chat. Purchases go through Apple (Ask to Buy applies).")
                .font(Theme.body(11, .medium)).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
        }
        Button { agreed.toggle(); Haptics.shared.tap() } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: agreed ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(agreed ? Theme.teal : Theme.dim)
                Text(ar ? "قريت نصائح السلامة ووافقت على شروط الاستخدام (لعمر ١٢+)" : "I read the safety tips and accept the Terms of Use (ages 12+)")
                    .font(Theme.body(13, .heavy)).foregroundStyle(.white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("safetyTick0")
        HStack(spacing: 14) {
            if let u = Brand.termsURL { Link(ar ? "شروط الاستخدام" : "Terms of Use", destination: u) }
            if let u = Brand.privacyURL { Link(ar ? "الخصوصية" : "Privacy", destination: u) }
        }
        .font(Theme.body(12, .heavy)).tint(Theme.teal)
        Button(L.t("safety.agree")) { submit() }
            .buttonStyle(PlayButtonStyle(enabled: canGo))
            .disabled(!canGo)
            .accessibilityIdentifier("safetyAgree")
            .padding(.top, 2)
    }

    private func submit() {
        guard let b = bracket else { return }
        gate.save(b)
        if b == .under12 { locked = true; return }
        store.profile.settings.safetyAccepted = true
        store.profile.termsVersion = TermsInfo.version
        Haptics.shared.success(); SFX.shared.play(.go)
        GameCenter.shared.authenticate()   // quiet; Apple's sign-in sheet only shows if the player taps Game Center later
        onDone()
    }

    private func pickLabel(_ s: String) -> some View {
        Text(s).font(Theme.body(15, .heavy)).foregroundStyle(.white).frame(minWidth: 96).padding(.vertical, 8).padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12)))
    }

    private func monthName(_ m: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: ar ? "ar_IQ" : "en_US")
        let names = f.standaloneMonthSymbols ?? []
        return names.indices.contains(m - 1) ? names[m - 1] : "\(m)"
    }
}

// MARK: - Rankings: Game Center (global / friends / around me) with the local list as the offline fallback

struct RankingsView: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject var gc = GameCenter.shared
    @State private var board: GCBoard = .waves
    @State private var scope: GameCenter.Scope = .global
    @State private var rows: [GameCenter.Row]?
    @State private var loading = false
    private var ar: Bool { L.lang == .ar }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach([GCBoard.waves, .wavesWeekly, .defend, .timeAttack, .bossRush, .online], id: \.self) { b in
                    Button { board = b; Haptics.shared.tap() } label: {
                        Text(name(b)).font(Theme.body(11, .heavy)).lineLimit(1)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(board == b ? Theme.gold : Color.white.opacity(0.08)))
                            .foregroundStyle(board == b ? .black : .white)
                    }
                    .accessibilityIdentifier("rank_" + b.rawValue)
                }
            }
            if gc.isSignedIn {
                Picker("", selection: $scope) {
                    Text(ar ? "العالم" : "Global").tag(GameCenter.Scope.global)
                    Text(ar ? "الأصدقاء" : "Friends").tag(GameCenter.Scope.friends)
                    Text(ar ? "حولي" : "Around me").tag(GameCenter.Scope.aroundMe)
                }
                .pickerStyle(.segmented).frame(maxWidth: 360)
            }
            HStack(spacing: 10) {
                PlayerAvatar(size: 26)
                Text(gc.isSignedIn ? gc.alias : (ar ? "Game Center اختياري" : "Game Center is optional"))
                    .font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1)
                Spacer()
                if gc.isSignedIn {
                    Button(ar ? "الإنجازات" : "Achievements") { gc.showDashboard(nil) }
                        .font(Theme.body(12, .heavy)).foregroundStyle(Theme.teal)
                        .accessibilityIdentifier("gcDashboard")
                } else {
                    Button(ar ? "سجّل بـ Game Center" : "Sign in to Game Center") { gc.signIn() }
                        .font(Theme.body(12, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.teal))
                        .accessibilityIdentifier("gcSignInRankings")
                }
            }
            if let h = gc.hint, !gc.isSignedIn {
                Text(h).font(Theme.body(10.5)).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                VStack(spacing: 4) {
                    if loading { ProgressView().tint(Theme.gold).padding() }
                    if let rows, gc.isSignedIn {
                        if rows.isEmpty { Text(ar ? "ماكو نقاط بعد. كون الأول!" : "No scores yet. Be the first!").font(Theme.body(13)).foregroundStyle(Theme.dim).padding() }
                        ForEach(rows) { r in line(r.rank, r.name, r.score, r.me) }
                    } else {
                        Text(gc.isSignedIn ? (ar ? "ما قدرنا نوصل لـ Game Center. هاي نتايجك على هالجهاز:" : "Couldn't reach Game Center. Your results on this iPhone:")
                                           : (ar ? "سجّل دخول Game Center حتى تشوف الترتيب العالمي. هاي نتايجك على هالجهاز:" : "Sign in to Game Center for world rankings. Your results on this iPhone:"))
                            .font(Theme.body(11)).foregroundStyle(Theme.dim)
                        ForEach(Array(localRows.enumerated()), id: \.offset) { i, r in line(i + 1, store.profile.name, r, true) }
                    }
                }
            }
            .padding(10)
            .background(HeritagePanel())
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .task(id: "\(board.rawValue)|\(scope.rawValue)|\(gc.isSignedIn)") { await reload() }
        .accessibilityIdentifier("standings")
    }

    private func reload() async {
        guard gc.isSignedIn else { rows = nil; return }
        loading = true
        let r = await gc.load(board, scope: scope)
        await MainActor.run { rows = r; loading = false }
    }

    private var localRows: [String] {
        let mode: SoloModeKind
        switch board {
        case .defend: mode = .defend
        case .timeAttack: mode = .timeAttack
        case .bossRush: mode = .bossRush
        case .online: return store.profile.modeWins["_online"].map { [ar ? "\($0) ساحة أونلاين" : "\($0) online arenas"] } ?? []
        default: mode = .waves
        }
        let runs = store.profile.runs.filter { $0.modeKind == mode }
        if mode == .bossRush {
            return runs.sorted { ProfileStore.rushRank($0) > ProfileStore.rushRank($1) }.prefix(20).map { r in
                (r.won == true ? r.seconds.map { SoloModeMenu.clock($0) } : nil) ?? "\(r.wave)/5" }
        }
        return runs.sorted { $0.score > $1.score }.prefix(20).map { "\($0.score)" }
    }

    private func name(_ b: GCBoard) -> String {
        switch b {
        case .waves: return ar ? "الأمواج" : "Waves"
        case .wavesWeekly: return ar ? "الأمواج · الأسبوع" : "Waves · weekly"
        case .defend: return ar ? "احمِ الزقورة" : "Defend"
        case .timeAttack: return ar ? "سباق الوقت" : "Time Attack"
        case .bossRush: return ar ? "تحدي الزعماء" : "Boss Rush"
        case .online: return ar ? "أونلاين" : "Online"
        }
    }

    private func line(_ rank: Int, _ name: String, _ score: String, _ me: Bool) -> some View {
        HStack(spacing: 10) {
            Text("\(rank)").font(Theme.num(15)).foregroundStyle(rank <= 3 ? Theme.goldHi : Theme.dim).frame(width: 34)
            Text(name).font(Theme.body(13, .heavy)).foregroundStyle(me ? Theme.teal : .white).lineLimit(1)
            Spacer()
            Text(score).font(Theme.num(15)).foregroundStyle(.white)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(me ? Theme.lapis.opacity(0.35) : Color.white.opacity(0.04)))
    }
}

// MARK: - Skin swatch (2D preview of each pattern for the armory / store)

struct SkinSwatch: View {
    let skin: WeaponSkin
    var body: some View {
        Canvas { g, size in
            let r = CGRect(origin: .zero, size: size)
            let a = Color(hex: skin.tint ?? 0x3A3D45), b = Color(hex: skin.colorB), c = Color(hex: skin.colorC)
            g.fill(Path(r), with: .color(a))
            switch skin.pattern {
            case .solid: break
            case .glazedBrick:
                for y in stride(from: 0.0, to: size.height, by: 6) {
                    var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                    let off = Int(y / 6) % 2 == 0 ? 0.0 : 5.0
                    for x in stride(from: off, to: size.width, by: 10) { p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: y + 6)) }
                    g.stroke(p, with: .color(b), lineWidth: 1)
                }
            case .mosaic:
                let cw: CGFloat = size.width / 6, ch: CGFloat = size.height / 4
                for i in 0..<24 { let x: CGFloat = CGFloat(i % 6) * cw, y: CGFloat = CGFloat(i / 6) * ch
                    let r = CGRect(x: x + 1, y: y + 1, width: cw - 2, height: ch - 2)
                    g.fill(Path(r), with: .color([a, b, c, a][(i * 7) % 4])) }
            case .spiral:
                var p = Path(); for k in 0..<60 { let t = Double(k) * 0.35, rr = Double(k) * 0.4
                    let pt = CGPoint(x: size.width / 2 + cos(t) * rr, y: size.height / 2 + sin(t) * rr)
                    if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) } }
                g.stroke(p, with: .color(b), lineWidth: 2)
            case .anodised, .gradient, .damascus:
                g.fill(Path(r), with: .linearGradient(Gradient(colors: skin.pattern == .damascus ? [b, c, b, c, b] : [c, a, b]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            case .scales:
                for i in 0..<18 { let x = Double(i % 6) * size.width / 6 + (i / 6 % 2 == 0 ? 0 : 4), y = Double(i / 6) * size.height / 3
                    g.stroke(Path(ellipseIn: CGRect(x: x, y: y, width: size.width / 6, height: size.height / 3)), with: .color(b), lineWidth: 1) }
            case .goldInlay:
                var p = Path(); for k in 0..<4 { let x = Double(k) * size.width / 3; p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + size.height, y: size.height)); p.move(to: CGPoint(x: x + size.height, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)) }
                g.stroke(p, with: .color(b), lineWidth: 1.4)
            case .cuneiform:
                for i in 0..<10 { let x = Double(i % 5) * size.width / 5 + 3, y = Double(i / 5) * size.height / 2 + 3
                    var p = Path(); p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + 6, y: y)); p.addLine(to: CGPoint(x: x + 3, y: y + 5)); p.closeSubpath(); g.fill(p, with: .color(b)) }
            case .reedCamo, .palmCamo:
                for i in 0..<9 { let x = Double((i * 37) % 44), y = Double((i * 23) % 22)
                    g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: skin.pattern == .reedCamo ? 4 : 12, height: skin.pattern == .reedCamo ? 14 : 7)), with: .color(i % 2 == 0 ? b : c)) }
            case .neonFlow:
                for k in 0..<4 { var p = Path(); let x = Double(k) * size.width / 4 + 4; p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + 6, y: size.height)); g.stroke(p, with: .color(b), lineWidth: 1.5) }
            case .carbon:
                for i in 0..<12 { let x = Double(i % 6) * size.width / 6, y = Double(i / 6) * size.height / 2
                    g.fill(Path(CGRect(x: x, y: y, width: size.width / 6 - 1, height: size.height / 2 - 1)), with: .color(i % 2 == (i / 6) % 2 ? b : c)) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Calling card shown to the player who was just tagged (party / same room)

struct CallingCard: View {
    let name: String
    var body: some View {
        HStack(spacing: 10) {
            Rosette().fill(Theme.gold).frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(L.lang == .ar ? "سقطت بيد" : "Brought down by").font(Theme.body(11, .bold)).foregroundStyle(Theme.dim)
                Text(name).font(Theme.display(20)).foregroundStyle(Theme.goldHi).lineLimit(1)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(
            ZStack {
                Color.black.opacity(0.55)
            }
            .clipShape(Chamfer(cut: 10))
        )
        .overlay(Chamfer(cut: 10).strokeBorder(Theme.gold, lineWidth: 1.2))
        .transition(.scale.combined(with: .opacity))
        .accessibilityIdentifier("callingCard")
    }
}
