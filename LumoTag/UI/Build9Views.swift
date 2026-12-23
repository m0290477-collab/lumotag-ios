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

// MARK: - Profile card (Home)

struct ProfileCard: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject var gc = GameCenter.shared
    var body: some View {
        let lv = Progression.level(for: store.profile.xp)
        let rank = RankStep.current(level: lv.level)
        let title = PlayerTitle.current(store.profile, chosen: store.profile.titleID)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                PlayerAvatar(size: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(gc.isSignedIn ? gc.alias : store.profile.name).font(Theme.body(15, .heavy)).foregroundStyle(.white).lineLimit(1)
                    Text(title.name).font(Theme.body(10, .bold)).foregroundStyle(Theme.gold).lineLimit(1)
                }
            }
            HStack(spacing: 8) {
                RankBadge(step: rank, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rank.name).font(Theme.body(11, .heavy)).foregroundStyle(.white).lineLimit(1)
                    ProgressView(value: Double(lv.into), total: Double(max(1, lv.needed))).tint(Theme.gold)
                    Text(next(lv.level)).font(Theme.body(9)).foregroundStyle(Theme.dim).lineLimit(1)
                }
            }
            CuneiformRule().padding(.vertical, 2)
            Text(L.lang == .ar ? "تحديات اليوم" : "TODAY'S CHALLENGES").font(Theme.body(10, .heavy)).foregroundStyle(Theme.teal)
            ForEach(store.dailyChallenges) { c in DailyRow(c: c) }
        }
        .padding(12)
        .frame(width: 214)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(HeritagePanel())
    }
    private func next(_ level: Int) -> String {
        guard let n = RankStep.next(level: level) else { return L.lang == .ar ? "أعلى رتبة!" : "Top rank!" }
        return L.lang == .ar ? "الرتبة الجاية بالمستوى \(n.level) · ✦\(n.reward)" : "Next rank at Lv \(n.level) · ✦\(n.reward)"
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

// MARK: - Entry gate: age (neutral), safety + terms, Game Center sign-in

struct EntryGate: View {
    var onDone: () -> Void
    @EnvironmentObject var store: ProfileStore
    @ObservedObject var gc = GameCenter.shared
    @State private var step: Step = .age
    @State private var year: Int?
    @State private var month: Int?
    @State private var ticks = Set<Int>()
    @State private var locked = false

    enum Step { case age, safety, gameCenter }
    private var ar: Bool { L.lang == .ar }
    private let gate = AgeGate()

    var body: some View {
        ZStack {
            HeritageBackdrop()
            HStack(alignment: .center, spacing: 22) {
                VStack(spacing: 10) {
                    if let g = HeritageImages.image("portal_gate") {
                        g.resizable().scaledToFit().frame(width: 190, height: 190)
                            .shadow(color: Theme.gold.opacity(0.4), radius: 16)
                    }
                    Text(Brand.name).font(Theme.display(24)).foregroundStyle(Theme.goldHi).multilineTextAlignment(.center)
                    Text(L.t("app.tagline")).font(Theme.body(12)).foregroundStyle(Theme.dim)
                    Picker("", selection: Binding(get: { store.profile.settings.lang }, set: { store.setLang($0) })) {
                        ForEach(Lang.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented).frame(width: 190)
                    .accessibilityIdentifier("langMenu")
                }
                .frame(width: 230)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { content }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .background(HeritagePanel())
            }
            .padding(.horizontal, 24).padding(.vertical, 14)
            if let vc = gc.loginController { GCLoginPresenter(controller: vc).frame(width: 0, height: 0) }
        }
        .onAppear {
            if let b = gate.stored {
                if b == .under12 { locked = !gate.canAsk() ; step = .age }
                else { step = store.profile.termsVersion >= TermsInfo.version && store.profile.settings.safetyAccepted ? .gameCenter : .safety }
            }
            if step == .gameCenter { gc.authenticate() }
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .age:
            if locked {
                Label(ar ? "هاللعبة لعمر ١٢ سنة وفوق" : "This game is for ages 12 and up", systemImage: "figure.and.child.holdinghands")
                    .font(Theme.display(20)).foregroundStyle(Theme.goldHi)
                Text(ar ? "اسأل أبوك أو أمك عن ألعاب تناسب عمرك. نشوفك من تكبر!" : "Ask a parent about games that suit your age. See you when you're older!")
                    .font(Theme.body(14, .medium)).foregroundStyle(.white)
            } else {
                Text(ar ? "شكد عمرك؟" : "How old are you?").font(Theme.display(22)).foregroundStyle(Theme.goldHi)
                Text(ar ? "اختار سنة وشهر ميلادك. ما نحفظ التاريخ، بس فئة العمر على جهازك." : "Pick the year and month you were born. We don't keep the date, only an age group on this iPhone.")
                    .font(Theme.body(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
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
                Button(ar ? "متابعة" : "Continue") { submitAge() }
                    .buttonStyle(PlayButtonStyle(enabled: year != nil && month != nil))
                    .disabled(year == nil || month == nil)
                    .frame(maxWidth: 260)
                    .accessibilityIdentifier("ageContinue")
            }
        case .safety:
            Text(ar ? "قبل ما تلعب" : "Before you play").font(Theme.display(22)).foregroundStyle(Theme.goldHi)
            ForEach(0..<5, id: \.self) { i in tick(i, safetyLine(i)) }
            if gate.stored == .teen {
                Text(ar ? "لولي الأمر: اللعب أونلاين للأصدقاء والدعوات بس، وماكو دردشة كتابة. المشتريات عن طريق Apple (اطلب للشراء يشتغل)."
                        : "For parents: online play is friends and invites only, with no text chat. Purchases go through Apple (Ask to Buy applies).")
                    .font(Theme.body(11, .medium)).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
            }
            tick(5, ar ? "قريت ووافقت على شروط الاستخدام (لعمر ١٢+)" : "I have read and accept the Terms of Use (ages 12+)")
            HStack(spacing: 14) {
                if let u = Brand.termsURL { Link(ar ? "شروط الاستخدام" : "Terms of Use", destination: u) }
                if let u = Brand.privacyURL { Link(ar ? "الخصوصية" : "Privacy", destination: u) }
            }
            .font(Theme.body(13, .heavy)).tint(Theme.teal)
            Button(ar ? "أوافق" : "I agree") {
                store.profile.settings.safetyAccepted = true
                store.profile.termsVersion = TermsInfo.version
                Haptics.shared.success()
                step = .gameCenter
                gc.authenticate()
            }
            .buttonStyle(PlayButtonStyle(enabled: ticks.count == 6))
            .disabled(ticks.count < 6)
            .frame(maxWidth: 260)
            .accessibilityIdentifier("safetyAgree")
        case .gameCenter:
            Text("Game Center").font(Theme.display(22)).foregroundStyle(Theme.goldHi)
            HStack(spacing: 12) {
                PlayerAvatar(size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(gc.isSignedIn ? gc.alias : (gc.state == .signingIn ? (ar ? "جاري تسجيل الدخول…" : "Signing in…") : (ar ? "مو مسجّل" : "Not signed in")))
                        .font(Theme.body(15, .heavy)).foregroundStyle(.white)
                    Text(ar ? "Game Center من Apple: لوحات الصدارة والإنجازات واللعب أونلاين. اسمك ونقاطك عند Apple، مو عندنا."
                            : "Game Center by Apple: leaderboards, achievements and online play. Your alias and scores are held by Apple, not by us.")
                        .font(Theme.body(11)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(gc.isSignedIn ? (ar ? "يلا نبدي" : "Let's go") : (ar ? "كمّل كضيف" : "Continue as guest")) {
                if !gc.isSignedIn { gc.continueAsGuest() }
                onDone()
            }
            .buttonStyle(PlayButtonStyle())
            .frame(maxWidth: 260)
            .accessibilityIdentifier("gateContinue")
            if !gc.isSignedIn {
                Text(ar ? "تكدر تسجّل دخول Game Center بعدين من إعدادات الآيفون." : "You can sign in to Game Center later in iPhone Settings.")
                    .font(Theme.body(10)).foregroundStyle(Theme.dim)
            }
        }
    }

    private func submitAge() {
        guard let y = year, let m = month, let b = AgeGate.bracket(year: y, month: m) else { return }
        gate.save(b)
        if b == .under12 { locked = true; return }
        step = .safety
    }

    private func safetyLine(_ i: Int) -> String {
        let en = ["Play in a clear, open space away from stairs, furniture, pools and roads.",
                  "Stay aware of your surroundings and people around you.",
                  "Never play while driving, riding or walking in traffic.",
                  "Adults supervise younger players.",
                  "You are responsible for your surroundings and anything you bump into."]
        let ar = ["العب بمكان مفتوح وفاضي، بعيد عن الدرج والأثاث والمسابح والشوارع.",
                  "خليك منتبه للمكان وللناس اللي حولك.",
                  "لا تلعب أبداً وإنت سايق أو راكب أو ماشي بالشارع.",
                  "الكبار يراقبون الصغار وهم يلعبون.",
                  "إنت المسؤول عن المكان اللي حولك وعن أي شي تصطدم بيه."]
        return self.ar ? ar[i] : en[i]
    }

    private func tick(_ i: Int, _ text: String) -> some View {
        Button {
            if ticks.contains(i) { ticks.remove(i) } else { ticks.insert(i) }
            Haptics.shared.tap()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: ticks.contains(i) ? "checkmark.square.fill" : "square").font(.system(size: 18)).foregroundStyle(ticks.contains(i) ? Theme.gold : Theme.dim)
                Text(text).font(Theme.body(13, .medium)).foregroundStyle(.white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("safetyTick\(i)")
    }

    private func pickLabel(_ s: String) -> some View {
        Text(s).font(Theme.num(18)).foregroundStyle(.white).frame(width: 120).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.4)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.gold.opacity(0.6)))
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
        .padding(.horizontal, 22).padding(.vertical, 10)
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
                if let b = HeritageImages.image("ui_bricks") { b.resizable(resizingMode: .tile).opacity(0.9) }
                LinearGradient(colors: [Color.black.opacity(0.2), Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(Chamfer(cut: 10))
        )
        .overlay(Chamfer(cut: 10).strokeBorder(Theme.gold, lineWidth: 1.2))
        .transition(.scale.combined(with: .opacity))
        .accessibilityIdentifier("callingCard")
    }
}
