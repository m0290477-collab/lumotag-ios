import SwiftUI

struct SheetHeader: View {
    let title: String
    @Environment(\.dismiss) var dismiss
    var body: some View {
        HStack {
            Text(title).font(Theme.title(26)).foregroundStyle(.white)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 36, height: 36).background(Circle().fill(Color.white.opacity(0.1)))
            }
            .accessibilityIdentifier("closeSheet")
            .accessibilityLabel(L.t("common.close"))
        }
        .padding(.horizontal, 20).padding(.top, 20)
    }
}

// MARK: - Loadout

struct LoadoutView: View {
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L.t("home.loadout"))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(L.t("loadout.blasters")).font(Theme.title(18))
                        Spacer()
                        Label("\(store.profile.sparks)", systemImage: "sparkles").foregroundStyle(Theme.amber).font(Theme.body(14, .heavy))
                    }
                    ForEach(Blaster.all) { b in BlasterRow(blaster: b) }

                    Text(L.t("loadout.cores")).font(Theme.title(18)).padding(.top, 8)
                    ForEach(PowerCore.allCases) { c in
                        let unlocked = store.isUnlocked(c)
                        let on = store.profile.cores.contains(c)
                        Button { Haptics.shared.tap(); store.toggleCore(c) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: c.symbol).font(.title3).foregroundStyle(on ? Theme.lime : Theme.dim).frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).font(Theme.body(16, .heavy)).foregroundStyle(.white)
                                    Text(unlocked ? c.detail : L.f("common.locked", c.unlockLevel)).font(Theme.body(13, .medium)).foregroundStyle(Theme.dim)
                                }
                                Spacer()
                                Image(systemName: unlocked ? (on ? "checkmark.circle.fill" : "circle") : "lock.fill")
                                    .foregroundStyle(on ? Theme.lime : Theme.dim)
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(on ? 0.09 : 0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? Theme.lime.opacity(0.6) : .clear))
                        }
                        .buttonStyle(.plain)
                        .disabled(!unlocked)
                        .accessibilityIdentifier("core_\(c.rawValue)")
                    }

                    Text(L.t("loadout.colors")).font(Theme.title(18)).padding(.top, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
                        ForEach(BeamColor.all) { c in
                            let owned = store.profile.ownedColors.contains(c.id)
                            Button { store.selectColor(c.id); Haptics.shared.tap() } label: {
                                VStack(spacing: 4) {
                                    ZStack {
                                        Circle().fill(c.color.opacity(owned ? 1 : 0.25)).frame(width: 40, height: 40)
                                            .shadow(color: c.color, radius: store.profile.colorID == c.id ? 10 : 0)
                                        if !owned { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.white) }
                                        if store.profile.colorID == c.id { Circle().strokeBorder(.white, lineWidth: 3).frame(width: 48, height: 48) }
                                    }
                                    Text(c.name).font(Theme.body(10, .bold)).foregroundStyle(Theme.dim).lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(!owned)
                        }
                    }
                }
                .padding(20)
            }
        }
        .accessibilityIdentifier("loadoutScreen")
    }
}

struct BlasterRow: View {
    let blaster: Blaster
    @EnvironmentObject var store: ProfileStore

    var body: some View {
        let unlocked = store.isUnlocked(blaster)
        let equipped = store.profile.blasterID == blaster.id
        let tune = store.tune(blaster.id)
        let color = BeamColor.by(store.profile.colorID).color
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(color.opacity(unlocked ? 0.2 : 0.06))
                    Image(systemName: blaster.symbol).font(.title2.bold()).foregroundStyle(unlocked ? color : Theme.dim)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(blaster.name).font(Theme.body(17, .heavy)).foregroundStyle(.white)
                        if tune > 0 { PillLabel(text: L.f("loadout.tune", tune), color: Theme.amber) }
                    }
                    if !unlocked { Text(L.f("common.locked", blaster.unlockLevel)).font(Theme.body(12)).foregroundStyle(Theme.dim) }
                }
                Spacer()
                if unlocked {
                    Button(equipped ? L.t("common.equipped") : L.t("common.equip")) {
                        store.equip(blaster); Haptics.shared.tap(); SFX.shared.play(.tap)
                    }
                    .font(Theme.body(13, .heavy))
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(equipped ? Theme.lime : Color.white.opacity(0.1)))
                    .foregroundStyle(equipped ? .black : .white)
                    .accessibilityIdentifier("equip_\(blaster.id)")
                } else {
                    Image(systemName: "lock.fill").foregroundStyle(Theme.dim)
                }
            }
            StatLine(name: L.t("loadout.power"), value: Double(blaster.damage(tune: tune)) / 50, color: Theme.magenta)
            StatLine(name: L.t("loadout.rate"), value: min(1, 0.13 / blaster.interval * 0.9 + 0.1), color: Theme.cyan)
            StatLine(name: L.t("loadout.cool"), value: max(0.05, 1 - blaster.heat(tune: tune) / 40), color: Theme.lime)
            StatLine(name: L.t("loadout.assist"), value: Double(blaster.assist) / 1.7, color: Theme.violet)
            if unlocked {
                let cost = Blaster.tuneCost(next: tune + 1)
                Button {
                    if store.tuneUp(blaster) { SFX.shared.play(.perk); Haptics.shared.success() } else { Haptics.shared.warning() }
                } label: {
                    Text(tune >= 3 ? L.t("loadout.tune.max") : L.f("loadout.tune.cost", cost))
                        .font(Theme.body(13, .heavy)).frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(Capsule().strokeBorder(Theme.amber.opacity(0.7)))
                        .foregroundStyle(tune >= 3 || store.profile.sparks < cost ? Theme.dim : Theme.amber)
                }
                .disabled(tune >= 3 || store.profile.sparks < cost)
                .accessibilityIdentifier("tune_\(blaster.id)")
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(equipped ? 0.08 : 0.04)))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(equipped ? color.opacity(0.7) : .white.opacity(0.08)))
        .opacity(unlocked ? 1 : 0.6)
    }
}

