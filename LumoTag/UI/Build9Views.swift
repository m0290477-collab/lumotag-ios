import AVFoundation
import SwiftUI

// MARK: - Rank ladder (by level, with one-time Sparks rewards)

struct RankStep: Identifiable {
    let id: Int
    let level: Int
    let en: String
    let ar: String
    let reward: Int
    let symbol: String
    var name: String { L.lang == .ar ? ar : L.tr(en) }
    /// Bronze, silver, gold, lapis, then legendary.
    var tierColor: Color {
        switch id {
        case 0...2: return Color(hex: 0xC98B5A)
        case 3...5: return Color(hex: 0xC9D3E0)
        case 6...8: return Color(hex: 0xFFC13D)
        case 9...10: return Color(hex: 0x5B8BFF)
        default: return Color(hex: 0xFF4FD8)
        }
    }
    /// Build 19: twelve Mesopotamian ranks up to level 60 (steeper XP from level 10).
    static let ladder: [RankStep] = [
        RankStep(id: 0, level: 1, en: "Sumerian Soldier", ar: "جندي سومري", reward: 0, symbol: "shield.fill"),
        RankStep(id: 1, level: 3, en: "Uruk Scout", ar: "كشّاف الوركاء", reward: 80, symbol: "binoculars.fill"),
        RankStep(id: 2, level: 5, en: "Guardian of Ur", ar: "حارس أور", reward: 150, symbol: "shield.lefthalf.filled"),
        RankStep(id: 3, level: 8, en: "Akkadian Archer", ar: "رامي أكد", reward: 250, symbol: "arrow.up.right"),
        RankStep(id: 4, level: 12, en: "Knight of Babylon", ar: "فارس بابل", reward: 350, symbol: "figure.equestrian.sports"),
        RankStep(id: 5, level: 16, en: "Assyrian Charioteer", ar: "فارس العربة الآشوري", reward: 450, symbol: "circle.circle.fill"),
        RankStep(id: 6, level: 20, en: "Lion of Ishtar", ar: "أسد عشتار", reward: 600, symbol: "pawprint.fill"),
        RankStep(id: 7, level: 25, en: "Lamassu Warden", ar: "حارس اللاماسو", reward: 750, symbol: "shield.checkered"),
        RankStep(id: 8, level: 32, en: "Captain of the Gardens", ar: "قائد الجنائن المعلقة", reward: 900, symbol: "leaf.fill"),
        RankStep(id: 9, level: 40, en: "Hammurabi's Champion", ar: "بطل حمورابي", reward: 1200, symbol: "scroll.fill"),
        RankStep(id: 10, level: 50, en: "Heir of Gilgamesh", ar: "وريث كلكامش", reward: 1600, symbol: "star.circle.fill"),
        RankStep(id: 11, level: 60, en: "King of the Two Rivers", ar: "ملك الرافدين", reward: 2200, symbol: "crown.fill"),
    ]
    /// Levels of the build 9-18 ladder (used once to move old saves over without paying twice).
    static let oldLevels = [1, 5, 10, 18, 30]
    static func current(level: Int) -> RankStep { ladder.last { level >= $0.level } ?? ladder[0] }
    static func next(level: Int) -> RankStep? { ladder.first { level < $0.level } }
}

extension ProfileStore {
    /// Highest rank level already paid (migrates the old count-based counter once).
    var rankPaidLevel: Int {
        if let lv = profile.modeWins["_rankPaidLv"] { return lv }
        let n = profile.modeWins["_rankPaid"] ?? 0
        return n > 0 ? RankStep.oldLevels[min(n, RankStep.oldLevels.count) - 1] : 0
    }

