import SwiftUI

/// Build 25: before a Prism cache opens, the player sees what can come out and the odds (the terms promise this).
private struct CacheOddsModifier: ViewModifier {
    @Binding var isPresented: Bool
    let missingColors: Int
    let onOpen: () -> Void
    func body(content: Content) -> some View {
        let ar = L.lang == .ar
        let lines = CacheOdds25.lines(missingColors: missingColors)
        content.alert(ar ? "شنو بالصندوق؟" : L.tr("What's inside?"), isPresented: $isPresented) {
            Button(ar ? "افتح الصندوق" : L.tr("Open cache")) { onOpen() }
                .accessibilityIdentifier("cacheOpenConfirm")
            Button(ar ? "لا، رجوع" : L.tr("Cancel"), role: .cancel) {}
        } message: {
            Text(lines.map { "\(ar ? $0.ar : L.tr($0.en)): \($0.percent)%" }.joined(separator: "\n")
                 + (ar ? "\nالصناديق تنكسب باللعب بس، ما تنباع بالفلوس." : L.tr("\nCaches are earned by playing only, never sold for money.")))
        }
    }
}

extension View {
    func cacheOdds(_ isPresented: Binding<Bool>, missingColors: Int, onOpen: @escaping () -> Void) -> some View {
        modifier(CacheOddsModifier(isPresented: isPresented, missingColors: missingColors, onOpen: onOpen))
    }
}

extension ProfileStore {
    /// Beam colours the player can still get from a cache.
    var missingCacheColors: Int { BeamColor.all.map(\.id).filter { !profile.ownedColors.contains($0) }.count }
}
