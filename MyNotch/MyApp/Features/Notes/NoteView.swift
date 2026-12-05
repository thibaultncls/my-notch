import AppKit
import SwiftUI

/// Note texte rapide.
struct NoteView: View {
    @Environment(NoteStore.self) private var note
    @Environment(NotchViewModel.self) private var vm
    @FocusState private var isFocused: Bool
    @State private var confirmClear = false
    @State private var copied = false

    var body: some View {
        @Bindable var note = note

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "note.text")
                    .font(.system(size: 11, weight: .semibold))
                Text("Note rapide")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(note.text.count) caractère\(note.text.count > 1 ? "s" : "")")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.4))
                    .contentTransition(.numericText())

                NoteButton(systemImage: copied ? "checkmark" : "doc.on.doc", help: "Copier") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(note.text, forType: .string)
                    withAnimation { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        withAnimation { copied = false }
                    }
                }
                .disabled(note.text.isEmpty)

                NoteButton(systemImage: "trash", help: "Effacer") {
                    confirmClear = true
                }
                .disabled(note.text.isEmpty)
            }
            .foregroundStyle(.white.opacity(0.85))

            ZStack(alignment: .topLeading) {
                TextEditor(text: $note.text)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .focused($isFocused)
                    .padding(6)

                if note.text.isEmpty {
                    Text("Écris quelque chose…")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.3))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(isFocused ? 0.09 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(isFocused ? 0.2 : 0.06))
            )
            .animation(.easeOut(duration: 0.2), value: isFocused)
            .simultaneousGesture(TapGesture().onEnded { focusPanel() })
        }
        .onChange(of: isFocused) { _, focused in
            vm.isEditingNote = focused
        }
        .alert("Effacer la note ?", isPresented: $confirmClear) {
            Button("Effacer", role: .destructive) { note.text = "" }
            Button("Annuler", role: .cancel) {}
        }
    }

    /// Rend la fenêtre de l'encoche active pour recevoir le clavier.
    private func focusPanel() {
        NSApp.windows.first { $0 is NotchPanel }?.makeKey()
        isFocused = true
    }
}

private struct NoteButton: View {
    let systemImage: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 24, height: 20)
                .background(Capsule().fill(.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
