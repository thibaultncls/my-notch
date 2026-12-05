import AppKit
import SwiftUI

/// Bac à fichiers : on dépose, on reprend, on partage.
struct FileTrayView: View {
    @Environment(FileTrayStore.self) private var tray
    @Environment(NotchViewModel.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text("Bac à fichiers")
                    .font(.system(size: 12, weight: .semibold))
                if !tray.items.isEmpty {
                    Text("\(tray.items.count)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(.white.opacity(0.15)))
                        .contentTransition(.numericText())
                }
                Spacer()
                if !tray.items.isEmpty {
                    HeaderButton(title: "AirDrop", systemImage: "dot.radiowaves.left.and.right") {
                        tray.airDrop(tray.items)
                    }
                    HeaderButton(title: "Tout vider", systemImage: "trash") {
                        tray.removeAll()
                    }
                }
            }
            .foregroundStyle(.white.opacity(0.85))

            if tray.items.isEmpty {
                DropPlaceholder(isTargeted: vm.isDropTargeted)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(tray.items) { item in
                            TrayItemView(item: item)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                        DropSlot(isTargeted: vm.isDropTargeted)
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.never)
                .frame(maxHeight: .infinity)
            }
        }
    }
}

private struct TrayItemView: View {
    @Environment(FileTrayStore.self) private var tray
    @AppStorage(SettingsKey.removeAfterDrag) private var removeAfterDrag = false
    let item: TrayItem
    @State private var isHovering = false

    private static let thumbSize = CGSize(width: 72, height: 72)

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if let image = tray.thumbnails[item.id] {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .transition(.opacity)
                }
            }
            .frame(width: Self.thumbSize.width, height: Self.thumbSize.height)
            .shadow(color: .black.opacity(0.4), radius: 4, y: 2)

            Text(item.name)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
                .frame(width: 86, height: 28, alignment: .top)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(isHovering ? 0.1 : 0.04)))
        // Vue AppKit : glisser (avec le résultat du dépôt), double-clic, clic droit et survol.
        .overlay {
            TrayDragSource(
                url: item.resolveURL(),
                image: tray.thumbnails[item.id],
                onOpen: { tray.open(item) },
                onHover: { hovering in
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { isHovering = hovering }
                },
                onDragEnded: { dropped in
                    // Retiré seulement si le fichier a vraiment été déposé quelque part.
                    if dropped && removeAfterDrag { tray.remove(item) }
                },
                menuItems: [
                    .init(title: "Ouvrir") { tray.open(item) },
                    .init(title: "Afficher dans le Finder") { tray.revealInFinder(item) },
                    .separator,
                    .init(title: "AirDrop") { tray.airDrop([item]) },
                    .init(title: "Copier") { tray.copyToPasteboard([item]) },
                    .separator,
                    .init(title: "Retirer du bac") { tray.remove(item) },
                ]
            )
            .help(item.name)
        }
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button {
                    tray.remove(item)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .gray.opacity(0.8))
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .scaleEffect(isHovering ? 1.04 : 1)
        .onAppear { tray.loadThumbnail(for: item, size: Self.thumbSize) }
    }
}

private struct DropPlaceholder: View {
    let isTargeted: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: isTargeted ? "arrow.down.doc.fill" : "arrow.down.doc")
                .font(.system(size: 30, weight: .light))
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isTargeted)
            Text(isTargeted ? "Relâche pour ajouter" : "Glisse des fichiers ici")
                .font(.system(size: 12.5, weight: .medium))
                .contentTransition(.opacity)
        }
        .foregroundStyle(.white.opacity(isTargeted ? 0.9 : 0.45))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(.white.opacity(isTargeted ? 0.6 : 0.18))
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(isTargeted ? 0.12 : 0))
                )
        }
        .scaleEffect(isTargeted ? 1.02 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isTargeted)
    }
}

private struct DropSlot: View {
    let isTargeted: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .foregroundStyle(.white.opacity(isTargeted ? 0.6 : 0.15))
            .overlay {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(.white.opacity(isTargeted ? 0.8 : 0.3))
            }
            .frame(width: 70, height: 110)
            .animation(.easeOut(duration: 0.2), value: isTargeted)
    }
}

private struct HeaderButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 10.5, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }
}
