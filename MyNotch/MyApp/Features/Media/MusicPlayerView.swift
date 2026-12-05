import SwiftUI

/// Lecteur de l'onglet Accueil : pochette, titre, progression et commandes.
struct MusicPlayerView: View {
    @Environment(MediaController.self) private var media
    let namespace: Namespace.ID

    var body: some View {
        if let info = media.info {
            HStack(alignment: .center, spacing: 14) {
                Button(action: media.openSourceApp) {
                    ArtworkView(image: info.artwork, cornerRadius: 12)
                        .matchedGeometryEffect(id: "artwork", in: namespace)
                        .frame(width: 118, height: 118)
                        .overlay(alignment: .bottomTrailing) {
                            if let icon = media.sourceAppIcon {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 26, height: 26)
                                    .shadow(radius: 3)
                                    .offset(x: 6, y: 6)
                            }
                        }
                        .scaleEffect(info.isPlaying ? 1 : 0.94)
                        .shadow(color: media.accentColor.opacity(info.isPlaying ? 0.45 : 0), radius: 14)
                        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: info.isPlaying)
                }
                .buttonStyle(.plain)
                .help("Ouvrir l'app de lecture")

                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        MarqueeText(text: info.title, font: .system(size: 15, weight: .semibold))
                        MarqueeText(text: info.artist, font: .system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .id(info.title)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))

                    ProgressBar(info: info, color: media.accentColor) { media.seek(to: $0) }

                    HStack(spacing: 22) {
                        ControlButton(systemName: "backward.fill", size: 15, action: media.previous)
                        ControlButton(
                            systemName: info.isPlaying ? "pause.fill" : "play.fill",
                            size: 22,
                            action: media.togglePlayPause
                        )
                        ControlButton(systemName: "forward.fill", size: 15, action: media.next)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "music.note")
                    .font(.system(size: 28))
                    .foregroundStyle(.white.opacity(0.35))
                    .matchedGeometryEffect(id: "artwork", in: namespace)
                Text("Rien en cours de lecture")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                Text("Lance Spotify, Musique ou Deezer")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Pochette avec un dégradé de remplacement.
struct ArtworkView: View {
    var image: NSImage?
    var cornerRadius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            } else {
                LinearGradient(colors: [.gray.opacity(0.5), .gray.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Image(systemName: "music.note")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Barre de progression qu'on peut glisser pour avancer dans le morceau.
private struct ProgressBar: View {
    let info: NowPlayingInfo
    let color: Color
    let onSeek: (TimeInterval) -> Void

    @State private var dragFraction: Double?
    @State private var isHovering = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let elapsed = info.elapsed(at: context.date)
            let fraction = dragFraction ?? (info.duration > 0 ? elapsed / info.duration : 0)

            VStack(spacing: 3) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.15))
                        Capsule()
                            .fill(color)
                            .frame(width: max(geo.size.width * fraction, 0))
                    }
                    .frame(height: isHovering || dragFraction != nil ? 7 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                dragFraction = min(max(value.location.x / geo.size.width, 0), 1)
                            }
                            .onEnded { _ in
                                if let dragFraction { onSeek(dragFraction * info.duration) }
                                dragFraction = nil
                            }
                    )
                }
                .frame(height: 10)
                .onHover { hovering in
                    withAnimation(.snappy(duration: 0.2)) { isHovering = hovering }
                }

                HStack {
                    Text(Self.format(dragFraction.map { $0 * info.duration } ?? elapsed))
                    Spacer()
                    Text("-" + Self.format(max(info.duration - (dragFraction.map { $0 * info.duration } ?? elapsed), 0)))
                }
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
            }
            .animation(.linear(duration: 0.5), value: fraction)
        }
        .disabled(info.duration <= 0)
    }

    private static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct ControlButton: View {
    let systemName: String
    let size: CGFloat
    let action: () -> Void
    @State private var isHovering = false
    @State private var bounce = 0

    var body: some View {
        Button {
            bounce += 1
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: bounce)
                .frame(width: size + 18, height: size + 14)
                .background(Circle().fill(.white.opacity(isHovering ? 0.12 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

/// Texte qui défile horizontalement s'il est trop long.
struct MarqueeText: View {
    let text: String
    let font: Font

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var startDate = Date()

    private var overflows: Bool { textWidth > containerWidth + 1 }

    var body: some View {
        let label = Text(text).font(font).lineLimit(1).fixedSize()

        label
            .opacity(0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    TimelineView(.animation(paused: !overflows)) { context in
                        let gap: CGFloat = 30
                        let cycle = textWidth + gap
                        let speed: CGFloat = 28 // points par seconde
                        let elapsed = context.date.timeIntervalSince(startDate)
                        // Pause de 2 s au début de chaque cycle.
                        let travel = max(CGFloat(elapsed) * speed - 2 * speed, 0)
                        let offset = overflows ? -travel.truncatingRemainder(dividingBy: cycle) : 0

                        HStack(spacing: gap) {
                            label
                            if overflows { label }
                        }
                        .offset(x: offset)
                    }
                    .onAppear { containerWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, width in containerWidth = width }
                }
                .clipped()
            }
            .background {
                label.hidden().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
            }
            .mask {
                HStack(spacing: 0) {
                    Rectangle()
                    if overflows {
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 14)
                    }
                }
            }
            .onChange(of: text) { startDate = Date() }
    }
}