    /// Pays every reached rank's reward once (kept in a hidden counter so it survives restarts).
    @discardableResult
    func payRanks() -> Int {
        let lv = Progression.level(for: profile.xp).level
        let paid = rankPaidLevel
        let due = RankStep.ladder.filter { $0.level > paid && $0.level <= lv }
        let reached = RankStep.current(level: lv).level
        if due.isEmpty {
            if profile.modeWins["_rankPaidLv"] == nil { profile.modeWins["_rankPaidLv"] = max(paid, 0) }
            return 0
        }
        var p = profile
        p.modeWins["_rankPaidLv"] = max(paid, reached)
        p.sparks += due.reduce(0) { $0 + $1.reward }
        profile = p
        return due.reduce(0) { $0 + $1.reward }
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
            Text(XPText25.line(level: lv.level, into: lv.into, needed: lv.needed)).font(Theme.body(10)).foregroundStyle(Theme.dim)
            Divider().overlay(Color.white.opacity(0.15))
            statRow("trophy.fill", L.t("stats.wins"), "\(store.profile.stats.wins)")
            statRow("water.waves", L.t("stats.bestWave"), "\(store.profile.stats.bestWave)")
            statRow("scope", L.t("stats.tags"), "\(store.profile.stats.tags)")
            Spacer(minLength: 0)
            Button { Haptics.shared.tap(); progress() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checklist")
                    Text(ar ? "تحديات اليوم والرتب" : L.tr("Challenges & ranks")).lineLimit(1).minimumScaleFactor(0.75)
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

// MARK: - Settings rows

struct GameCenterRow: View {
    @ObservedObject var gc = GameCenter.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 10) {
            PlayerAvatar(size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Game Center").font(Theme.body(13, .heavy))
                Text(gc.isSignedIn ? gc.alias : (L.lang == .ar ? "ضيف (بدون Game Center)" : L.tr("Guest (no Game Center)")))
                    .font(Theme.body(11)).foregroundStyle(Theme.dim)
            }
            Spacer()
            if gc.isSignedIn {
                Button(L.lang == .ar ? "لوحة Game Center" : L.tr("Game Center")) { gc.showDashboard(nil) }
                    .font(Theme.body(12, .heavy)).foregroundStyle(Theme.gold)
            } else {
                // build 18: always offered; when Apple will not show its sheet again, a hint says where to sign in
                Button(L.lang == .ar ? "تسجيل الدخول" : L.tr("Sign in")) { gc.signIn() }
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
            .padding(.horizontal, 8)
        }
        .mask(EdgeFade())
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
    @State private var year: Int = AgeWheel.defaultYear()
    @State private var month: Int = 1
    @State private var agreed = false
    @State private var locked = false
    @State private var known: AgeBracket?
    /// Build 26 (owner: "you must pick your age, year and month"): step 1 = birth month + year on two wheels,
    /// step 2 = safety + terms. Month and year stay on this device only (Settings), never sent anywhere.
    @State private var step = 0
    /// Build 27: the language picker comes first on the first launch.
    @State private var pickLang = false

    private var ar: Bool { L.lang == .ar }
    private let gate = AgeGate()

    private var bracket: AgeBracket? { AgeGate.bracket(year: year, month: month) }
    private var canGo: Bool { agreed && (known?.canPlay == true || bracket?.canPlay == true) }

    var body: some View {
        if pickLang {
            FirstLanguagePicker {
                withAnimation(.easeOut(duration: 0.25)) { pickLang = false }
                // older installs that already passed the age check and safety go straight in
                if let b = gate.stored, b.canPlay, store.profile.settings.birthYear > 0, store.profile.settings.safetyAccepted,
                   store.profile.termsVersion >= TermsInfo.version { onDone() }
            }
        } else {
            gateBody
                .onAppear { if FirstLanguagePicker.needed(store.profile.settings) { pickLang = true } }
        }
    }

    private var gateBody: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(spacing: 10) {
                LumoMark(size: 84)
                Text(L.t("app.name")).font(Theme.display(24)).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(L.t("app.tagline")).font(Theme.body(13)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                Menu {
                    ForEach(Lang.selectable, id: \.self) { l in Button(l.label) { store.setLang(l) } }
                } label: {
                    Label(store.profile.settings.lang.label, systemImage: "globe")
                        .font(Theme.body(14, .bold))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .glass26(radius: 18)
                }
                .foregroundStyle(.white)
                .accessibilityIdentifier("langMenu")
            }
            .frame(width: 220)
            Group {
                if locked { lockedView.padding(16) }
                else if step == 0 { ageStep }
                else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) { form }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MenuPanel(tint: Theme.amber))
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
        .background(PortalBackdrop(scene: "home", animated: false))   // build 26: same space backdrop as the menus
        .onAppear {
            known = gate.stored
            let s = store.profile.settings
            if s.birthYear > 0, (1...12).contains(s.birthMonth) { year = s.birthYear; month = s.birthMonth }
            if known == .under12 { locked = !gate.canAsk(); if !locked { known = nil } }
            // already answered with month + year on an earlier launch: straight to the safety step
            if known?.canPlay == true, s.birthYear > 0 { step = 1 }
        }
    }

    private var ageStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            Caption26(text: ar ? "الخطوة 1 من 2" : L.tr("Step 1 of 2"), tint: Theme.amber)
            Text(ar ? "شنو تاريخ ميلادك؟" : L.tr("When were you born?")).font(Theme.display(20)).foregroundStyle(.white)
            Text(ar ? "اختار الشهر والسنة. اللعبة لعمر 17 سنة وفوق." : L.tr("Pick your birth month and year. This game is for ages 17 and up."))
                .font(Theme.body(12, .semibold)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Picker(ar ? "الشهر" : L.tr("Month"), selection: $month) {
                    ForEach(1...12, id: \.self) { m in Text(AgeWheel.monthName(m)).tag(m) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity).frame(height: 120).clipped()
                .glass26(radius: 12)
                .accessibilityIdentifier("ageMonthWheel")
                Picker(ar ? "السنة" : L.tr("Year"), selection: $year) {
                    ForEach(AgeWheel.years(), id: \.self) { y in Text(verbatim: String(y)).tag(y) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity).frame(height: 120).clipped()
                .glass26(radius: 12)
                .accessibilityIdentifier("ageYearWheel")
            }
            .environment(\.layoutDirection, .leftToRight)
            Text(ar ? "يبقى على جهازك بس، وما ينرسل لأي مكان." : L.tr("Stays on this device only. Never sent anywhere."))
                .font(Theme.body(10.5)).foregroundStyle(Theme.dim)
            Button(ar ? "استمر" : L.tr("Continue")) { confirmAge() }
                .buttonStyle(PlayButtonStyle(enabled: true))
                .accessibilityIdentifier("ageContinue")
        }
        .padding(16)
    }

    private func confirmAge() {
        guard let b = bracket else { return }
        store.profile.settings.birthYear = year
        store.profile.settings.birthMonth = month
        gate.save(b)
        known = b
        Haptics.shared.tap()
        if !b.canPlay { locked = true; return }
        withAnimation(.easeOut(duration: 0.2)) { step = 1 }
    }

    private var lockedView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(ar ? "هاللعبة لعمر 17 سنة وفوق" : L.tr("This game is for ages 17 and up"), systemImage: "person.fill.checkmark")
                .font(Theme.title(20)).foregroundStyle(Theme.amber)
            Text(ar ? "اسأل أبوك أو أمك عن ألعاب تناسب عمرك. نشوفك من تكبر!" : L.tr("Ask a parent about games that suit your age. See you when you're older!"))
                .font(Theme.body(14, .medium)).foregroundStyle(.white)
        }
    }

