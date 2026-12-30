import SwiftUI

/// Build 17 Settings: one compact landscape screen with a side rail of seven tabs (Graphics · Controls · Audio ·
/// Gameplay & HUD · Account & Game Center · Accessibility · Privacy & Help). Every option is a row of the same
/// size, grouped in small cards, and saved on this iPhone right away (ProfileStore). Build-8 colours.
struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var shop = PurchaseStore.shared
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var tab: SettingsTab = .graphics
    @State private var voiceNote: String?
    @State private var confirmReset = false
    @State private var confirmSettingsReset = false
    @State private var showBadge = false
    @State private var showLayout = false
    @State private var nameDraft = ""
    @State private var showLicenses = false
    @State private var nameRejected = false
    @State private var showHowTo = false

    init(initialTab: SettingsTab = .graphics) { _tab = State(initialValue: initialTab) }

    private func commitName() {
        if let n = NameFilter.sanitised(nameDraft) { store.profile.name = n; nameRejected = false } else { nameRejected = true; nameDraft = store.profile.name }
    }

    private var ar: Bool { L.lang == .ar }
    private var s: Settings { store.profile.settings }

    /// Two-way binding into the saved settings.
    private func bind<T>(_ kp: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { store.profile.settings[keyPath: kp] }, set: { store.profile.settings[keyPath: kp] = $0 })
    }

    var body: some View {
        ZStack {
            // build 26: the settings portal backdrop (mode-art look) instead of a flat navy sheet
            PortalBackdrop(scene: "settings", animated: false)
                .fullScreenCover(isPresented: $showHowTo) {
                    HowToPlayCard { showHowTo = false }
                        .background(Theme.navy.ignoresSafeArea())
                }
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30)
                            .background(ChamferRect33(cut: 5).fill(Color.white.opacity(0.04)))
                            .overlay(ChamferRect33(cut: 5).strokeBorder(Obsidian33.line, lineWidth: 1))
                    }
                    .foregroundStyle(Color(hex: Obsidian33.goldHi))
                    .accessibilityIdentifier("closeSheet")
                    Text(L.t("home.settings").uppercased()).font(Theme.display(MenuMetrics.title + 1)).foregroundStyle(Color(hex: Obsidian33.goldHi))
                    Rectangle().fill(Theme.teal).frame(width: 5, height: 5).rotationEffect(.degrees(45))
                    Text(tab.title.uppercased()).font(Obsidian33.serif(MenuMetrics.body + 1, .medium)).foregroundStyle(Theme.teal).lineLimit(1)
                    Spacer()
                }
                HStack(alignment: .top, spacing: 10) {
                    rail
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) { content }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .tint(Theme.teal)
                    }
                    .scrollIndicators(.hidden)
                    .background(MenuPanel(tint: Theme.teal))
                    .id(tab)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
        }
        .alert(L.t("settings.reset"), isPresented: $confirmReset) {
            Button(L.t("settings.reset"), role: .destructive) { store.reset() }
            Button(L.t("common.back"), role: .cancel) {}
        } message: {
            Text(ar ? "يرجّع المستوى والشرارات والأسلحة والإحصائيات للبداية. ما ينرجع. مشتريات المتجر (الأشكال المدفوعة) تبقى." :
                    L.tr("Level, Sparks, weapons and stats go back to the start. This can't be undone. Babylon Shop finishes you bought stay yours."))
        }
        .alert(ar ? "رجّع الإعدادات الافتراضية؟" : L.tr("Restore default settings?"), isPresented: $confirmSettingsReset) {
            Button(ar ? "رجّع" : L.tr("Restore"), role: .destructive) {
                store.profile.settings = SettingsReset.defaults(keeping: store.profile.settings)
                Haptics.shared.success()
            }
            Button(L.t("common.back"), role: .cancel) {}
        } message: {
            Text(ar ? "كل الخيارات ترجع مثل أول مرة (اللغة تبقى). تقدّمك وأسلحتك ومشترياتك ما تتأثر." :
                    L.tr("Every option goes back to how it started (your language stays). Progress, weapons and purchases are not touched."))
        }
        .sheet(isPresented: $showBadge) {
            BadgeView().environmentObject(store).presentationBackground(Theme.navy)
        }
        .coversBackdrop()
        .fullScreenCover(isPresented: $showLayout) {
            HUDLayoutEditor28().environmentObject(store)
        }
    }

    // MARK: - Side rail

    private var rail: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 3) {
                ForEach(SettingsTab.allCases) { t in
                    Button { tab = t; Haptics.shared.tap() } label: {
                        // build 26: glass rail rows with an icon disc (same look as the Store rail)
                        HStack(spacing: 8) {
                            Image(systemName: t.symbol).font(.system(size: 11, weight: .bold)).frame(width: 22, height: 22)
                                .foregroundStyle(tab == t ? Color(hex: Obsidian33.goldHi) : Theme.text.opacity(0.7))
                                .background(ChamferRect33(cut: 4).strokeBorder(tab == t ? Obsidian33.line : Obsidian33.lineFaint, lineWidth: 1))   // build 33
                            Text(t.title).font(Theme.body(MenuMetrics.tab, .heavy)).lineLimit(2).minimumScaleFactor(0.75)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(tab == t ? Color(hex: Obsidian33.goldHi) : Theme.text.opacity(0.72))
                        .padding(.horizontal, 7).padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glass26(radius: 10, tint: Theme.teal, selected: tab == t)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settingsTab_\(t.rawValue)")
                }
            }
        }
        .frame(width: 172)
    }

    // MARK: - Row building blocks (one size everywhere)

    private func group<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Caption26(text: title, tint: Theme.teal)
            c()
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass26(radius: 12)
    }

    private func note(_ t: String) -> some View {
        Text(t).font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func slider(_ title: String, _ kp: WritableKeyPath<Settings, Double>, _ range: ClosedRange<Double>, percent: Bool = true, id: String) -> some View {
        let v = store.profile.settings[keyPath: kp]
        return HStack(spacing: 10) {
            Text(title).font(Theme.body(MenuMetrics.body, .heavy)).lineLimit(2).frame(width: 150, alignment: .leading)
            Slider(value: bind(kp), in: range).accessibilityIdentifier(id)
            Text(percent ? "\(Int((v * 100).rounded()))%" : String(format: "%.2f×", v))
                .font(Theme.num(MenuMetrics.body)).foregroundStyle(Theme.dim).frame(width: 44, alignment: .trailing)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func toggle(_ title: String, _ kp: WritableKeyPath<Settings, Bool>, id: String) -> some View {
        Toggle(title, isOn: bind(kp)).font(Theme.body(MenuMetrics.body, .heavy)).accessibilityIdentifier(id)
    }

    private func segmented<T: Hashable, V: View>(_ title: String, _ kp: WritableKeyPath<Settings, T>, id: String, @ViewBuilder _ options: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(Theme.body(MenuMetrics.body, .heavy))
            Picker(title, selection: bind(kp)) { options() }
                .pickerStyle(.segmented)
                .accessibilityIdentifier(id)
        }
    }

    /// Build 19: equal-width option chips (replaces the system segmented control here, which squeezed and overlapped
    /// in Arabic on small iPhones).
    private func chips(_ items: [(String, Bool, String)], _ pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                Button { pick(i); Haptics.shared.tap() } label: {
                    Text(items[i].0).font(Theme.body(MenuMetrics.body, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(items[i].1 ? Color.black : .white)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(ChamferRect33(cut: 3).fill(items[i].1 ? Theme.teal : Color.white.opacity(0.08)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(items[i].2)
                .accessibilityAddTraits(items[i].1 ? .isSelected : [])
            }
        }
    }

    private func actionRow(_ title: String, symbol: String, tint: Color = Theme.teal, id: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.shared.tap(); action() } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 18)
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: ar ? "chevron.left" : "chevron.right").font(.system(size: 11, weight: .bold)).opacity(0.6)
            }
            .font(Theme.body(MenuMetrics.body, .heavy))
            .foregroundStyle(tint)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(ChamferRect33(cut: 3).strokeBorder(tint.opacity(0.7)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: - Tabs

    @ViewBuilder private var content: some View {
        switch tab {
        case .graphics: graphics
        case .controls: controls
        case .audio: audio
        case .gameplay: gameplay
        case .language: language
        case .account: account
        case .accessibility: accessibility
        case .help: help
        }
    }

    @ViewBuilder private var graphics: some View {
        group(ar ? "الكاميرا" : L.tr("Camera")) {
            segmented(ar ? "عرض الكاميرا" : L.tr("Camera view"), \.cameraView, id: "cameraViewPicker") {
                Text(ar ? "واسع" : L.tr("Wide")).tag(CameraView.wide)
                Text(ar ? "الصورة كاملة" : L.tr("Whole picture")).tag(CameraView.full)
                Text(ar ? "ملء الشاشة" : L.tr("Fill screen")).tag(CameraView.fill)
            }
            note(ar ? "واسع: الغرفة بحجمها الطبيعي بحواف داكنة خفيفة (الأزرار تنحط بالحواف). الصورة كاملة: كل اللي تشوفه الكاميرا. ملء الشاشة: يقص فوق وجوّه فتبيّن الأشياء أقرب. ينطبق من الجولة الجاية." :
                    L.tr("Wide: the room at its natural size with thin dark side bars (the buttons sit in them). Whole picture: everything the camera sees. Fill screen: crops top and bottom, so things look closer. Applies from the next match."))
        }
        group(ar ? "الأداء والحرارة" : L.tr("Performance & heat")) {
            toggle(ar ? "معدل الإطارات تلقائي (60 بالأجهزة الحديثة لما تكون باردة)" : L.tr("Auto frame rate (60 FPS on newer devices while cool)"), \.autoFrameRate, id: "autoFpsToggle")
            segmented(ar ? "معدل الإطارات" : L.tr("Frame rate"), \.frameRate, id: "frameRatePicker") {
                Text(ar ? "30 (أبرد، الافتراضي)" : L.tr("30 FPS (cooler, default)")).tag(30)
                Text(ar ? "60 أداء" : L.tr("60 FPS Performance")).tag(60)
            }
            note(ar ? "30 يبرّد الجهاز ويوفّر بطارية. 60 أنعم بس يسخّن أسرع، ولما الجهاز يدفى ينزل وحده لـ 30." :
                    L.tr("30 keeps the device cooler and saves battery. 60 is smoother but warms up faster; it drops to 30 by itself when the phone gets warm."))
            toggle(ar ? "توفير البطارية" : L.tr("Battery saver"), \.batterySaver, id: "batterySaverToggle")
            note(ar ? "مشغّل افتراضياً: 30 إطار بالجولة ومؤثرات أخف (بدون مسح الغرفة وتغطية الأشخاص والظلال والمؤثرات السينمائية، ونص الجزيئات)، والقوائم ثابتة. الكاميرا تبقى بدقة كاملة. طفّيه = أداء عالي (60 بالأجهزة الحديثة، يصرف بطارية أكثر). يشتغل وحده بوضع الطاقة المنخفضة، أو البطارية تحت 20٪، أو الجهاز حار." :
                    L.tr("On by default: 30 FPS in matches and lighter effects (no room scan, people occlusion, shadows or cinematic effects, half the particles), static menus. The camera stays at full resolution. Off = High performance (60 FPS on newer devices, uses more battery). Turns itself on in Low Power Mode, under 20% battery, or when the device is hot."))
        }
        group(ar ? "الجودة" : L.tr("Quality")) {
            segmented(ar ? "مستوى الجودة" : L.tr("Quality preset"), \.quality, id: "qualityPicker") {
                ForEach(QualityPreset.allCases) { Text($0.name).tag($0) }
            }
            note(qualityNote(s.quality))
            slider(ar ? "كثافة المؤثرات" : L.tr("Effects density"), \.effectsDensity, 0.3...1, id: "fxDensity")
            toggle(ar ? "تكسترات عالية الدقة (للأجهزة القوية لما يكون بارد)" : L.tr("High-res textures (strong devices, while cool)"), \.hiResTextures, id: "hiResToggle")
            toggle(ar ? "أثر الطلقة على الجدار (علامة خفيفة تختفي)" : L.tr("Shot marks on walls (small, fade out)"), \.roomDamage, id: "roomDamageToggle")
            if ArenaCore.occlusionSupported {
                toggle(ar ? "تغطية الأشخاص (أثقل)" : L.tr("People occlusion (heavier)"), \.occlusion, id: "occlusionToggle")
            }
            toggle(ar ? "مؤثرات سينمائية (حواف داكنة خفيفة)" : L.tr("Cinematic effects (soft dark edges)"), \.cinematic, id: "cinematicToggle")
        }
        group(ar ? "تشخيص" : L.tr("Diagnostics")) {
            toggle(ar ? "عدّاد الإطارات (FPS)" : L.tr("Show FPS meter"), \.showFPS, id: "fpsToggle")
            #if DEBUG
            // build 23: the testing-only hang watchdog is not shown in TestFlight / App Store builds
            toggle(ar ? "مراقب التعليق (للتجربة)" : L.tr("Hang watchdog (testing only)"), \.hangWatchdog, id: "watchdogToggle")
            #endif
        }
    }

    @ViewBuilder private var controls: some View {
        group(ar ? "التصويب" : L.tr("Aim")) {
            segmented(ar ? "مساعدة التصويب" : L.tr("Aim help"), \.aimAssist, id: "aimAssistPicker") {
                ForEach(AimAssistLevel.allCases) { Text($0.name).tag($0) }
            }
            note(ar ? "شكد اللعبة تسامحك لما تكون قريب من الهدف. «عادي» نفس اللعبة قبل. باللعب الجماعي وأونلاين دائماً «عادي» حتى يكون عادل." :
                    L.tr("How forgiving shots are near a target. Standard is the game as before. Party and online always use Standard so it stays fair."))
            toggle(ar ? "تثبيت التصويب (يخفف رجفة الإيد)" : L.tr("Steady aim (smooths hand shake)"), \.steadyAim, id: "steadyAimToggle")
            if s.steadyAim {
                slider(ar ? "قوة التثبيت" : L.tr("Steadiness"), \.steadyStrength, 0...1, id: "steadyStrength")
            }
            note(ar ? "بالواقع المعزز تصوّب بتحريك الجهاز، فالحساسية هي قوة التثبيت: أقوى = أنعم وأبطأ شوية." :
                    L.tr("In AR you aim by moving the device, so sensitivity here is the steadiness: stronger is smoother and slightly slower."))
            // build 23: Fire mode like COD Mobile (Simple = auto-fire on target, Advanced = manual)
            segmented(ar ? "طريقة الرمي" : L.tr("Fire mode"), \.fireMode, id: "fireModePicker") {
                ForEach(FireMode.allCases) { Text($0.name).tag($0) }
            }
            note(ar ? "«بسيط»: يرمي وحده لما علامة التصويب تكون على درون. «متقدّم»: إنت تضغط رمي. باللعب الجماعي وأونلاين دائماً يدوي." :
                    L.tr("Simple fires by itself while the crosshair is on a drone. Advanced: you press FIRE. Party and online are always manual."))
            toggle(ar ? "اضغط وثبّت للتنشين (بدل ضغطة)" : L.tr("Hold to aim (instead of tap)"), \.adsHold, id: "adsHoldToggle")
        }
        group(ar ? "النظر بالسحب (المعاينة بدون كاميرا)" : L.tr("Drag to look (preview without camera)")) {
            slider(ar ? "حساسية النظر" : L.tr("Look sensitivity"), \.lookSensitivity, 0.3...2, percent: false, id: "lookSens")
            slider(ar ? "حساسية التنشين" : L.tr("Aim (ADS) sensitivity"), \.adsSensitivity, 0.2...1.5, percent: false, id: "adsSens")
            toggle(ar ? "اعكس السحب العمودي" : L.tr("Invert vertical drag"), \.invertLook, id: "invertLookToggle")
            note(ar ? "بالواقع المعزز تصوّب بتحريك الجهاز نفسه (مثل الجايرو بببجي، دائماً شغّال). هذي للمعاينة بدون كاميرا وللسحب على زر الرمي." :
                    L.tr("In AR you aim by moving the device itself (like gyro aim, always on). These apply to the no-camera preview and to sliding on FIRE."))
        }
        group(ar ? "الأزرار" : L.tr("Buttons")) {
            toggle(ar ? "وضع اليد اليسرى (اعكس الأزرار)" : L.tr("Left-handed (swap the controls)"), \.lefty, id: "leftyToggle")
            toggle(ar ? "زر رمي ثاني على الجهة الثانية" : L.tr("Second fire button on the other side"), \.leftFire, id: "leftFireToggle")
            slider(ar ? "حجم زر الرمي" : L.tr("Fire button size"), \.fireScale, 0.7...1.4, id: "fireScale")
            // build 28: full layout editor — every button and bar can be moved, resized and faded
            actionRow(ar ? "محرّر الواجهة (حرّك وكبّر كل زر)" : L.tr("HUD layout editor (move and resize every button)"), symbol: "rectangle.3.group", id: "layoutEditor") { showLayout = true }
            actionRow(ar ? "رجّع ترتيب الأزرار الافتراضي" : L.tr("Reset button layout"), symbol: "arrow.uturn.backward", tint: Theme.amber, id: "layoutResetRow") {
                store.profile.settings.fireOffsetX = 0; store.profile.settings.fireOffsetY = 0; store.profile.settings.fireScale = 1
                store.profile.settings.leftFire = true
                store.profile.settings.hudLayout28 = [:]
                Haptics.shared.success()
            }
        }
        group(ar ? "السلاح بالإيد" : L.tr("Weapon in hand")) {
            slider(ar ? "حجم السلاح" : L.tr("Weapon size"), \.weaponSize, 0.6...ViewmodelFit.defaultSize, id: "weaponSize")
            slider(ar ? "بُعد السلاح (مجال الرؤية)" : L.tr("Weapon distance (FOV)"), \.weaponReach, 0.9...1.4, percent: false, id: "weaponReach")
            note(ar ? "صغّر الحجم أو زيد البُعد إذا السلاح يغطي الشاشة." : L.tr("Lower the size or raise the distance if the gear covers too much of the screen."))
        }
    }

    @ViewBuilder private var audio: some View {
        group(ar ? "مستوى الصوت" : L.tr("Volume")) {
            slider(ar ? "الصوت العام" : L.tr("Master volume"), \.masterVolume, 0...1, id: "masterVol")
            slider(ar ? "الموسيقى" : L.tr("Music"), \.musicVolume, 0...1, id: "musicVol")
            toggle(ar ? "موسيقى أثناء الجولة" : L.tr("Music during matches"), \.matchMusic, id: "matchMusicToggle")
            note(ar ? "مطفية افتراضياً: بالجولة تسمع المؤثرات بس. موسيقى القائمة أهدأ." : L.tr("Off by default: matches play sound effects only. Menu music is quieter."))
            slider(ar ? "المؤثرات والطلقات" : L.tr("Sound effects"), \.sfxVolume, 0...1, id: "sfxVol")
            slider(ar ? "الصوت والتنبيهات" : L.tr("Voice & call-outs"), \.voiceVolume, 0...1, id: "voiceVol")
            note(ar ? "التنبيهات: العد التنازلي، الموجات، الزعيم. صفر = مطفي." : L.tr("Call-outs: countdown, waves, boss. 0 = off."))
        }
        group(ar ? "الاهتزاز" : L.tr("Haptics")) {
            slider(ar ? "قوة الاهتزاز" : L.tr("Haptics strength"), \.hapticStrength, 0...1, id: "hapticStrength")
            note(ar ? "صفر يطفي الاهتزاز كله." : L.tr("0 turns all vibration off."))
        }
    }

    @ViewBuilder private var gameplay: some View {
        group(ar ? "علامة التصويب" : L.tr("Crosshair")) {
            // build 19: one clean column (style, colour, hit marker) beside a live preview of the real crosshair
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ar ? "الشكل" : L.tr("Style")).font(Theme.body(MenuMetrics.body, .heavy))
                    chips(CrosshairStyle.allCases.map { ($0.name, $0 == s.crosshair, "crossStyle_\($0.rawValue)") }) { i in
                        store.profile.settings.crosshair = CrosshairStyle.allCases[i]
                    }
                    .accessibilityIdentifier("crosshairPicker")
                    Text(ar ? "اللون" : L.tr("Colour")).font(Theme.body(MenuMetrics.body, .heavy))
                    HStack(spacing: 12) {
                        ForEach(CrosshairColors.all, id: \.self) { c in
                            Button { store.profile.settings.crosshairColor = c; Haptics.shared.tap() } label: {
                                Circle().fill(Color(hex: c)).frame(width: 24, height: 24)
                                    .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 1))
                                    .padding(3)
                                    .overlay(Circle().strokeBorder(s.crosshairColor == c ? Color.white : .clear, lineWidth: 2))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("crossColor_\(String(c, radix: 16))")
                        }
                    }
                    .padding(.vertical, 2)
                    Text(ar ? "علامة الإصابة" : L.tr("Hit marker")).font(Theme.body(MenuMetrics.body, .heavy))
                    chips(HitMarkerStyle.allCases.map { ($0.name, $0 == s.hitMarker, "hitMarker_\($0.rawValue)") }) { i in
                        store.profile.settings.hitMarker = HitMarkerStyle.allCases[i]
                    }
                    .accessibilityIdentifier("hitMarkerPicker")
                    slider(ar ? "حجم علامة التصويب" : L.tr("Crosshair size"), \.crosshairSize, 0.7...1.5, percent: false, id: "crosshairSize")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 4) {
                    ZStack {
                        ChamferRect33(cut: 3.6).fill(LinearGradient(colors: [Color(hex: 0x2A3A5C), Color(hex: 0x101828)], startPoint: .top, endPoint: .bottom))
                        Crosshair(locked: false, spread: 0, hitPulse: 0, hidden: false, style: s.crosshair, color: s.crosshairColor)
                            .scaleEffect(1.7)
                    }
                    .frame(width: 92, height: 92)
                    .overlay(ChamferRect33(cut: 3.6).strokeBorder(Color.white.opacity(0.15)))
                    .accessibilityIdentifier("crosshairPreview")
                    Text(ar ? "معاينة" : L.tr("Preview")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim)
                }
            }
        }
        group(ar ? "الواجهة أثناء اللعب" : L.tr("HUD")) {
            slider(ar ? "حجم الواجهة" : L.tr("HUD size"), \.hudScale, 0.75...1.25, id: "hudScale")
            slider(ar ? "شفافية الواجهة" : L.tr("HUD opacity"), \.hudOpacity, 0.4...1, id: "hudOpacity")
            toggle(ar ? "واجهة بسيطة (الافتراضي)" : L.tr("Minimal HUD (default)"), \.hudMinimal, id: "minimalHudToggle")
            note(ar ? "شريط صحة وشحنة رفيعين، حلقتين تنشين ورمي، وشارة نقاط صغيرة. طفّيها ترجع الواجهة المفصّلة." :
                    L.tr("Thin health and charge bars, two ring buttons (AIM, FIRE) and one small score chip. Turn off for the detailed HUD."))
            toggle(ar ? "اسم وصحة فوق كل عدو + أسهم للي برّا الشاشة" : L.tr("Name + health above enemies, arrows for off-screen ones"), \.enemyTags, id: "enemyTagsToggle")
            // build 28: in-match guidance
            toggle(ar ? "تنبيهات الاتجاه («وراك!»، «يمينك»، أسهم)" : L.tr("Direction callouts (\"Behind you!\", \"On your right\", arrows)"), \.callouts28, id: "callouts28Toggle")
            toggle(ar ? "صوت التنبيهات" : L.tr("Spoken callouts"), \.voiceCallouts28, id: "voiceCallouts28Toggle")
            toggle(ar ? "زر رمي ثاني فوق التنشين (الواجهة البسيطة)" : L.tr("Second FIRE above AIM (minimal HUD)"), \.minimalLeftFire, id: "minimalLeftFireToggle")
            toggle(ar ? "رادار صغير (الواجهة البسيطة)" : L.tr("Small radar (minimal HUD)"), \.minimalRadar, id: "minimalRadarToggle")
            toggle(ar ? "الرادار (الخريطة الصغيرة)" : L.tr("Minimap radar"), \.minimap, id: "minimapToggle")
            toggle(ar ? "أرقام الضرر (أبيض، أحمر = نقطة ضعف)" : L.tr("Damage numbers (white, red = weak point)"), \.damageNumbers, id: "damageNumbersToggle")
            toggle(ar ? "مقدمة اللعبة عند الفتح" : L.tr("Intro when the app opens"), \.intro, id: "introToggle")
        }
        group(ar ? "إضافات اختيارية (مطفية، أثقل على الجهاز)" : L.tr("Optional extras (off by default, heavier)")) {
            toggle(ar ? "الدرونات تتخبى ورا الأثاث الحقيقي (LiDAR)" : L.tr("Drones hide behind real furniture (LiDAR)"), \.roomCover, id: "roomCoverToggle")
            toggle(ar ? "شبح أفضل جولة (يلعب وياك)" : L.tr("Ghost of your best run"), \.ghost, id: "ghostToggle")
            Toggle(ar ? "أوامر صوتية عراقية: ريلود · بدّل · درع · وكف" : L.tr("Iraqi voice commands: reload · swap · shield · stop"), isOn: Binding(
                get: { store.profile.settings.voiceCommands },
                set: { on in
                    if !on { store.profile.settings.voiceCommands = false; return }
                    VoiceCommander.requestAccess { ok, why in
                        store.profile.settings.voiceCommands = ok
                        voiceNote = why
                    }
                }))
                .font(Theme.body(MenuMetrics.body, .heavy)).accessibilityIdentifier("voiceToggle")
            note(voiceNote ?? (ar ? "مسح الغرفة يشتغل بس إذا شغّلت الدرونات ورا الأثاث. الشبح ينحفظ على جهازك بس. الأوامر الصوتية على الجهاز نفسه بدون إنترنت وما نسجّل صوتك." :
                                L.tr("The room scan only runs for the furniture option. The ghost stays on this device. Voice commands run on this device, offline; your voice is never recorded.")))
        }
    }

    @ViewBuilder private var account: some View {
        group(ar ? "اللاعب" : L.tr("Player")) {
            HStack(spacing: 8) {
                TextField(L.t("settings.name"), text: $nameDraft, onCommit: commitName)
                    .font(Theme.body(15, .heavy))
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(ChamferRect33(cut: 3).fill(Color.black.opacity(0.3)))
                    .accessibilityIdentifier("nameField")
                    .onAppear { nameDraft = store.profile.name }
                    // build 18: a typed name is kept when you switch tab or close Settings without tapping Save
                    .onDisappear { if !nameDraft.isEmpty && nameDraft != store.profile.name { commitName() } }
                    .onChange(of: nameDraft) { _, v in if v.count > 16 { nameDraft = String(v.prefix(16)) } }
                Button(ar ? "حفظ" : L.tr("Save")) { commitName(); Haptics.shared.tap() }
                    .font(Theme.body(MenuMetrics.body, .heavy)).foregroundStyle(Theme.teal)
            }
            if nameRejected { note(ar ? "هالاسم ما ينفع. جرّب اسم ثاني." : L.tr("That name isn't allowed. Try another.")) }
            note(ar ? "اسمك المحلي يبين بالحفلات بنفس الغرفة. أونلاين يبين اسمك بـ Game Center." :
                    L.tr("Your local name shows in same-room parties. Online, your Game Center name is shown."))
            Text(ar ? "اللقب" : L.tr("Title")).font(Theme.body(MenuMetrics.body, .heavy))
            TitlePicker()
        }
        group("Game Center") {
            GameCenterRow()
            note(ar ? "Game Center للوحات الصدارة والإنجازات والساحة أونلاين. تقدر تلعب كضيف." :
                    L.tr("Game Center is for leaderboards, achievements and the online arena. You can also play as a guest."))
        }
        group(ar ? "الإشعارات" : L.tr("Notifications")) {
            Toggle(ar ? "ذكّرني لما تجهز هدية اليوم (8 مساءً)" : L.tr("Remind me when the daily gift is ready (8 pm)"), isOn: Binding(
                get: { store.profile.settings.dailyReminder },
                set: { on in
                    store.profile.settings.dailyReminder = on
                    DailyReminder26.apply(on: on) { granted in if !granted { store.profile.settings.dailyReminder = false } }
                }))
                .font(Theme.body(MenuMetrics.body, .heavy)).accessibilityIdentifier("dailyReminderToggle")
            note(ar ? "تذكير محلي من جهازك بس، مرة باليوم. ما يحتاج إنترنت وما ينرسل أي شي." : L.tr("A local reminder from this device, once a day. No internet, nothing is sent."))
        }
        group(ar ? "إحصائياتك" : L.tr("Your stats")) { CompactStats() }
        group(ar ? "الشارة والمشتريات" : L.tr("Badge & purchases")) {
            actionRow(L.t("home.badge"), symbol: "qrcode.viewfinder", id: "tileBadge") { showBadge = true }
            actionRow(shop.phase == .restoring ? (ar ? "جاري الاسترجاع…" : L.tr("Restoring…")) : (ar ? "استرجاع المشتريات" : L.tr("Restore Purchases")),
                      symbol: "arrow.clockwise.circle", id: "restorePurchases") { Task { await shop.restore() } }
                .disabled(shop.phase == .restoring)
            if let m = shop.message { note(m) }
            note(ar ? "المشتريات تتم عن طريق Apple. ما نجمع أي بيانات ولا عندنا سيرفر." : L.tr("Purchases are handled by Apple. We collect no data and run no server."))
        }
        group(ar ? "إعادة الضبط" : L.tr("Reset")) {
            // build 23: players blocked in party lobbies live only on this phone
            actionRow(ar ? "امسح قائمة اللاعبين المحظورين (\(BlockList.all.count))" : L.trf("Clear blocked players ({0})", "\(BlockList.all.count)"),
                      symbol: "hand.raised.slash", id: "clearBlocked") { BlockList.clear(); Haptics.shared.tap(); store.objectWillChange.send() }
            actionRow(ar ? "رجّع الإعدادات الافتراضية" : L.tr("Restore default settings"), symbol: "arrow.uturn.backward", tint: Theme.amber, id: "resetSettings") { confirmSettingsReset = true }
            actionRow(L.t("settings.reset"), symbol: "trash", tint: Color(hex: 0xFF5A5A), id: "resetProgress") { confirmReset = true }
            note(ar ? "كل وحدة تسألك قبل ما تصير." : L.tr("Each one asks you first."))
        }
        // build 24: name colour / title, tester mode (TestFlight only), delete account & data
        Build24AccountSection()
    }

    @ViewBuilder private var accessibility: some View {
        group(ar ? "الألوان" : L.tr("Colour")) {
            segmented(ar ? "وضع عمى الألوان" : L.tr("Colour-blind mode"), \.colorBlind, id: "colorBlindPicker") {
                ForEach(ColorBlindMode.allCases) { Text($0.name).tag($0) }
            }
            HStack(spacing: 8) {
                PillLabel(text: ar ? "هدف" : L.tr("Target"), color: Color(hex: s.colorBlind.lock))
                PillLabel(text: ar ? "خطر" : L.tr("Danger"), color: Color(hex: s.colorBlind.danger))
                PillLabel(text: ar ? "سليم" : L.tr("OK"), color: Color(hex: s.colorBlind.good))
            }
            note(ar ? "يغيّر ألوان القفل على الهدف، الضرر، والدرع حتى تبقى واضحة." : L.tr("Changes the target-lock, damage and shield colours so they stay distinct."))
        }
        group(ar ? "الحركة" : L.tr("Motion")) {
            toggle(ar ? "تقليل الحركة" : L.tr("Reduce motion"), \.reduceMotion, id: "reduceMotionToggle")
            note(systemReduceMotion
                 ? (ar ? "«تقليل الحركة» مشغّل بتطبيق الإعدادات، فهو شغّال باللعبة هم." : L.tr("Reduce Motion is on in the Settings app, so it's on in the game too."))
                 : (ar ? "بدون اهتزاز الشاشة، خلفية القائمة ثابتة، وهزّة السلاح من الانفجارات أخف." : L.tr("No screen shake, a still menu background and less gear kick from bursts.")))
        }
        group(ar ? "الصوت كنص" : L.tr("Captions")) {
            toggle(ar ? "ترجمة الأصوات المهمة" : L.tr("Sound captions"), \.captions, id: "captionsToggle")
            HStack(spacing: 6) {
                ForEach([SFX.Sound.hurt, .boss, .droneShot], id: \.self) { snd in
                    if let t = CaptionRule.text(for: snd, ar: ar) { CaptionChip(text: t) }
                }
            }
            .opacity(s.captions ? 1 : 0.45)
            note(ar ? "تطلع كتابة صغيرة تحت النص لما تنضرب، الزعيم يجي، أو طلقة جاية عليك. تفيد إذا الصوت مطفي." :
                    L.tr("Small text under the centre when you're hit, a boss comes or fire is incoming. Useful with the sound off."))
        }
        group(ar ? "الحجم والوضوح" : L.tr("Size & clarity")) {
            slider(ar ? "حجم الواجهة" : L.tr("HUD size"), \.hudScale, 0.75...1.25, id: "hudScaleA11y")
            slider(ar ? "شفافية الواجهة" : L.tr("HUD opacity"), \.hudOpacity, 0.4...1, id: "hudOpacityA11y")
            slider(ar ? "حجم زر الرمي" : L.tr("Fire button size"), \.fireScale, 0.7...1.4, id: "fireScaleA11y")
            toggle(ar ? "وضع اليد اليسرى" : L.tr("Left-handed"), \.lefty, id: "leftyToggleA11y")
        }
    }

    // MARK: build 26: language (16 languages, each in its own script; Arabic and Urdu read right to left)

    @ViewBuilder private var language: some View {
        group(ar ? "لغة اللعبة" : L.tr("Game language")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], spacing: 8) {
                ForEach(Lang.allCases, id: \.self) { l in
                    let on = store.profile.settings.lang == l
                    Button { store.setLang(l); Haptics.shared.tap() } label: {
                        // build 27: every language is translated and can be picked
                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: l.label).font(.system(size: 13, weight: .bold, design: .default)).foregroundStyle(.white)
                                    .lineLimit(1).minimumScaleFactor(0.9)
                                Text(verbatim: l.englishName).font(Theme.body(9.5, .semibold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.85)
                            }
                            .layoutPriority(1)
                            Spacer(minLength: 0)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 14, weight: .bold))
                                .foregroundStyle(on ? Theme.teal : .white.opacity(0.3))
                        }
                        .padding(.horizontal, 8).frame(height: 46)
                        .glass26(radius: 10, tint: Theme.teal, selected: on)
                        .environment(\.layoutDirection, l.isRTL ? .rightToLeft : .leftToRight)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lang_\(l.rawValue)")
                }
            }
            // build 28: the grid never flips or re-flows when a right-to-left language is picked (items stay put)
            .environment(\.layoutDirection, .leftToRight)
            .transaction { $0.animation = nil }
            note(ar ? "اللعبة متوفرة بـ16 لغة. الأسماء الخاصة (الأسلحة والأوضاع) تبقى مثل ما هي." :
                    L.tr("The game is available in 16 languages. Proper names of weapons and modes stay as designed."))
        }
    }

    @ViewBuilder private var help: some View {
        group(ar ? "المساعدة" : L.tr("Help")) {
            actionRow(ar ? "شلون تلعب" : L.tr("How to play"), symbol: "questionmark.circle.fill", tint: Theme.cyan, id: "howToButton") { showHowTo = true }
            actionRow(ar ? "عيد تدريب التنبيهات بالجولة الجاية" : L.tr("Replay the callout training next match"), symbol: "arrow.triangle.turn.up.right.circle.fill", tint: Theme.lime, id: "replayTraining28") {
                Training28.reset(); Haptics.shared.success()
            }
            ForEach(1...4, id: \.self) { i in
                Text(L.t("help.\(i)")).font(Theme.body(MenuMetrics.body, .medium)).fixedSize(horizontal: false, vertical: true)
            }
            if let u = Brand.supportURL { Link(L.t("settings.support"), destination: u).font(Theme.body(MenuMetrics.body, .heavy)) }
        }
        group(ar ? "السلامة" : L.tr("Safety")) {
            ForEach(1...5, id: \.self) { i in
                Label(L.t("safety.\(i)"), systemImage: "checkmark.shield").font(Theme.body(MenuMetrics.body, .medium))
            }
            Label(L.t("check.drive"), systemImage: "car.fill").font(Theme.body(MenuMetrics.body, .heavy)).foregroundStyle(Theme.amber)
            Text(L.t("settings.safety.age")).font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.amber)
        }
        group(ar ? "الخصوصية" : L.tr("Privacy")) {
            Text(L.t("settings.privacy.body")).font(Theme.body(MenuMetrics.body)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("privacyText")
            note(ar ? "آثار الطلقات: الجهاز يعرف الجدران والأرضية بس حتى يحط علامة صغيرة تختفي بعد ثواني. ما يتسجل أو يتحفظ أو ينرفع شي." :
                    L.tr("Shot marks: the device only finds walls and floors to place a small mark that fades in seconds. Nothing is recorded, saved or uploaded."))
            Label(L.t("settings.alerts.body"), systemImage: "bell.slash").font(Theme.body(MenuMetrics.caption, .medium)).foregroundStyle(Theme.dim)
            note(ar ? "Game Center تديره Apple: اسمك المستعار ونقاطك عند Apple، مو عندنا. المشتريات كلها عن طريق Apple." :
                    L.tr("Game Center is run by Apple: your alias and scores are held by Apple, not by us. All purchases go through Apple."))
            HStack(spacing: 16) {
                if let u = Brand.privacyURL { Link(ar ? "سياسة الخصوصية" : L.tr("Privacy Policy"), destination: u) }
                if let u = Brand.termsURL { Link(ar ? "شروط الاستخدام" : L.tr("Terms of Use"), destination: u) }
            }
            .font(Theme.body(MenuMetrics.body, .heavy))
        }
        group(ar ? "حول اللعبة · الحقوق والتراخيص" : L.tr("About · Credits & licenses")) {
            DisclosureGroup(isExpanded: $showLicenses) {
                if ar {
                    Text(Credits.arIntro).font(.system(size: 10.5)).foregroundStyle(Theme.dim)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                Text(Credits.text)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.dim)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("credits")
            } label: {
                Text(ar ? "التراخيص (Licenses)" : L.tr("Licenses")).font(Theme.body(MenuMetrics.body, .heavy)).foregroundStyle(.white)
            }
            .tint(Theme.gold)
            Text(L.f("settings.version", (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") + ")"))
                .font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.dim)
        }
    }

    private func qualityNote(_ q: QualityPreset) -> String {
        switch q {
        case .auto: return ar ? "تلقائي: أعلى جودة، وتنزل وحدها إذا الجهاز سخن أو ثقل." : L.tr("Auto: full quality that steps down by itself when the phone warms up or slows.")
        case .low: return ar ? "منخفض: أقل مؤثرات، بدون شبكة الغرفة. الأبرد." : L.tr("Low: fewest effects, no room mesh. Coolest.")
        case .medium: return ar ? "متوسط: مؤثرات أقل، شبكة الغرفة شغالة." : L.tr("Medium: fewer effects, room mesh on.")
        case .high: return ar ? "عالي: كل المؤثرات، بدون انعكاسات الغرفة." : L.tr("High: all effects, no room reflections.")
        case .ultra: return ar ? "فائق: كل شي شغال، ويه انعكاسات الغرفة على المعدن." : L.tr("Ultra: everything on, including room reflections on metal.")
        }
    }
}

