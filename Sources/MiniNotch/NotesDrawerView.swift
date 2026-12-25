import SwiftUI

/// Persistent quick scratchpad inside the notch with one-click clipboard paste & copy.
struct NotesDrawerView: View {
    @Bindable var notes: NotesStore
    let onFinishEditing: () -> Void

    @FocusState private var isEditorFocused: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                if notes.text.isEmpty {
                    Text("Quick scratchpad — click to type or paste from clipboard…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.38))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $notes.text)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)
                    .scrollContentBackground(.hidden)
                    .focused($isEditorFocused)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.white.opacity(0.07))
            )

            HStack(spacing: 6) {
                Text(notes.isEmpty ? "Saved automatically" : "\(notes.text.count) chars")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.5))

                Spacer()

                Button("Paste") {
                    notes.pasteFromClipboard(append: true)
                }
                .buttonStyle(NotesPillStyle(tint: .white.opacity(0.14)))

                Button("Copy") {
                    notes.copyAll()
                }
                .buttonStyle(NotesPillStyle(tint: .accentColor.opacity(0.3)))
                .disabled(notes.isEmpty)

                Button("Clear") {
                    notes.clear()
                }
                .buttonStyle(NotesPillStyle(tint: .white.opacity(0.12)))
                .disabled(notes.isEmpty)

                if isEditorFocused {
                    Button("Done") {
                        isEditorFocused = false
                        onFinishEditing()
                    }
                    .buttonStyle(NotesPillStyle(tint: .green.opacity(0.32)))
                }
            }
            .frame(height: 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 14)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }
}

private struct NotesPillStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.65 : 1)))
    }
}
