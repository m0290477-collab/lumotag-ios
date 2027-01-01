import SwiftUI

// MARK: - D6 Armory: see Armory38.swift (build 38: weapons stand + inventory).

struct PriceButton: View {
    let title: String
    let price: Int
    let afford: Bool
    /// Build 41: narrow screens (iPhone SE, 16e store columns) pass a smaller width / the compact size.
    var minWidth: CGFloat = 228
    var compact = false
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: compact ? 5 : 8) {
                Text(title).font(Theme.title(compact ? 19 : 24)).lineLimit(1).minimumScaleFactor(0.6)
                CrystalIcon(size: compact ? 17 : 22)
                Text(price >= 100_000 ? price.compact : price.grouped).font(Theme.number(compact ? 16 : 20)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(afford ? .white : Theme.dim)
            .padding(.horizontal, compact ? 12 : 0)
            .frame(minWidth: minWidth, minHeight: compact ? 48 : 56)
            .background(Hex(cut: 12).fill(LinearGradient(colors: afford ? [Color(hex: 0xF2A23A), Color(hex: 0xB85E12)] : [Color(hex: 0x3A3F44), Color(hex: 0x24282C)], startPoint: .top, endPoint: .bottom)))
            .overlay(Hex(cut: 12).stroke(afford ? Theme.amberHot : Theme.dim.opacity(0.4), lineWidth: 2))
            .environment(\.layoutDirection, .leftToRight)
        }
        .buttonStyle(PressScale())
    }
}

struct StatBar: View {
    let label: String
    let value: Int
    let tint: Color
    @State private var shown: Double = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label).font(Theme.label(17, .medium)).foregroundStyle(Theme.text)
                Spacer()
                Text("\(value)").font(Theme.number(17)).foregroundStyle(Theme.amberHot)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.12))
                    HStack(spacing: 2) {
                        ForEach(0..<10, id: \.self) { i in
                            Rectangle().fill(Double(i) < shown / 10 ? tint : Color.clear).frame(width: (g.size.width - 18) / 10)
                        }
                    }
                }
            }
            .frame(height: 9)
            .environment(\.layoutDirection, .leftToRight)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { shown = Double(value) } }
        .onChange(of: value) { _, v in withAnimation(.easeOut(duration: 0.4)) { shown = Double(v) } }
    }
}

struct SkinCell: View {
    let weapon: String
    let skin: Skin
    let owned: Bool
    let selected: Bool
    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.05))
            Art.image(Art.thumb(weapon, skin.id)).resizable().scaledToFit().padding(6)
                .opacity(owned ? 1 : 0.75)
            if !owned {
                HStack(spacing: 3) {
                    Image(systemName: "lock.fill").font(.system(size: 9))
                    CrystalIcon(size: 12)
                    Text(skin.price.grouped).font(Theme.label(10, .bold))
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.6)))
                .padding(4)
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .frame(width: 96, height: 76)
        .overlay(Rectangle().stroke(selected ? Theme.amberHot : Theme.steel.opacity(0.25), lineWidth: selected ? 2.5 : 1))
        .shadow(color: selected ? Theme.amber.opacity(0.6) : .clear, radius: 8)
        .accessibilityIdentifier("skin." + skin.id)
    }
}

// MARK: - D7 Store: see Store37.swift (build 37: 11 tabs). The Sparks pack card stays here.

struct PackCard: View {
    let id: String
    let sparks: Int
    let price: String
    let best: Bool
    let busy: Bool
    let height: CGFloat
    let buy: () -> Void
    var body: some View {
        let w = height * 0.66
        VStack(spacing: 14) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    HStack(spacing: 5) {
                        Text(sparks.grouped).font(.system(size: w * 0.15, weight: .heavy).width(.condensed)).foregroundStyle(Theme.amberHot).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(.top, 12)
                    Art.image(SparkPacks.art(id)).resizable().scaledToFit()
                        .padding(.horizontal, 10)
                        .saturation(1.1)
                        .shadow(color: Theme.amber.opacity(best ? 0.6 : 0.3), radius: best ? 18 : 8)
                }
                .frame(width: w, height: height * 0.78)
                .background(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true).fill(Color(hex: 0x14181C, alpha: 0.92)))
                .overlay(Plate(cut: 14, cutTopLeading: true, cutBottomTrailing: true, cutTopTrailing: true, cutBottomLeading: true)
                    .stroke(best ? Theme.amberHot : Theme.steel.opacity(0.55), lineWidth: best ? 3 : 2))
                .shadow(color: best ? Theme.amber.opacity(0.55) : .clear, radius: 16)
            }
            // build 40 (owner IMG_0348: the BEST ribbon covered the amount): a small tag under the crystals
            .overlay(alignment: .bottom) {
                if best {
                    Text(T("BEST", "الأفضل")).font(Theme.label(10, .heavy)).foregroundStyle(.black).lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).padding(.vertical, 2)
                        .background(Capsule().fill(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom)))
                        .offset(y: 7)
                }
            }
            Button(action: { Haptics.shared.ui(); buy() }) {
                Group {
                    // build 40 (owner IMG_0348: "$14...."): the whole price always shows
                    if busy { ProgressView().tint(.white) } else { Text(price).font(Theme.number(17)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 3) }
                }
                .frame(width: w * 0.92, height: 42)
                .background(Hex(cut: 10).fill(LinearGradient(colors: [Color(hex: 0xC97A28), Color(hex: 0x7A3E0E)], startPoint: .top, endPoint: .bottom)))
                .overlay(Hex(cut: 10).stroke(Theme.amberHot, lineWidth: 1.5))
            }
            .buttonStyle(PressScale())
            .accessibilityIdentifier("pack." + id)
        }
    }
}
