import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gc = GameCenter.shared
    @ObservedObject private var q = Quality.shared

    var body: some View {
        let s = store.profile.settings
        NavigationStack {
            List {
                Section(T("Language", "اللغة")) {
                    Picker(T("Language", "اللغة"), selection: Binding(get: { s.lang }, set: { v in change { $0.lang = v } })) {
                        Text(T("System", "النظام")).tag(Lang.system)
                        Text("English").tag(Lang.en)
                        Text("العربية").tag(Lang.ar)
                    }
                    .pickerStyle(.segmented)
                }
                Section(T("Sound & feel", "الصوت والإحساس")) {
                    Toggle(T("Sound effects", "المؤثرات"), isOn: Binding(get: { s.sound }, set: { v in change { $0.sound = v } }))
                    Toggle(T("Music", "الموسيقى"), isOn: Binding(get: { s.music }, set: { v in change { $0.music = v } }))
                    Toggle(T("Vibration", "الاهتزاز"), isOn: Binding(get: { s.haptics }, set: { v in change { $0.haptics = v } }))
                }
                Section {
                    Toggle(T("Battery saver", "توفير البطارية"), isOn: Binding(get: { s.batterySaver }, set: { v in change { $0.batterySaver = v } }))
                    HStack {
                        Text(T("Quality now", "الجودة هسه"))
                        Spacer()
                        Text(tierName(q.tier)).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text(T("Quality drops by itself when the phone gets warm or Low Power Mode is on.", "الجودة تنزل وحدها إذا الجهاز سخن أو وضع الطاقة المنخفضة شغّال."))
                }
                Section(T("Account", "الحساب")) {
                    HStack {
                        Text("Game Center")
                        Spacer()
                        Text(gc.isSignedIn ? gc.alias : T("Not signed in", "مو مسجّل")).foregroundStyle(.secondary)
                    }
                    if !gc.isSignedIn {
                        Button(T("Sign in to Game Center", "سجّل بـ Game Center")) {
                            GameCenter.shared.onSignedIn = {
                                store.update { $0.signIn = .gameCenter; $0.name = GameCenter.shared.alias }
                                Task { await GameCenter.shared.syncBests(store) }
                            }
                            GameCenter.shared.signIn(interactive: true)
                        }
                    }
                    Button(T("Restore purchases", "استرجاع المشتريات")) { Task { await Shop.shared.restore() } }
                }
                Section(T("About", "حول")) {
                    Link(T("Privacy Policy", "سياسة الخصوصية"), destination: URL(string: "https://irqus.com/lumotag/privacy/")!)
                    Link(T("Terms of Use", "شروط الاستخدام"), destination: URL(string: "https://irqus.com/lumotag/terms/")!)
                    Text(T("Play in a clear space and stay aware of your surroundings.", "العب بمكان فاضي وانتبه للي حولك.")).font(.footnote).foregroundStyle(.secondary)
                }
                #if TESTFLIGHT_TOOLS
                Section(T("Tester tools (TestFlight only)", "أدوات الاختبار (TestFlight فقط)")) {
                    Button("+5,000 Sparks") { store.update { $0.sparks += 5_000 } }
                    Button(T("Reset daily spin", "صفّر العجلة")) { store.update { $0.lastSpinDay = nil } }
                    Button(T("Unlock all weapons", "افتح كل الأسلحة")) { store.update { $0.ownedWeapons = Catalog.weapons.map(\.id) } }
                    Button(T("Reset progress", "صفّر التقدم"), role: .destructive) {
                        store.update { p in let keep = p.settings; let sign = p.signIn; p = Profile(); p.settings = keep; p.signIn = sign }
                    }
                }
                #endif
            }
            .scrollContentBackground(.hidden)
            .background(Color(hex: 0x0D1114))
            .navigationTitle(T("Settings", "الإعدادات"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(T("Done", "تم")) { dismiss() } }
            }
        }
        .environment(\.layoutDirection, L.layout)
        .tint(Theme.amber)
        .preferredColorScheme(.dark)
    }

    private func change(_ edit: (inout GameSettings) -> Void) {
        store.update { edit(&$0.settings) }
        Boot.apply(store.profile.settings)
    }

    private func tierName(_ t: QualityTier) -> String {
        switch t {
        case .high: return T("High", "عالية")
        case .balanced: return T("Balanced", "متوازنة")
        case .saver: return T("Saver", "توفير")
        }
    }
}
