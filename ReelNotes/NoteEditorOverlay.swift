import SwiftUI
import UIKit

/// Editing a sticky note: the note lifts off the board, big enough to type on comfortably.
struct NoteEditorOverlay: View {
    @Binding var text: String
    let color: NoteColor
    let canBranch: Bool
    let onColor: (NoteColor) -> Void
    let onBranch: () -> Void
    let onDelete: () -> Void
    let onDone: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.black.opacity(0.25))
                .ignoresSafeArea()
                .onTapGesture { onDone() }

            VStack(spacing: 16) {
                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Write a thought…")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.black.opacity(0.3))
                            .padding(.horizontal, 19)
                            .padding(.vertical, 22)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $text)
                        .focused($focused)
                        .font(.system(size: 20))
                        .foregroundStyle(Color.black.opacity(0.88))
                        .tint(Color(red: 0.75, green: 0.5, blue: 0.0))
                        .scrollContentBackground(.hidden)
                        .padding(14)
                }
                .frame(width: 300, height: 240)
                .background(color.fill)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 18, y: 10)

                HStack(spacing: 12) {
                    ForEach(NoteColor.allCases) { swatch in
                        Button {
                            onColor(swatch)
                        } label: {
                            Circle()
                                .fill(swatch.fill)
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle().strokeBorder(
                                        Color.primary.opacity(swatch == color ? 0.85 : 0.15),
                                        lineWidth: swatch == color ? 2.5 : 1
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(swatch.name)
                    }

                    Divider()
                        .frame(height: 22)

                    Button(action: onBranch) {
                        Image(systemName: "arrow.triangle.branch")
                    }
                    .disabled(!canBranch)
                    .accessibilityLabel("Branch Off")

                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                    }
                    .tint(.red)
                    .accessibilityLabel("Delete Note")
                }
                .font(.body.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
            }
            .padding(.bottom, 8)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
        }
    }
}