struct StatLine: View {
    let name: String
    let value: Double
    let color: Color
    var body: some View {
        HStack(spacing: 10) {
            Text(name).font(Theme.body(12, .bold)).foregroundStyle(Theme.dim).frame(width: 96, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(color).frame(width: g.size.width * CGFloat(max(0.04, min(1, value))))
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - Rewards

struct RewardsView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var message: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L.t("home.rewards"))
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L.t("rewards.daily")).font(Theme.title(18))
                    let next = store.nextDayIndex()
                    let can = store.canClaim()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(0..<7, id: \.self) { i in
                            let r = Progression.daily[i]
                            let done = can ? i < next : i <= next
                            VStack(spacing: 4) {
                                Text(L.f("rewards.day", i + 1)).font(Theme.body(11, .heavy)).foregroundStyle(Theme.dim)
                                Image(systemName: r.cache > 0 ? "shippingbox.fill" : "sparkles")
                                    .font(.title3).foregroundStyle(r.cache > 0 ? Theme.magenta : Theme.amber)
                                Text("\(r.sparks)").font(Theme.body(13, .heavy))
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 14).fill(done ? Theme.lime.opacity(0.18) : (i == next && can ? Theme.amber.opacity(0.18) : Color.white.opacity(0.05))))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(i == next && can ? Theme.amber : .clear, lineWidth: 1.5))
                            .overlay(alignment: .topTrailing) { if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime).padding(4) } }
                        }
                    }
                    Button(can ? L.t("rewards.claim") : L.t("rewards.claimed")) {
                        if let r = store.claimDaily() {
                            SFX.shared.play(.cache); Haptics.shared.success()
                            message = L.f("rewards.got.sparks", r.sparks) + " · " + L.f("rewards.got.xp", r.xp)
                        }
                    }
                    .buttonStyle(NeonButtonStyle(color: can ? Theme.amber : .gray, filled: can))
                    .disabled(!can)
                    .accessibilityIdentifier("claimDaily")

                    Divider().overlay(Color.white.opacity(0.15)).padding(.vertical, 6)
                    HStack {
                        Image(systemName: "shippingbox.fill").foregroundStyle(Theme.magenta)
                        Text(L.f("rewards.caches", store.profile.caches)).font(Theme.title(18))
                    }
                    Text(L.t("rewards.odds")).font(Theme.body(12, .medium)).foregroundStyle(Theme.dim)
                    Button(L.t("rewards.open")) {
                        if let r = store.openCache() {
                            SFX.shared.play(.cache); Haptics.shared.success()
                            switch r {
                            case .sparks(let s): message = L.f("rewards.got.sparks", s)
                            case .color(let c): message = L.f("rewards.got.color", BeamColor.by(c).name)
                            case .xp(let x): message = L.f("rewards.got.xp", x)
                            }
                        }
                    }
                    .buttonStyle(NeonButtonStyle(color: Theme.magenta, filled: store.profile.caches > 0))
                    .disabled(store.profile.caches == 0)
                    .accessibilityIdentifier("openCache")

                    if let message {
                        Text(message).font(Theme.body(16, .heavy)).foregroundStyle(Theme.lime)
                            .frame(maxWidth: .infinity).padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.lime.opacity(0.1)))
                            .accessibilityIdentifier("rewardMessage")
                    }

                    Text(L.t("rewards.achievements")).font(Theme.title(18)).padding(.top, 8)
                    ForEach(Achievement.all) { a in
                        let got = store.profile.achievements.contains(a.id)
                        HStack(spacing: 12) {
                            Image(systemName: a.symbol).foregroundStyle(got ? Theme.amber : Theme.dim).frame(width: 28)
                            Text(a.name).font(Theme.body(15, .bold)).foregroundStyle(got ? .white : Theme.dim)
                            Spacer()
                            Image(systemName: got ? "checkmark.seal.fill" : "lock").foregroundStyle(got ? Theme.lime : Theme.dim)
                        }
                        .padding(.vertical, 6)
                    }
                    Text(L.t("rewards.free")).font(Theme.body(12)).foregroundStyle(Theme.dim).padding(.top, 6)
                }
                .padding(20)
            }
        }
        .accessibilityIdentifier("rewardsScreen")
    }
}

