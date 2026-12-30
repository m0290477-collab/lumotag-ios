import SwiftUI

// Build 17: compact menu pieces (same build-8 colours), sound captions, and real finish previews.

// MARK: - Sound captions

struct CaptionChip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.body(12, .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.62)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.25)))
    }
}

/// In-match caption line (only when Settings › Accessibility › Sound captions is on). Sits under the crosshair,
/// away from the controls.
struct CaptionsLayer: View {
    @ObservedObject private var c = Captions.shared
    var body: some View {
        VStack {
            Spacer()
            if Captions.enabled, let l = c.line {
                CaptionChip(text: l.text)
                    .id(l.id)
                    .transition(.opacity)
                    .accessibilityIdentifier("captionLine")
            }
            Spacer().frame(height: 74)
        }
        .animation(.easeOut(duration: 0.15), value: c.line)
        .allowsHitTesting(false)
    }
}

// MARK: - Finish previews (Store › Finishes, Armory)

/// The weapon's silhouette filled with the finish's own pattern and colours, with the gun's shading on top, so
/// every finish looks different even as a small card (the old cards only tinted the picture).
struct FinishThumb: View {
    let model: String
    let skin: WeaponSkin
    var height: CGFloat
    var body: some View {
        if skin.pattern == .solid && skin.tint == nil {
            WeaponThumb(model: model, height: height)
        } else {
            WeaponThumb(model: model, height: height)
                .hidden()
                .overlay(SkinSwatch(skin: skin).clipShape(Rectangle()).mask(WeaponThumb(model: model, height: height)))
                .overlay(WeaponThumb(model: model, height: height).grayscale(1).blendMode(.softLight).opacity(0.95))
                .overlay(WeaponThumb(model: model, height: height).grayscale(1).blendMode(.overlay).opacity(0.35))
                .shadow(color: skin.glow.map { Color(hex: $0).opacity(0.75) } ?? .clear, radius: skin.glow == nil ? 0 : 6)
        }
    }
}

/// Store › Finishes: a grid of finish cards on the left (each a real pattern preview on your weapon) and a big
/// 3D preview of the selected one on the right, with one clear action (Equip / Buy / Level N / Babylon Shop).
struct FinishesPanel: View {
    @EnvironmentObject var store: ProfileStore
    @ObservedObject private var thermal = ThermalWatch.shared
    var openShop: () -> Void
    var message: (String) -> Void
    @State private var selected: String = ""

    private var weapon: Blaster { store.blaster }
    private var current: WeaponSkin {
        WeaponSkin.all.first { $0.id == selected } ?? store.skin(for: weapon)
    }

