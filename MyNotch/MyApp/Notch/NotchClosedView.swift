import SwiftUI

/// Encoche fermée. Quand de la musique joue, elle devient une « activité en direct » :
/// pochette à gauche, barres audio à droite, de part et d'autre de l'encoche matérielle.
struct NotchClosedView: View {
    @Environment(NotchViewModel.self) private var vm
    @Environment(MediaController.self) private var media
    let namespace: Namespace.ID

    var body: some View {
        let height = vm.notchSize.height
        HStack(spacing: 0) {
            if media.showsLiveActivity {
                ArtworkView(image: media.info?.artwork, cornerRadius: 5)
                    .matchedGeometryEffect(id: "artwork", in: namespace)
                    .frame(width: height - 10, height: height - 10)
                    .padding(.leading, 8)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))

                Spacer(minLength: vm.notchSize.width)

                AudioBarsView(isPlaying: media.isPlaying, color: media.accentColor)
                    .frame(width: 18, height: height * 0.42)
                    .padding(.trailing, 12)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