// MARK: - Badge

struct BadgeView: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let img = BadgeMaker.image(playerID: store.profile.playerID, name: store.profile.name, color: BeamColor.by(store.profile.colorID).ui)
        VStack(spacing: 0) {
            SheetHeader(title: L.t("badge.title"))
            ScrollView {
                VStack(spacing: 18) {
                    Image(uiImage: img).resizable().interpolation(.none).scaledToFit()
                        .frame(maxWidth: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: BeamColor.by(store.profile.colorID).color.opacity(0.6), radius: 20)
                        .accessibilityIdentifier("badgeImage")
                    Text(L.t("badge.body")).font(Theme.body(15, .medium)).foregroundStyle(.white).multilineTextAlignment(.center)
                    ShareLink(item: Image(uiImage: img), preview: SharePreview(L.t("badge.title"), image: Image(uiImage: img))) {
                        Label(L.t("badge.share"), systemImage: "printer.fill")
                    }
                    .buttonStyle(NeonButtonStyle(color: Theme.magenta))
                }
                .padding(20)
            }
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var store: ProfileStore
    @State private var confirmReset = false
    @State private var showSafety = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: L.t("home.settings"))
            Form {
                Section(L.t("settings.lang")) {
                    Picker(L.t("settings.lang"), selection: Binding(get: { store.profile.settings.lang }, set: { store.setLang($0) })) {
                        ForEach(Lang.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("langPicker")
                }
                Section(L.t("settings.name")) {
                    TextField(L.t("settings.name"), text: Binding(get: { store.profile.name }, set: { store.profile.name = String($0.prefix(16)) }))
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("nameField")
                }
                Section {
                    Toggle(L.t("settings.sound"), isOn: Binding(get: { store.profile.settings.sound }, set: { store.profile.settings.sound = $0 }))
                    Toggle(L.t("settings.haptics"), isOn: Binding(get: { store.profile.settings.haptics }, set: { store.profile.settings.haptics = $0 }))
                    Toggle(L.t("settings.lefty"), isOn: Binding(get: { store.profile.settings.lefty }, set: { store.profile.settings.lefty = $0 }))
                }
                Section(L.t("settings.privacy")) {
                    Text(L.t("settings.privacy.body")).font(Theme.body(14, .regular))
                        .accessibilityIdentifier("privacyText")
                    Button(L.t("settings.safety")) { showSafety = true }
                    Link(L.t("settings.support"), destination: URL(string: "https://irqus.com/lumotag/")!)
                }
                Section {
                    Text(L.t("settings.credits")).font(Theme.body(13, .regular)).foregroundStyle(Theme.dim)
                    Text(L.f("settings.version", (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") + ")"))
                        .font(Theme.body(13, .regular)).foregroundStyle(Theme.dim)
                    Button(L.t("settings.reset"), role: .destructive) { confirmReset = true }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .confirmationDialog(L.t("settings.reset"), isPresented: $confirmReset) {
            Button(L.t("settings.reset"), role: .destructive) { store.reset() }
        }
        .sheet(isPresented: $showSafety) {
            ZStack { Theme.bg.ignoresSafeArea(); SafetyView(isGate: false) {} }
                .environmentObject(store)
                .environment(\.layoutDirection, store.profile.settings.lang.isRTL ? .rightToLeft : .leftToRight)
        }
        .accessibilityIdentifier("settingsScreen")
    }
}

// MARK: - Stats

struct StatsView: View {
    @EnvironmentObject var store: ProfileStore
    var body: some View {
        let s = store.profile.stats
        let acc = s.beamsFired == 0 ? 0 : Int(Double(s.beamsLanded) / Double(s.beamsFired) * 100)
        VStack(spacing: 0) {
            SheetHeader(title: L.t("home.stats"))
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    StatTile(title: L.t("stats.matches"), value: "\(s.matches)", color: Theme.magenta)
                    StatTile(title: L.t("stats.wins"), value: "\(s.wins)", color: Theme.amber)
                    StatTile(title: L.t("stats.tags"), value: "\(s.tags)", color: Theme.cyan)
                    StatTile(title: L.t("stats.drones"), value: "\(s.drones)", color: Theme.lime)
                    StatTile(title: L.t("stats.bestWave"), value: "\(s.bestWave)", color: Theme.violet)
                    StatTile(title: L.t("stats.bosses"), value: "\(s.bosses)", color: Theme.magenta)
                    StatTile(title: L.t("stats.accuracy"), value: "\(acc)%", color: Theme.cyan)
                    StatTile(title: L.t("home.practice"), value: "\(s.practiceBest)", color: Theme.lime)
                }
                .padding(20)
            }
        }
        .accessibilityIdentifier("statsScreen")
    }
}

struct StatTile: View {
    let title: String, value: String, color: Color
    var body: some View {
        VStack(spacing: 6) {
            Text(value).font(Theme.title(30)).foregroundStyle(color)
            Text(title).font(Theme.body(12, .bold)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.05)))
    }
}
