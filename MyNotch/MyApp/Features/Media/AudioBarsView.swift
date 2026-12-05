import SwiftUI

/// Petit égaliseur animé : les barres bougent pendant la lecture et s'aplatissent en pause.
struct AudioBarsView: View {
    var isPlaying: Bool
    var color: Color
    var barCount = 4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                HStack(alignment: .center, spacing: geo.size.width * 0.12) {
                    ForEach(0..<barCount, id: \.self) { index in
                        Capsule()
                            .fill(color)
                            .frame(height: geo.size.height * level(index: index, time: t))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .animation(.smooth(duration: 0.3), value: isPlaying)
    }

    private func level(index: Int, time: TimeInterval) -> CGFloat {
        guard isPlaying else { return 0.2 }
        // Somme de sinus à fréquences différentes : mouvement irrégulier mais fluide.
        let i = Double(index)
        let value = 0.55
            + 0.25 * sin(time * (5.1 + i * 1.3) + i * 1.7)
            + 0.2 * sin(time * (8.3 - i * 0.9) + i * 0.6)
        return CGFloat(min(max(value, 0.15), 1))
    }
}
