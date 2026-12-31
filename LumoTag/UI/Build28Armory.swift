import SwiftUI

// Build 28 Armory parts: the lit stage behind the 3D weapon, the upgrade track (each level adds a visible part on
// the weapon model: barrel + ring, power core, energy fins, crown + halo) and the Emotes section.

/// Spotlight from above in the weapon's rarity colour, a glowing floor disc and a slowly turning light ring.
struct ArmoryStage28: View {
    var tint: Color
    var accent: Color
    var body: some View {
        // build 33 Obsidian & Gold: a black stone niche lit from above in warm gold, a two-ring gold pedestal like the
        // owner's chosen mockup; static (b28 had a rarity-tinted cone and a dashed ring turning forever)
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let gold = Color(hex: Obsidian33.gold)
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.42, y: 0)); p.addLine(to: CGPoint(x: w * 0.58, y: 0))
                    p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.86)); p.addLine(to: CGPoint(x: w * 0.20, y: h * 0.86)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [gold.opacity(0.20), gold.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                .blur(radius: 10)
                RadialGradient(colors: [gold.opacity(0.12), .clear], center: .center, startRadius: 10, endRadius: max(40, min(w, h) * 0.6))
                // pedestal: dark stone top, two thin gold rings, a soft pool of light
                Ellipse().fill(RadialGradient(colors: [gold.opacity(0.30), gold.opacity(0.03), .clear], center: .center, startRadius: 2, endRadius: w * 0.3))
                    .frame(width: w * 0.66, height: h * 0.17).position(x: w / 2, y: h * 0.85)
                Ellipse().fill(LinearGradient(colors: [Color(hex: 0x1C1C20), Color(hex: 0x09090B)], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.46, height: h * 0.085).position(x: w / 2, y: h * 0.835)
                Ellipse().strokeBorder(gold.opacity(0.85), lineWidth: 1.2)
                    .frame(width: w * 0.46, height: h * 0.085).position(x: w / 2, y: h * 0.835)
                Ellipse().strokeBorder(gold.opacity(0.45), lineWidth: 1)
                    .frame(width: w * 0.60, height: h * 0.12).position(x: w / 2, y: h * 0.85)
                // a tiny rarity jewel on the front of the pedestal (the only other colour)
                Rectangle().fill(tint).frame(width: 5, height: 5).rotationEffect(.degrees(45)).position(x: w / 2, y: h * 0.835 + h * 0.0425)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Five steps; lit up to the weapon's level, each named for the part it adds to the model.
struct UpgradeTrack28: View {
    var level: Int
    var accent: Color
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { lv in
                let on = lv <= level
                VStack(spacing: 1) {
                    Text("Lv\(lv)").font(.system(size: 8, weight: .bold, design: .default))
                    Text(UpgradeLook28.label(level: lv)).font(.system(size: 7.5, weight: .bold, design: .default)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .foregroundStyle(on ? Color(hex: Obsidian33.goldHi) : Color.white.opacity(0.5))
                .frame(width: 58, height: 26)
                // build 33: lit steps = gold rim + faint gold wash (b28: filled with the weapon's accent colour)
                .background(ChamferRect33(cut: 4).fill(on ? Color(hex: Obsidian33.gold).opacity(0.16) : Color.black.opacity(0.4)))
                .overlay(ChamferRect33(cut: 4).strokeBorder(on ? Obsidian33.line : Obsidian33.lineFaint, lineWidth: 1))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityIdentifier("upgradeTrack")
    }
}

/// Emotes: unlock by level + Sparks, then put up to four on the in-match wheel. Tap Preview to see the move.
struct Armory28Emotes: View {
    @EnvironmentObject var store: ProfileStore
    @State private var spend: SpendRequest?
    @State private var preview: Emote28 = .twirl
    @State private var play = 0

    var body: some View {
        let ar = L.lang == .ar
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 6) {
                Text(ar ? "الحركة" : L.tr("PREVIEW")).font(Theme.body(10, .black)).foregroundStyle(Theme.cyan)
                EmotePreview28(emote: preview, key: play, model: store.blaster.gearKey)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ArmoryStage28(tint: Color(hex: 0xFFC13D), accent: Theme.cyan))
                Text(preview.name).font(Theme.title(16)).foregroundStyle(.white)
                Text((ar ? "على العجلة: " : L.tr("On the wheel: ")) + "\(store.profile.emoteSlots28.count)/\(Emote28.maxSlots)")
                    .font(Theme.body(10, .heavy)).foregroundStyle(Theme.dim)
            }
            .padding(10)
            .frame(width: CGFloat(Emote31.previewWidth))
            .background(MenuPanel())
            // build 31: the grid takes all the width beside the preview (build 28-30 shrank it to its ideal width,
            // so names, "Unlocks at level" and the buttons were squeezed to one letter per line on every iPhone)
            GeometryReader { g in
                let cols = Emote31.columns(width: Double(g.size.width))
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: cols), spacing: 8) {
                        ForEach(Emote28.allCases) { e in tile(e) }
                    }
                    .padding(.bottom, 8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .spendConfirm($spend, balance: store.profile.sparks)
        .accessibilityIdentifier("armoryEmotes")
    }

    private func tile(_ e: Emote28) -> some View {
        let ar = L.lang == .ar
        let owned = store.ownsEmote(e)
        let onWheel = store.profile.emoteSlots28.contains(e.rawValue)
        let locked = store.level < e.unlockLevel
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: e.symbol).font(.system(size: 18, weight: .bold)).foregroundStyle(owned ? Color(hex: 0xFFC13D) : Theme.dim)
                    .frame(width: 28)
                Text(e.name).font(Theme.body(12, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if onWheel { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.lime) }
            }
            HStack(spacing: 6) {
                Button { preview = e; play += 1; Haptics.shared.tap() } label: {
                    Label(ar ? "شوف" : L.tr("Preview"), systemImage: "play.fill").font(Theme.body(10, .heavy))
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 8).frame(height: 24).background(ChamferRect33(cut: 4).fill(Color.white.opacity(0.06)))
                        .overlay(ChamferRect33(cut: 4).strokeBorder(Obsidian33.lineFaint, lineWidth: 1))
                }
                .buttonStyle(.plain).foregroundStyle(.white)
                .accessibilityIdentifier("emotePreview_\(e.rawValue)")
                Spacer(minLength: 0)
                if owned {
                    Button { store.toggleEmoteSlot(e); Haptics.shared.tap() } label: {
                        Text(onWheel ? (ar ? "شيل" : L.tr("Remove")) : (ar ? "حط بالعجلة" : L.tr("Equip")))
                            .font(Theme.body(10, .heavy)).lineLimit(1).fixedSize().padding(.horizontal, 9).frame(height: 24)
                            .obsidianSelect33(!onWheel)   // build 33 (b28: lime capsule with black text)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("emoteEquip_\(e.rawValue)")
                } else if locked {
                    Label(L.f("common.locked", e.unlockLevel), systemImage: "lock.fill").font(Theme.body(9.5, .heavy)).foregroundStyle(Theme.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Button {
                        spend = SpendRequest(what: ar ? "حركة «\(e.name)»" : L.trf("Emote: {0}", e.name), cost: e.price) {
                            if store.buyEmote(e) { SFX.shared.play(.perk); Haptics.shared.success() } else { Haptics.shared.warning() }
                        }
                    } label: {
                        Text("✦\(e.price)").font(Theme.num(11)).lineLimit(1).fixedSize().padding(.horizontal, 9).frame(height: 24)
                            .background(ChamferRect33(cut: 4).strokeBorder(Theme.amber.opacity(0.8)))
                            .foregroundStyle(store.profile.sparks >= e.price ? Theme.amber : Theme.dim)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.profile.sparks < e.price)
                    .accessibilityIdentifier("emoteBuy_\(e.rawValue)")
                }
            }
        }
        .padding(9)
        // build 33: owned = stone with a faint gold wash, on the wheel = gold rim (b28: navy fill, lime rim)
        .background(ChamferRect33(cut: 3.6).fill(Obsidian33.tileFill))
        .background(ChamferRect33(cut: 3.6).fill(Color(hex: Obsidian33.gold).opacity(owned ? 0.08 : 0)))
        .overlay(ChamferRect33(cut: 3.6).strokeBorder(onWheel ? Obsidian33.line : Obsidian33.lineFaint, lineWidth: onWheel ? 1.2 : 1))
    }
}

/// 2D preview of an emote: the weapon picture moved by the same pose curve the 3D viewmodel uses.
struct EmotePreview28: View {
    var emote: Emote28
    var key: Int
    var model: String
    @State private var u: Double = 1
    @State private var timer: Timer?
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: u >= 1)) { _ in
            let p = emote.pose(Float(min(1, max(0, u))))
            WeaponThumb(model: model, height: 70)
                .rotationEffect(.radians(Double(p.roll)))
                .rotation3DEffect(.radians(Double(p.yaw)), axis: (x: 0, y: 1, z: 0))
                .offset(x: CGFloat(p.dx) * 900, y: CGFloat(-p.dy) * 900)
                .shadow(color: Color(hex: 0xFFC13D).opacity(Double(p.glow)), radius: 12 * CGFloat(p.glow))
        }
        .onChange(of: key) { _, _ in run() }
        .onAppear { if key > 0 { run() } }
        .onDisappear { timer?.invalidate(); timer = nil }
    }
    private func run() {
        // build 31: one preview timer at a time (each tap on Preview used to start another 30 Hz timer, and the old
        // ones kept writing the pose until their own end)
        timer?.invalidate()
        u = 0
        let start = Date()
        let length = max(0.1, emote.duration)
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { t in
            let v = Date().timeIntervalSince(start) / length
            DispatchQueue.main.async { u = min(1, v) }
            if v >= 1 { t.invalidate() }
        }
    }
}