    @ViewBuilder private var form: some View {
        Caption26(text: ar ? "الخطوة 2 من 2" : L.tr("Step 2 of 2"), tint: Theme.amber)
        Label(L.t("safety.title"), systemImage: "figure.stand").font(Theme.title(20)).foregroundStyle(Theme.amber)
        ForEach(1...7, id: \.self) { i in
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: ["square.dashed", "figure.stand", "person.2.fill", "light.beacon.max.fill", "clock", "bolt.trianglebadge.exclamationmark.fill", "car.fill"][i - 1])
                    .frame(width: 22).foregroundStyle(Theme.amber)
                Text(L.t("safety.\(i)")).font(Theme.body(13, .medium)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if (known ?? bracket) == .teen {
            Text(ar ? "لعمر 17: اللعب أونلاين للأصدقاء والدعوات بس، وماكو دردشة كتابة. المشتريات عن طريق Apple."
                    : L.tr("At 17: online play is friends and invites only, with no text chat. Purchases go through Apple."))
                .font(Theme.body(11, .medium)).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
        }
        Button { agreed.toggle(); Haptics.shared.tap() } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: agreed ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(agreed ? Theme.teal : Theme.dim)
                Text(ar ? "قريت نصائح السلامة ووافقت على شروط الاستخدام (لعمر 17+)" : L.tr("I read the safety tips and accept the Terms of Use (ages 17+)"))
                    .font(Theme.body(13, .heavy)).foregroundStyle(.white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("safetyTick0")
        HStack(spacing: 14) {
            if let u = Brand.termsURL { Link(ar ? "شروط الاستخدام" : L.tr("Terms of Use"), destination: u) }
            if let u = Brand.privacyURL { Link(ar ? "الخصوصية" : L.tr("Privacy"), destination: u) }
        }
        .font(Theme.body(12, .heavy)).tint(Theme.teal)
        Button(L.t("safety.agree")) { submit() }
            .buttonStyle(PlayButtonStyle(enabled: canGo))
            .disabled(!canGo)
            .accessibilityIdentifier("safetyAgree")
            .padding(.top, 2)
    }

    private func submit() {
        guard let b = known ?? bracket, b.canPlay else { locked = true; return }
        store.profile.settings.safetyAccepted = true
        store.profile.termsVersion = TermsInfo.version
        Haptics.shared.success(); SFX.shared.play(.go)
        GameCenter.shared.authenticate()   // quiet; Apple's sign-in sheet only shows if the player taps Game Center later
        onDone()
    }
}

/// Build 26: values for the age wheels (month names in the game's language, the last 100 years).
enum AgeWheel {
    static func years(now: Date = Date()) -> [Int] {
        let y0 = Calendar(identifier: .gregorian).component(.year, from: now)
        return Array(stride(from: y0, through: y0 - 100, by: -1))
    }
    /// The wheel opens on a year that is not yet old enough, so nobody can pass by tapping Continue straight away.
    static func defaultYear(now: Date = Date()) -> Int { Calendar(identifier: .gregorian).component(.year, from: now) - 10 }
    static func monthName(_ m: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: L.lang == .ar ? "ar_IQ" : L.lang.localeID)
        let names = f.standaloneMonthSymbols ?? []
        return names.indices.contains(m - 1) ? names[m - 1] : "\(m)"
    }
}

// MARK: - Rankings: Game Center (global / friends / around me) with the local list as the offline fallback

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
            case .zigzag:
                for k in 0..<4 {
                    var p = Path()
                    let y: CGFloat = CGFloat(k) * size.height / 4 + 2
                    for i in 0...10 {
                        let dy: CGFloat = i % 2 == 0 ? 0 : size.height / 8
                        let pt = CGPoint(x: CGFloat(i) * size.width / 10, y: y + dy)
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    g.stroke(p, with: .color(k % 2 == 0 ? b : c), lineWidth: 2)
                }
            case .tigerStripe:
                for k in 0..<7 {
                    var p = Path()
                    let x: CGFloat = CGFloat(k) * size.width / 6
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addQuadCurve(to: CGPoint(x: x + 4, y: size.height), control: CGPoint(x: x + 8, y: size.height / 2))
                    g.stroke(p, with: .color(b), lineWidth: 2.5)
                }
            case .honeycomb, .proHive:
                for i in 0..<18 {
                    let cw: CGFloat = size.width / 6, ch: CGFloat = size.height / 3
                    let x: CGFloat = CGFloat(i % 6) * cw + (i / 6 % 2 == 0 ? 0 : cw / 2)
                    let y: CGFloat = CGFloat(i / 6) * ch
                    g.stroke(Path(ellipseIn: CGRect(x: x + 1, y: y + 1, width: cw - 2, height: ch - 2)), with: .color(b), lineWidth: 1.2)
                }
            default:
                // Pro animated finishes: a glowing sweep of the set colours (the 3D preview shows the animation)
                g.fill(Path(r), with: .linearGradient(Gradient(colors: [a, b.opacity(0.9), c, a]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
                for k in 0..<3 {
                    var p = Path()
                    let x: CGFloat = CGFloat(k) * size.width / 3 + 6
                    p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + 10, y: 0))
                    g.stroke(p, with: .color(.white.opacity(0.55)), lineWidth: 1.2)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Calling card shown to the player who was just tagged (party / same room)

struct CallingCard: View {
    let name: String
    /// Build 21: the rival's card looks (avatar + frame) when known.
    var card: PlayerCard? = nil
    var body: some View {
        HStack(spacing: 10) {
            if let c = card, c.avatarID != nil || c.frameID != nil { CardBadge(card: c, size: 30) } else { Rosette().fill(Theme.gold).frame(width: 26, height: 26) }
            VStack(alignment: .leading, spacing: 0) {
                Text(L.lang == .ar ? "سقطت بيد" : L.tr("Brought down by")).font(Theme.body(11, .bold)).foregroundStyle(Theme.dim)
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