    var body: some View {
        let ar = L.lang == .ar
        HStack(alignment: .top, spacing: 10) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(ar ? "على سلاحك: \(weapon.name)" : L.trf("On your {0}", "\(weapon.name)")).font(Theme.body(MenuMetrics.caption, .heavy)).foregroundStyle(Theme.dim)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(WeaponSkin.all) { sk in card(sk) }
                    }
                }
            }
            preview
                .frame(width: 236)
        }
        .onAppear { if selected.isEmpty { selected = store.skin(for: weapon).id } }
    }

    private func state(_ sk: WeaponSkin) -> FinishState {
        FinishState.of(sk, owned: store.ownsSkin(sk), equipped: store.skin(for: weapon).id == sk.id, level: store.level)
    }

    private func card(_ sk: WeaponSkin) -> some View {
        let st = state(sk)
        let on = current.id == sk.id
        return Button { selected = sk.id; Haptics.shared.tap() } label: {
            VStack(spacing: 4) {
                FinishThumb(model: weapon.gearKey, skin: sk, height: 34)
                    .frame(height: 40)
                Text(sk.name).font(Theme.body(10.5, .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                stateLabel(st).font(Theme.body(9.5, .heavy)).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6).padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 10).fill(on ? Theme.teal.opacity(0.18) : Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Theme.teal : (sk.isPremium ? Theme.gold.opacity(0.5) : Color.white.opacity(0.08)), lineWidth: on ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("finish_\(sk.id)")
    }

    @ViewBuilder private func stateLabel(_ st: FinishState) -> some View {
        let ar = L.lang == .ar
        switch st {
        case .equipped: Label(L.t("common.equipped"), systemImage: "checkmark").foregroundStyle(Theme.teal)
        case .owned: Text(ar ? "عندك" : L.tr("Owned")).foregroundStyle(.white.opacity(0.8))
        case .buy(let p): Text("✦ \(p)").foregroundStyle(store.profile.sparks >= p ? Theme.amber : Theme.dim)
        case .locked(let l): Label(L.f("home.level", l), systemImage: "lock.fill").foregroundStyle(Theme.dim)
        case .shop: Label(ar ? "متجر بابل" : L.tr("Babylon Shop"), systemImage: "bag.fill").foregroundStyle(Theme.gold)
        }
    }

    private var preview: some View {
        let ar = L.lang == .ar
        let sk = current
        let st = state(sk)
        return VStack(alignment: .leading, spacing: 6) {
            WeaponShowcase(blaster: weapon, skin: sk, pauseInMatch: true, paused: thermal.warm)
                .frame(height: 140)
                .frame(maxWidth: .infinity)
                .clipped()
            HStack(spacing: 6) {
                Text(sk.name.uppercased()).font(Theme.display(MenuMetrics.heading)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                if sk.isPremium { Image(systemName: "crown.fill").font(.system(size: 10)).foregroundStyle(Theme.gold) }
            }
            Text(sk.look).font(Theme.body(MenuMetrics.caption)).foregroundStyle(Theme.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                let cols: [UInt32] = [sk.tint ?? 0x3A3D45, sk.colorB, sk.colorC]
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(Color(hex: cols[i])).frame(width: 18, height: 9)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.3)))
                }
                Spacer()
                if sk.metallic > 0.5 { Text(ar ? "معدني" : L.tr("Metallic")).font(Theme.body(9, .heavy)).foregroundStyle(Theme.dim) }
            }
            Spacer(minLength: 0)
            action(sk, st)
        }
        .padding(10)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.teal.opacity(0.35)))
    }

    private func action(_ sk: WeaponSkin, _ st: FinishState) -> some View {
        let ar = L.lang == .ar
        let title: String
        var enabled = true
        var tint = Theme.teal
        switch st {
        case .equipped: title = L.t("common.equipped"); enabled = false
        case .owned: title = L.t("common.equip")
        case .buy(let p): title = (ar ? "اشتري " : L.tr("Buy ")) + "✦ \(p)"; tint = Theme.amber; enabled = store.profile.sparks >= p
        case .locked(let l): title = L.f("common.locked", l); enabled = false
        case .shop: title = ar ? "بمتجر بابل" : L.tr("In the Babylon Shop"); tint = Theme.gold
        }
        return Button {
            switch st {
            case .owned: store.applySkin(sk, to: weapon); Haptics.shared.tap(); SFX.shared.play(.tap)
            case .buy:
                if store.buySkin(sk) { store.applySkin(sk, to: weapon); SFX.shared.play(.cache); Haptics.shared.success(); message(L.f("store.got", sk.name)) }
                else { Haptics.shared.warning() }
            case .shop: openShop()
            default: break
            }
        } label: {
            Text(title).font(Theme.body(MenuMetrics.body, .heavy))
                .frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9).fill(enabled ? tint.opacity(0.28) : Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(enabled ? tint : .clear))
                .foregroundStyle(enabled ? .white : Theme.dim)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier("finishAction")
    }
}

// MARK: - Home top bar chips

struct TopChip: View {
    let symbol: String
    let text: String
    var tint: Color = .white
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(text).font(Theme.num(MenuMetrics.body)).lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16)))
        .environment(\.layoutDirection, .leftToRight)
    }
}