/// Small stat grid for Settings › Account (the old big tiles took half the screen).
private struct CompactStats: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let s = store.profile.stats
        let ar = L.lang == .ar
        let items: [(String, String, Color)] = [
            (ar ? "الطلقات" : L.tr("Shots"), "\(s.beamsFired)", Theme.gold),
            (ar ? "الإصابات" : L.tr("Hits"), "\(s.hitsCounted)", Theme.teal),
            (L.t("stats.accuracy"), "\(s.accuracyPercent)%", Theme.cyan),
            (L.t("stats.matches"), "\(s.matches)", Theme.magenta),
            (L.t("stats.wins"), "\(s.wins)", Theme.amber),
            (L.t("stats.tags"), "\(s.tags)", Theme.cyan),
            (L.t("stats.drones"), "\(s.drones)", Theme.lime),
            (L.t("stats.bestWave"), "\(s.bestWave)", Theme.violet),
            (L.t("stats.bosses"), "\(s.bosses)", Theme.magenta),
            (L.t("home.practice"), "\(s.practiceBest)", Theme.lime),
        ]
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    Text(items[i].1).font(Theme.num(15)).foregroundStyle(items[i].2).lineLimit(1).minimumScaleFactor(0.6)
                    Text(items[i].0).font(Theme.body(9.5, .bold)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 7)
                .background(ChamferRect33(cut: 3).fill(Color.white.opacity(0.05)))
            }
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
                Text(L.lang == .ar ? "اسحب زر الرمي الأحمر لمكان إبهامك" : L.tr("Drag the red fire button to where your thumb rests"))
                    .font(Theme.body(15, .heavy))
                HStack(spacing: 12) {
                    Button(L.lang == .ar ? "رجّع الافتراضي" : L.tr("Reset")) {
                        store.profile.settings.fireOffsetX = 0; store.profile.settings.fireOffsetY = 0; store.profile.settings.fireScale = 1
                    }
                    .accessibilityIdentifier("layoutReset")
                    Button(L.lang == .ar ? "تم" : L.tr("Done")) { dismiss() }.buttonStyle(PlayButtonStyle(enabled: true))
                        .accessibilityIdentifier("layoutDone")
                }
                .font(Theme.body(14, .heavy))
                Spacer()
            }
            .padding(.top, 20)
            // build 24: the same layout the match uses (HUDLayout), so what you set here is what you get
            GeometryReader { g in
                let ins = UIEdgeInsetsLike(top: g.safeAreaInsets.top, left: g.safeAreaInsets.leading, bottom: g.safeAreaInsets.bottom, right: g.safeAreaInsets.trailing)
                let full = CGSize(width: g.size.width + ins.left + ins.right, height: g.size.height + ins.top + ins.bottom)
                let dir: Double = lefty ? -1 : 1
                let l = HUDLayout.make(screen: full, insets: ins, lefty: lefty, leftFire: s.leftFire, treasure: false,
                                       fireScale: s.fireScale, offsetX: s.fireOffsetX * dir, offsetY: s.fireOffsetY, hudScale: s.hudScale)
                let dx = -ins.left, dy = -ins.top
                ZStack {
                    ghost(l.aim, tint: Theme.cyan, symbol: "viewfinder").position(x: l.aim.midX + dx, y: l.aim.midY + dy)
                    ChamferRect33(cut: 3).strokeBorder(Theme.cyan.opacity(0.4)).frame(width: l.zoom.width, height: l.zoom.height - 10)
                        .position(x: l.zoom.midX + dx, y: l.zoom.midY + dy)
                    if let lf = l.fireLeft { ghost(lf, tint: Color(hex: 0xFF4A4A), symbol: "scope").position(x: lf.midX + dx, y: lf.midY + dy) }
                    ghost(l.reload, tint: Theme.amber, symbol: "arrow.triangle.2.circlepath").position(x: l.reload.midX + dx, y: l.reload.midY + dy)
                    ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.35)).frame(width: l.ammo.width, height: l.ammo.height)
                        .overlay(Text("30/30").font(Theme.num(18)).foregroundStyle(.white.opacity(0.5)))
                        .position(x: l.ammo.midX + dx, y: l.ammo.midY + dy)
                    ChamferRect33(cut: 3.6).fill(Color.black.opacity(0.35)).frame(width: l.switchRow.width, height: l.switchRow.height)
                        .position(x: l.switchRow.midX + dx, y: l.switchRow.midY + dy)
                    Rectangle().strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [6, 6]))
                        .frame(width: full.width * 0.5, height: full.height * 0.5)
                        .position(x: full.width / 2 + dx, y: full.height / 2 + dy)
                    fire(s, side: l.fireRight.width - 2, dir: dir)
                        .position(x: l.fireRight.midX + dx, y: l.fireRight.midY + dy)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func ghost(_ r: CGRect, tint: Color, symbol: String) -> some View {
        HUDRound(size: r.width, tint: tint) { Image(systemName: symbol).font(.system(size: r.width * 0.33, weight: .bold)) }.opacity(0.4)
    }

    private func fire(_ s: Settings, side: CGFloat, dir: Double) -> some View {
        HUDRound(size: side, tint: Color(hex: 0xFF4A4A), active: drag != .zero) {
            Image(systemName: "scope").font(.system(size: side * 0.36, weight: .bold))
        }
        .offset(x: drag.width, y: drag.height)
        .gesture(DragGesture().onChanged { v in drag = v.translation }.onEnded { v in
            // HUDLayout moves FIRE 44 pt per unit sideways and 50 pt up/down (and keeps it out of the middle)
            store.profile.settings.fireOffsetX = max(-1, min(1, s.fireOffsetX + Double(v.translation.width) / 44 * dir))
            store.profile.settings.fireOffsetY = max(-1, min(1, s.fireOffsetY + Double(v.translation.height) / 50))
            drag = .zero
            Haptics.shared.tap()
        })
        .accessibilityIdentifier("layoutFire")
    }
}

