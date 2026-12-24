import SwiftUI

/// Settings with side tabs: Account · Graphics · Controls · Audio · HUD · Gameplay · Safety · Privacy · Help.
/// Everything is saved on this iPhone right away (ProfileStore). No sign-in: the profile is local.
struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var shop = PurchaseStore.shared
    @Environment(\.dismiss) var dismiss
    @State private var tab: Tab = .account
    @State private var voiceNote: String?
    @State private var confirmReset = false
    @State private var showBadge = false
    @State private var showLayout = false
    @State private var nameDraft = ""
    @State private var showLicenses = false
    @State private var nameRejected = false
    @State private var showHowTo = false

    private func commitName() {
        if let n = NameFilter.sanitised(nameDraft) { store.profile.name = n; nameRejected = false } else { nameRejected = true; nameDraft = store.profile.name }
    }

    enum Tab: String, CaseIterable {
        case account, graphics, controls, audio, hud, gameplay, safety, privacy, help
        var symbol: String {
            switch self {
            case .account: return "person.crop.circle"
            case .graphics: return "sparkles.tv"
            case .controls: return "gamecontroller"
            case .audio: return "speaker.wave.2"
            case .hud: return "rectangle.on.rectangle"
            case .gameplay: return "scope"
            case .safety: return "exclamationmark.shield"
            case .privacy: return "lock.shield"
            case .help: return "questionmark.circle"
            }
        }
        var title: String {
            let ar = L.lang == .ar
            switch self {
            case .account: return ar ? "الحساب" : "Account"
            case .graphics: return ar ? "الرسوميات" : "Graphics"
            case .controls: return ar ? "التحكم" : "Controls"
            case .audio: return ar ? "الصوت" : "Audio"
            case .hud: return ar ? "الواجهة" : "HUD"
            case .gameplay: return ar ? "اللعب" : "Gameplay"
            case .safety: return L.t("settings.tab.safety")
            case .privacy: return L.t("settings.tab.privacy")
            case .help: return L.t("settings.tab.help")
            }
        }
    }

    private var ar: Bool { L.lang == .ar }

    /// Two-way binding into the saved settings.
    private func bind<T>(_ kp: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { store.profile.settings[keyPath: kp] }, set: { store.profile.settings[keyPath: kp] = $0 })
    }

    var body: some View {
        ZStack {
            Theme.navy.ignoresSafeArea()
                .fullScreenCover(isPresented: $showHowTo) {
                    HowToPlayCard { showHowTo = false }
                        .background(Theme.navy.ignoresSafeArea())
                }
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 32, height: 32).background(Circle().fill(Color.white.opacity(0.12))) }
                            .foregroundStyle(.white)
                            .accessibilityIdentifier("closeSheet")
                        Text(L.t("home.settings").uppercased()).font(Theme.display(16))
                    }
                    .padding(.bottom, 4)
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(Tab.allCases, id: \.self) { t in
                                Button { tab = t; Haptics.shared.tap() } label: {
                                    Label(t.title.uppercased(), systemImage: t.symbol)
                                        .font(Theme.display(12))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 10).padding(.vertical, 7)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(tab == t ? Theme.teal.opacity(0.25) : .clear))
                                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tab == t ? Theme.teal : .clear))
                                }
                                .foregroundStyle(.white)
                                .accessibilityIdentifier("settingsTab_\(t.rawValue)")
                            }
                        }
                    }
                }
                .frame(width: 170)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { content }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .tint(Theme.teal)
                }
                .background(MenuPanel())
            }
            .padding(.horizontal, 22).padding(.vertical, 14)
        }
        .alert(L.t("settings.reset"), isPresented: $confirmReset) {
            Button(L.t("settings.reset"), role: .destructive) { store.reset() }
            Button(L.t("common.back"), role: .cancel) {}
        } message: {
            Text(ar ? "يرجّع المستوى والشرارات والأسلحة والإحصائيات للبداية. مشتريات المتجر (الأشكال المدفوعة) تبقى." :
                    "Level, Sparks, weapons and stats go back to the start. Babylon Shop finishes you bought stay yours.")
        }
        .sheet(isPresented: $showBadge) {
            BadgeView().environmentObject(store).presentationBackground(Theme.navy)
        }
        .fullScreenCover(isPresented: $showLayout) {
            LayoutEditor().environmentObject(store)
        }
    }

    // MARK: - Rows

    private func header(_ s: String) -> some View {
        Text(s.uppercased()).font(Theme.body(11, .heavy)).foregroundStyle(Theme.teal).padding(.top, 4)
    }

    private func note(_ s: String) -> some View {
        Text(s).font(Theme.body(11)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func slider(_ title: String, _ kp: WritableKeyPath<Settings, Double>, _ range: ClosedRange<Double>, percent: Bool = true, id: String) -> some View {
        let v = store.profile.settings[keyPath: kp]
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(Theme.body(13, .heavy))
                Spacer()
                Text(percent ? "\(Int((v * 100).rounded()))%" : String(format: "%.2f×", v)).font(Theme.body(12, .bold)).foregroundStyle(Theme.dim)
            }
            Slider(value: bind(kp), in: range)
                .accessibilityIdentifier(id)
        }
    }

    private func toggle(_ title: String, _ kp: WritableKeyPath<Settings, Bool>, id: String) -> some View {
        Toggle(title, isOn: bind(kp)).font(Theme.body(13, .heavy)).accessibilityIdentifier(id)
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .account:
            header(L.t("settings.name"))
            TextField(L.t("settings.name"), text: $nameDraft, onCommit: commitName)
                .font(Theme.title(20))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.3)))
                .accessibilityIdentifier("nameField")
                .onAppear { nameDraft = store.profile.name }
                .onChange(of: nameDraft) { _, v in if v.count > 16 { nameDraft = String(v.prefix(16)) } }
            if nameRejected { note(ar ? "هالاسم ما ينفع. جرّب اسم ثاني." : "That name isn't allowed. Try another.") }
            note(ar ? "اسمك المحلي يبين بالحفلات بنفس الغرفة. أونلاين يبين اسمك بـ Game Center." :
                    "Your local name shows in same-room parties. Online, your Game Center name is shown.")
            GameCenterRow()
            header(ar ? "اللقب" : "Title")
            TitlePicker()
            Picker(L.t("settings.lang"), selection: Binding(get: { store.profile.settings.lang }, set: { store.setLang($0) })) {
                ForEach(Lang.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("langPicker")
            Button { showBadge = true } label: { Label(L.t("home.badge"), systemImage: "qrcode.viewfinder") }
                .font(Theme.body(14, .heavy)).foregroundStyle(Theme.teal)
                .accessibilityIdentifier("tileBadge")
            StatsGrid()
            header(ar ? "المشتريات" : "Purchases")
            Button {
                Task { await shop.restore() }
            } label: {
                Label(shop.phase == .restoring ? (ar ? "جاري الاسترجاع…" : "Restoring…") : (ar ? "استرجاع المشتريات" : "Restore Purchases"),
                      systemImage: "arrow.clockwise.circle")
            }
            .font(Theme.body(14, .heavy)).foregroundStyle(Theme.teal)
            .disabled(shop.phase == .restoring)
            .accessibilityIdentifier("restorePurchases")
            if let m = shop.message { note(m) }
            note(ar ? "المشتريات تتم عن طريق Apple. ما نجمع أي بيانات ولا عندنا سيرفر." : "Purchases are handled by Apple. We collect no data and run no server.")
            Button(L.t("settings.reset"), role: .destructive) { confirmReset = true }.font(Theme.body(14, .heavy))
                .accessibilityIdentifier("resetProgress")

        case .graphics:
            header(ar ? "عرض الكاميرا" : "Camera view")
            Picker("", selection: bind(\.cameraView)) {
                Text(ar ? "واسع" : "Wide").tag(CameraView.wide)
                Text(ar ? "الصورة كاملة" : "Whole picture").tag(CameraView.full)
                Text(ar ? "ملء الشاشة" : "Fill screen").tag(CameraView.fill)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("cameraViewPicker")
            note(ar ? "واسع: تشوف الغرفة بحجمها الطبيعي مثل كاميرا الفيديو، بحواف داكنة خفيفة على الجانبين. الصورة كاملة: كل اللي تشوفه الكاميرا. ملء الشاشة: يقص فوق وجوّه فتبيّن الأشياء أقرب. ينطبق من المباراة الجاية." :
                    "Wide: the room at its natural size, like the Camera app's video mode, with thin dark side bars. Whole picture: everything the camera sees. Fill screen: crops the top and bottom, so things look closer. Applies from the next match.")
            header(ar ? "الجودة" : "Quality preset")
            Picker("", selection: bind(\.quality)) {
                ForEach(QualityPreset.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("qualityPicker")
            note(qualityNote(store.profile.settings.quality))
            toggle(ar ? "تكسترات عالية الدقة (2048 للأجهزة القوية لما يكون بارد)" : "High-res textures (2048 on strong iPhones while cool)", \.hiResTextures, id: "hiResToggle")
            slider(ar ? "كثافة المؤثرات" : "Effects density", \.effectsDensity, 0.3...1, id: "fxDensity")
            toggle(ar ? "أثر الطلقة على الجدار (علامة خفيفة صغيرة)" : "Shot marks on walls (small, light)", \.roomDamage, id: "roomDamageToggle")
            note(ar ? "علامة احتراق صغيرة تختفي بعد ثواني. ماكو تكسير ولا زجاج. كل شي يبقى على الجهاز." : "A small scorch mark that fades after a few seconds. No breaking, no glass. Everything stays on this iPhone.")
            if ArenaCore.occlusionSupported {
                toggle(ar ? "تغطية الأشخاص (أثقل على الجهاز)" : "People occlusion (heavier on the phone)", \.occlusion, id: "occlusionToggle")
            }
            header(ar ? "معدل الإطارات" : "Frame rate")
            Picker("", selection: bind(\.frameRate)) {
                Text(ar ? "٣٠ (أبرد، الافتراضي)" : "30 FPS (cooler, default)").tag(30)
                Text(ar ? "٦٠ أداء" : "60 FPS Performance").tag(60)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("frameRatePicker")
            note(ar ? "٣٠ إطار يبرّد الجهاز ويوفّر بطارية. ٦٠ أنعم بس يسخّن أسرع، ولما الجهاز يدفى ينزل وحده لـ ٣٠." :
                    "30 FPS keeps the iPhone cooler and saves battery. 60 is smoother but warms up faster; it drops to 30 by itself when the phone gets warm.")
            toggle(ar ? "توفير البطارية" : "Battery saver", \.batterySaver, id: "batterySaverToggle")
            note(ar ? "يطفي الأشياء الثقيلة: مسح الغرفة، تغطية الأشخاص، الظلال، المؤثرات السينمائية، نص الجزيئات، ودقة رسم أقل شوية (٨٠٪). ينطبق من المباراة الجاية." :
                    "Turns the heavy parts off: room scan, people occlusion, shadows, cinematic effects, half the particles and a slightly lower render resolution (80%). Applies from the next match.")
            toggle(ar ? "مؤثرات سينمائية (حواف داكنة خفيفة)" : "Cinematic effects (soft dark edges)", \.cinematic, id: "cinematicToggle")

        case .controls:
            header(ar ? "التصويب" : "Aim")
            toggle(ar ? "تثبيت التصويب (يخفف رجفة الإيد)" : "Steady aim (smooths hand shake)", \.steadyAim, id: "steadyAimToggle")
            if store.profile.settings.steadyAim {
                slider(ar ? "قوة التثبيت" : "Steadiness", \.steadyStrength, 0...1, id: "steadyStrength")
            }
            note(ar ? "بالواقع المعزز تصوّب بتحريك الآيفون نفسه، فماكو حساسية مثل ألعاب الشاشة. التثبيت يخفف الرجفة بس، وكل ما قوّيته يصير التصويب أنعم وأبطأ شوية." :
                    "In AR you aim by moving the iPhone itself, so there is no look sensitivity like a screen game. Steady aim only smooths shake: stronger is smoother and slightly slower.")
            toggle(ar ? "رمي تلقائي لما يكون الهدف بالنص" : "Auto-fire when the crosshair is on a target", \.autoFire, id: "autoFireToggle")
            header(ar ? "الأزرار" : "Buttons")
            toggle(L.t("settings.lefty"), \.lefty, id: "leftyToggle")
            toggle(ar ? "زر رمي ثاني على الجهة الثانية" : "Second fire button on the other side", \.leftFire, id: "leftFireToggle")
            note(ar ? "افتراضياً الجهة الثانية بيها زر التنشين بس. شغّلها إذا تحب ترمي بالإبهامين." : "By default the other side has the aim button only. Turn this on to fire with either thumb.")
            slider(ar ? "حجم زر الرمي" : "Fire button size", \.fireScale, 0.7...1.4, id: "fireScale")
            Button { showLayout = true } label: {
                Label(ar ? "ترتيب الأزرار (اسحب زر الرمي)" : "Edit layout (drag the fire button)", systemImage: "hand.draw")
                    .font(Theme.body(14, .heavy))
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.teal))
            }
            .foregroundStyle(Theme.teal)
            .accessibilityIdentifier("layoutEditor")

        case .audio:
            slider(ar ? "الصوت العام" : "Master volume", \.masterVolume, 0...1, id: "masterVol")
            slider(ar ? "الموسيقى" : "Music", \.musicVolume, 0...1, id: "musicVol")
            slider(ar ? "المؤثرات" : "Sound effects", \.sfxVolume, 0...1, id: "sfxVol")
            slider(ar ? "التنبيهات الصوتية (العد، الموجات، الزعيم)" : "Voice & call-outs", \.voiceVolume, 0...1, id: "voiceVol")
            slider(ar ? "قوة الاهتزاز" : "Haptics intensity", \.hapticStrength, 0...1, id: "hapticStrength")
            note(ar ? "صفر يعني مطفي (للصوت والموسيقى والاهتزاز)." : "0 means off (sound, music and haptics).")

        case .hud:
            slider(ar ? "حجم الواجهة" : "HUD scale", \.hudScale, 0.75...1.25, id: "hudScale")
            slider(ar ? "شفافية الواجهة" : "HUD opacity", \.hudOpacity, 0.4...1, id: "hudOpacity")
            header(ar ? "السلاح بالإيد" : "Weapon in hand")
            slider(ar ? "حجم السلاح" : "Weapon size", \.weaponSize, 0.6...1.2, id: "weaponSize")
            slider(ar ? "بُعد السلاح (مجال الرؤية)" : "Weapon distance (FOV)", \.weaponReach, 0.9...1.4, percent: false, id: "weaponReach")
            note(ar ? "صغّر الحجم أو زيد البُعد إذا السلاح يغطي الشاشة." : "Lower the size or raise the distance if the gun covers too much of the screen.")
            toggle(ar ? "عرض عدد الإطارات (FPS)" : "Show FPS", \.showFPS, id: "fpsToggle")
            toggle(ar ? "الرادار (الخريطة الصغيرة)" : "Minimap radar", \.minimap, id: "minimapToggle")
            toggle(ar ? "أرقام النقاط الطايرة" : "Damage / score numbers", \.damageNumbers, id: "damageNumbersToggle")
            toggle(ar ? "مقدمة اللعبة عند الفتح" : "Intro when the app opens", \.intro, id: "introToggle")
            header(ar ? "تشخيص" : "Diagnostics")
            toggle(ar ? "مراقب التعليق (يسجّل أي توقف أكثر من ٢٥٠ ملي ثانية)" : "Hang watchdog (logs stalls over 250 ms)", \.hangWatchdog, id: "watchdogToggle")
            note(ar ? "للتجربة بس: يطلع سجل صغير أثناء اللعب. مطفي افتراضياً." : "For testing only: shows a small log during play. Off by default.")

        case .gameplay:
            header(ar ? "إضافات اختيارية (مطفية افتراضياً، أثقل على الجهاز)" : "Optional extras (off by default, heavier on the phone)")
            toggle(ar ? "الدرونات تتخبى ورا الأثاث الحقيقي (LiDAR)" : "Drones hide behind real furniture (LiDAR)", \.roomCover, id: "roomCoverToggle")
            note(ar ? "هاي تشغّل مسح الغرفة أثناء اللعب، فتسخّن الجهاز أكثر. اللعبة الأساسية خفيفة بدونها. نمط «كنوز بابل» موجود دائماً بقائمة اللعب الفردي." : "These scan the room during play, so the iPhone works harder. The core game stays light without them. Babylon Treasure is always in the solo menu.")
            header(ar ? "الشبح" : "Ghost")
            toggle(ar ? "شبح أفضل جولة (يلعب وياك)" : "Ghost of your best run", \.ghost, id: "ghostToggle")
            note(ar ? "نحفظ مسار أفضل جولة لكل نمط على جهازك بس، وتطلع كخيال شفاف بالجولة الجاية." : "Your best run's path per mode is kept on this iPhone only and replays as a see-through ghost next time.")
            header(ar ? "أوامر صوتية (لهجة عراقية)" : "Voice commands (Iraqi Arabic)")
            Toggle(ar ? "أوامر صوتية: ريلود · بدّل · درع · وكف" : "Voice commands: reload · swap · shield · stop", isOn: Binding(
                get: { store.profile.settings.voiceCommands },
                set: { on in
                    if !on { store.profile.settings.voiceCommands = false; return }
                    VoiceCommander.requestAccess { ok, why in
                        store.profile.settings.voiceCommands = ok
                        voiceNote = why
                    }
                }))
                .font(Theme.body(13, .heavy)).accessibilityIdentifier("voiceToggle")
            note(voiceNote ?? (ar ? "مطفية افتراضياً. التعرّف يصير على الآيفون نفسه بس (بدون إنترنت)، وما نسجّل أو نحفظ صوتك. الأزرار تبقى شغالة دائماً." :
                                "Off by default. Recognition runs on this iPhone only (no internet); your voice is never recorded or saved. Buttons always work too."))
            header(ar ? "شكل علامة التصويب" : "Crosshair")
            Picker("", selection: bind(\.crosshair)) {
                ForEach(CrosshairStyle.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("crosshairPicker")
            HStack(spacing: 10) {
                ForEach([0xFFFFFF, 0x3DF5FF, 0xB6FF3B, 0xFFE066, 0xFF4FD8, 0xFF7A6B] as [UInt32], id: \.self) { c in
                    Button { store.profile.settings.crosshairColor = c; Haptics.shared.tap() } label: {
                        Circle().fill(Color(hex: c)).frame(width: 28, height: 28)
                            .overlay(Circle().strokeBorder(store.profile.settings.crosshairColor == c ? Color.white : .clear, lineWidth: 3).padding(-4))
                    }
                    .accessibilityIdentifier("crossColor_\(String(c, radix: 16))")
                }
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.45)).frame(width: 70, height: 50)
                    Crosshair(locked: false, spread: 0, hitPulse: 0, hidden: false)
                }
            }
            header(ar ? "علامة الإصابة" : "Hit marker")
            Picker("", selection: bind(\.hitMarker)) {
                ForEach(HitMarkerStyle.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("hitMarkerPicker")
            header(ar ? "وضع عمى الألوان" : "Colour-blind mode")
            Picker("", selection: bind(\.colorBlind)) {
                ForEach(ColorBlindMode.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("colorBlindPicker")
            HStack(spacing: 8) {
                let m = store.profile.settings.colorBlind
                PillLabel(text: ar ? "هدف" : "Target", color: Color(hex: m.lock))
                PillLabel(text: ar ? "خطر" : "Danger", color: Color(hex: m.danger))
                PillLabel(text: ar ? "سليم" : "OK", color: Color(hex: m.good))
            }

        case .safety:
            ForEach(1...5, id: \.self) { i in
                Label(L.t("safety.\(i)"), systemImage: "checkmark.shield").font(Theme.body(13, .medium))
            }
            Label(L.t("check.drive"), systemImage: "car.fill").font(Theme.body(13, .heavy)).foregroundStyle(Theme.amber)
            Text(L.t("settings.safety.age")).font(Theme.body(12)).foregroundStyle(Theme.amber)
        case .privacy:
            Text(L.t("settings.privacy.body")).font(Theme.body(13, .regular))
                .accessibilityIdentifier("privacyText")
            note(ar ? "آثار الطلقات: الجهاز يعرف الجدران والأرضية بس حتى يحط علامة حرق صغيرة تختفي بعد ثواني. هالمعلومات تبقى بذاكرة الجهاز وتنمسح. ما يتسجل أو يتحفظ أو ينرفع شي." :
                    "Shot marks: the iPhone only finds walls and floors to place a small scorch mark that fades in seconds. That stays in this iPhone's memory and is dropped. Nothing is recorded, saved or uploaded.")
            Label(L.t("settings.alerts.body"), systemImage: "bell.slash").font(Theme.body(12, .medium)).foregroundStyle(Theme.dim)
            if let u = Brand.privacyURL { Link(ar ? "سياسة الخصوصية" : "Privacy Policy", destination: u).font(Theme.body(14, .heavy)) }
            note(ar ? "Game Center تديره Apple: اسمك المستعار ونقاطك عند Apple، مو عندنا. المشتريات كلها عن طريق Apple." :
                    "Game Center is run by Apple: your alias and scores are held by Apple, not by us. All purchases go through Apple.")
        case .help:
            // build 14: the first-match tips, any time
            Button { showHowTo = true } label: {
                Label(ar ? "شلون تلعب" : "How to play", systemImage: "questionmark.circle.fill").font(Theme.body(14, .heavy))
            }
            .buttonStyle(NeonButtonStyle(color: Theme.cyan, filled: false))
            .accessibilityIdentifier("howToButton")
            ForEach(1...4, id: \.self) { i in
                Text(L.t("help.\(i)")).font(Theme.body(13, .medium)).fixedSize(horizontal: false, vertical: true)
            }
            if let u = Brand.supportURL { Link(L.t("settings.support"), destination: u).font(Theme.body(14, .heavy)) }
            if let u = Brand.termsURL { Link(ar ? "شروط الاستخدام" : "Terms of Use", destination: u).font(Theme.body(14, .heavy)) }
            Divider().overlay(Color.white.opacity(0.2))
            DisclosureGroup(isExpanded: $showLicenses) {
                Text(Credits.text)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("credits")
            } label: {
                Text(ar ? "التراخيص (Licenses)" : "Licenses").font(Theme.body(14, .heavy)).foregroundStyle(.white)
            }
            .tint(Theme.gold)
            Text(L.f("settings.version", (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") + ")"))
                .font(Theme.body(12)).foregroundStyle(Theme.dim)
        }
    }

    private func qualityNote(_ q: QualityPreset) -> String {
        switch q {
        case .auto: return ar ? "تلقائي: أعلى جودة، وتنزل وحدها إذا الجهاز سخن أو ثقل." : "Auto: full quality that steps down by itself when the phone warms up or slows."
        case .low: return ar ? "منخفض: أقل مؤثرات، بدون شبكة الغرفة ولا تكسير بالصورة. الأبرد." : "Low: fewest effects, no room mesh or camera breaks. Coolest."
        case .medium: return ar ? "متوسط: مؤثرات أقل، شبكة الغرفة شغالة، بدون تكسير بالصورة." : "Medium: fewer effects, room mesh on, no camera breaks."
        case .high: return ar ? "عالي: كل المؤثرات والتكسير، بدون انعكاسات الغرفة." : "High: all effects and breaks, no room reflections."
        case .ultra: return ar ? "فائق: كل شي شغال، ويه انعكاسات الغرفة على المعدن." : "Ultra: everything on, including room reflections on metal."
        }
    }
}

/// Drag the main fire button to where your thumb rests (saved as an offset from its default spot).
struct LayoutEditor: View {
    @EnvironmentObject var store: ProfileStore
    @Environment(\.dismiss) var dismiss
    @State private var drag: CGSize = .zero

    var body: some View {
        let s = store.profile.settings
        let lefty = s.lefty
        ZStack {
            CameraBackdrop().ignoresSafeArea()
            Crosshair(locked: false, spread: 0, hitPulse: 0, hidden: false)
            VStack(spacing: 8) {
                Text(L.lang == .ar ? "اسحب زر الرمي الأحمر لمكان إبهامك" : "Drag the red fire button to where your thumb rests")
                    .font(Theme.body(15, .heavy))
                HStack(spacing: 12) {
                    Button(L.lang == .ar ? "رجّع الافتراضي" : "Reset") {
                        store.profile.settings.fireOffsetX = 0; store.profile.settings.fireOffsetY = 0; store.profile.settings.fireScale = 1
                    }
                    .accessibilityIdentifier("layoutReset")
                    Button(L.lang == .ar ? "تم" : "Done") { dismiss() }.buttonStyle(PlayButtonStyle(enabled: true))
                        .accessibilityIdentifier("layoutDone")
                }
                .font(Theme.body(14, .heavy))
                Spacer()
            }
            .padding(.top, 20)
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    if lefty { fire(s, lefty: true); Spacer(); ghostLeft } else { ghostLeft; Spacer(); fire(s, lefty: false) }
                }
            }
            .padding(.horizontal, 22).padding(.bottom, 14)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var ghostLeft: some View {
        VStack(spacing: 14) {
            HUDRound(size: 70, tint: Color(hex: 0xFF4A4A)) { Image(systemName: "scope").font(.system(size: 24, weight: .bold)) }.opacity(0.4)
            HUDRound(size: 54, tint: Theme.cyan) { Image(systemName: "viewfinder").font(.system(size: 20, weight: .bold)) }.opacity(0.4)
        }
    }

    private func fire(_ s: Settings, lefty: Bool) -> some View {
        let dir: Double = lefty ? -1 : 1
        let x = s.fireOffsetX * 110 * dir + drag.width
        let y = s.fireOffsetY * 70 + drag.height
        return HUDRound(size: 86 * s.fireScale, tint: Color(hex: 0xFF4A4A), active: drag != .zero) {
            Image(systemName: "scope").font(.system(size: 30 * s.fireScale, weight: .bold))
        }
        .offset(x: x, y: y)
        .gesture(DragGesture().onChanged { v in drag = v.translation }.onEnded { v in
            store.profile.settings.fireOffsetX = max(-1, min(1, s.fireOffsetX + Double(v.translation.width) / 110 * dir))
            store.profile.settings.fireOffsetY = max(-1, min(1, s.fireOffsetY + Double(v.translation.height) / 70))
            drag = .zero
            Haptics.shared.tap()
        })
        .accessibilityIdentifier("layoutFire")
    }
}

private struct StatsGrid: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let s = store.profile.stats
        let acc = s.accuracyPercent
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
            StatTile(title: L.lang == .ar ? "الطلقات" : "Shots", value: "\(s.beamsFired)", color: Theme.gold)
            StatTile(title: L.lang == .ar ? "الإصابات" : "Hits", value: "\(s.hitsCounted)", color: Theme.teal)
            StatTile(title: L.t("stats.matches"), value: "\(s.matches)", color: Theme.magenta)
            StatTile(title: L.t("stats.wins"), value: "\(s.wins)", color: Theme.amber)
            StatTile(title: L.t("stats.tags"), value: "\(s.tags)", color: Theme.cyan)
            StatTile(title: L.t("stats.drones"), value: "\(s.drones)", color: Theme.lime)
            StatTile(title: L.t("stats.bestWave"), value: "\(s.bestWave)", color: Theme.violet)
            StatTile(title: L.t("stats.bosses"), value: "\(s.bosses)", color: Theme.magenta)
            StatTile(title: L.t("stats.accuracy"), value: "\(acc)%", color: Theme.cyan)
            StatTile(title: L.t("home.practice"), value: "\(s.practiceBest)", color: Theme.lime)
        }
    }
}

/// Licences for the third-party assets bundled in Babylon AR.
enum Credits {
    static let text = """
    3D weapons and their PBR textures: "Arsenal 128" by RetroFleshed (Marc Macbain, retrofleshed.itch.io) — royalty-free game licence, credit appreciated. Renamed and re-finished for Babylon AR.
    Real weapon recordings (shots, reloads, bolts, pumps): Free Firearms SFX Library (github.com/buddingmonkey) via RetroFleshed Arsenal 128 — CC0 1.0.
    Muzzle flame card: RetroFleshed Arsenal 128 muzzle-flash pack — same licence as above.
    3D drones & boss: "Quad-Rotor Recon Drone", "Spherical Hover Sentry Drone" and "Bipedal Combat Mech" by tevy (tevy.dev) — CC0 1.0.
    First-person arms: "fps arms (rigged only)" by para (opengameart.org, made with MakeHuman) — CC0 1.0. Gloves and sleeves re-textured for Babylon AR with ambientCG materials (Leather027, Leather039, Fabric036) — CC0 1.0.
    Layered gunshots: the CC0 recordings above mixed with original sub punch, mechanical action and room-tail layers made for Babylon AR.
    Other weapon and impact sounds: "Impacts/Gun/sfx" by Eldritch Grim; "Gunshots" by kurt — CC0 (opengameart.org).
    Effects: "50 CC0 Sci-Fi SFX" and "100 CC0 SFX" by rubberduck; "Explosion" by TinyWorlds; "Chunky Explosion" by Joth — CC0.
    Music: menu theme (maqam Hijaz, oud-style and frame drum) original to Babylon AR; "Fast fight / battle music (looped)" by XCVG; "Let the Games Begin" by section31; "Boss Battle Music" by Juhani Junkala (SubspaceAudio) — CC0.
    Preview lighting for store images: Poly Haven HDRIs (polyhaven.com) — CC0.
    Interface, app icon, light effects, beacons, badges, weapon attachments, room-damage decals, weapon skin shaders, music and their sounds: original to Babylon AR.
    """
}
