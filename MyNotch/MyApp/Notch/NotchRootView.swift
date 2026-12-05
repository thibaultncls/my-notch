import SwiftUI

/// Vue racine : la forme noire de l'encoche, qui passe de fermée à ouverte avec un ressort.
struct NotchRootView: View {
    @Environment(NotchViewModel.self) private var vm
    @Environment(MediaController.self) private var media
    @Environment(FileTrayStore.self) private var tray
    @Namespace private var namespace

    private var bodySize: CGSize {
        vm.isOpen ? vm.openSize : vm.closedSize(showsLiveActivity: media.showsLiveActivity)
    }

    var body: some View {
        let shape = NotchShape(topRadius: vm.topRadius, bottomRadius: vm.bottomRadius)

        ZStack(alignment: .top) {
            if vm.isOpen {
                NotchOpenView(namespace: namespace)
                    .transition(
                        .asymmetric(
                            insertion: AnyTransition(.blurReplace).combined(with: .scale(scale: 0.9, anchor: .top)),
                            removal: AnyTransition(.blurReplace).combined(with: .opacity)
                        )
                    )
            } else {
                NotchClosedView(namespace: namespace)
                    .transition(.blurReplace)
            }
        }
        .frame(width: bodySize.width, height: bodySize.height, alignment: .top)
        .padding(.horizontal, vm.topRadius)
        .background(shape.fill(.black))
        .clipShape(shape)
        .overlay {
            // Contour lumineux quand on survole avec un fichier.
            shape
                .stroke(
                    LinearGradient(colors: [.clear, .accentColor.opacity(0.9)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 2
                )
                .opacity(vm.isDropTargeted ? 1 : 0)
        }
        .shadow(color: .black.opacity(vm.isOpen ? 0.55 : 0), radius: 18, y: 8)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            tray.add(files)
            vm.select(.tray)
            return true
        } isTargeted: { targeted in
            withAnimation(.easeOut(duration: 0.2)) { vm.isDropTargeted = targeted }
        }
        .animation(NotchViewModel.spring, value: vm.state)
        .animation(NotchViewModel.spring, value: media.showsLiveActivity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }
}
