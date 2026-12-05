import SwiftUI

/// Encoche ouverte : barre d'onglets de part et d'autre de l'encoche matérielle, puis le contenu.
struct NotchOpenView: View {
    @Environment(NotchViewModel.self) private var vm
    let namespace: Namespace.ID

    var body: some View {
        VStack(spacing: 0) {
            NotchTabBar()
                .frame(height: vm.notchSize.height)

            ZStack {
                switch vm.tab {
                case .home:
                    HomeView(namespace: namespace)
                        .transition(tabTransition)
                case .calendar:
                    HStack(alignment: .top, spacing: 14) {
                        EventsView()
                        Divider().overlay(.white.opacity(0.08))
                        RemindersView()
                    }
                    .transition(tabTransition)
                case .tray:
                    FileTrayView()
                        .transition(tabTransition)
                case .note:
                    NoteView()
                        .transition(tabTransition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
        .foregroundStyle(.white)
    }

    private var tabTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)).combined(with: .scale(scale: 0.98)),
            removal: .opacity
        )
    }
}

/// Onglet Accueil : lecteur à gauche, agenda compact à droite.
private struct HomeView: View {
    let namespace: Namespace.ID

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            MusicPlayerView(namespace: namespace)
                .frame(maxWidth: .infinity)
            Divider().overlay(.white.opacity(0.08))
            UpcomingCompactView()
                .frame(width: 190)
        }
    }
}