/// Licences for the third-party assets bundled in Babylon AR.
enum Credits {
    static let text = """
    Energy gear (all weapons), gadgets and their 3D shapes: original imaginative "Babylon sci-fi" designs made for Babylon AR (build 25). No real-world firearm is modelled or shown, and no third-party weapon art ships in the app.
    Weapon, recharge, gadget, impact and burst sounds: synthesized for Babylon AR (original, build 25). No recordings of real firearms are used.
    3D drones & boss: "Quad-Rotor Recon Drone", "Spherical Hover Sentry Drone" and "Bipedal Combat Mech" by tevy (tevy.dev) — CC0 1.0.
    First-person arms: "fps arms (rigged only)" by para (opengameart.org, made with MakeHuman) — CC0 1.0. Gloves and sleeves re-textured for Babylon AR with ambientCG materials (Leather027, Leather039, Fabric036) — CC0 1.0.
    Effects: "50 CC0 Sci-Fi SFX" and "100 CC0 SFX" by rubberduck; "Explosion" by TinyWorlds; "Chunky Explosion" by Joth — CC0.
    Music: menu theme (maqam Hijaz, oud-style and frame drum) original to Babylon AR; "Fast fight / battle music (looped)" by XCVG; "Let the Games Begin" by section31; "Boss Battle Music" by Juhani Junkala (SubspaceAudio) — CC0.
    Preview lighting for store images: Poly Haven HDRIs (polyhaven.com) — CC0.
    Mode key art (menu pictures): rendered for Babylon AR from the models above with an original renderer and backdrops; no stock images.
    Interface sounds (taps, waves, level-ups, beams): synthesized for Babylon AR, original.
    Interface, app icon, light effects, beacons, badges, gear add-ons, scorch marks, finish shaders, music and their sounds: original to Babylon AR.
    Fonts: Apple system fonts (SF Pro / SF Arabic), part of iOS. No maps, no map data, no third-party code or Swift packages are used.
    CC0 1.0 (creativecommons.org/publicdomain/zero/1.0): no attribution required; credited here with thanks.
    """
    /// Arabic note above the (English) licence list: licence names and titles stay in their original language.
    static let arIntro = "كل الملفات اللي مو من صنعنا مرخّصة للاستعمال التجاري: CC0 (ملك عام). كل العتاد والأدوات وأصوات الرمي من تصميمنا، وما اكو أي سلاح حقيقي باللعبة. ما نستعمل خرائط ولا مكتبات برمجية خارجية. أسماء الأعمال والرخص مكتوبة بلغتها الأصلية تحت."

}
