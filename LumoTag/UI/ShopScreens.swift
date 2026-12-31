import SwiftUI

// MARK: - D6 Armory: see Armory38.swift (build 38: weapons stand + inventory).

struct PriceButton: View {
    let title: String
    let price: Int
    let afford: Bool
    let action: () -> Void
    var body: some View {
        Button(action: { Haptics.shared.ui(); action() }) {
            HStack(spacing: 8) {
                Text(title).font(Theme.title(24))
                CrystalIcon(size: 22)
                Text(price.grouped).font(Theme.number(20))
            }
            .foregroundStyle(afford ? .white : Theme.dim)
            .frame(minWidth: 228, minHeight: 56)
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
                        Text(sparks.grouped).font(.system(size: w * 0.15, weight: .heavy).width(.condensed)).foregroundStyle(Theme.amberHot)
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
                if best {
                    Text(T("BEST", "الأفضل")).font(Theme.label(13, .heavy)).foregroundStyle(.black)
                        .padding(.horizontal, 18).padding(.vertical, 3)
                        .background(Rectangle().fill(LinearGradient(colors: [Theme.amberHot, Theme.amber], startPoint: .top, endPoint: .bottom)))
                        .rotationEffect(.degrees(-45))
                        .offset(x: -14, y: 14)
                }
            }
            Button(action: { Haptics.shared.ui(); buy() }) {
                Group {
                    if busy { ProgressView().tint(.white) } else { Text(price).font(Theme.number(20)).foregroundStyle(.white) }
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
