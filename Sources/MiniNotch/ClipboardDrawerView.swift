import SwiftUI

/// Expandable 24-hour clipboard history drawer. Clicking any row copies it back
/// without stealing focus from the user's active app.
struct ClipboardDrawerView: View {
    let clipboard: ClipboardHistoryStore
    let isEnabled: Bool
    let onEnable: () -> Void

    @State private var copiedID: UUID?

    var body: some View {
        Group {
            if !isEnabled {
                disabledState
            } else if clipboard.items.isEmpty {
                emptyState
            } else {
                populatedState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 12)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private var disabledState: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.6))
            Text("Clipboard history is paused")
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.65))
            Spacer()
            Button("Enable") {
                onEnable()
            }
            .buttonStyle(ClipboardPillStyle(tint: .accentColor.opacity(0.3)))
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }

    private var emptyState: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.55))
            Text("Copies from the last 24h appear here")
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.05))
        )
    }

    private var populatedState: some View {
        VStack(spacing: 6) {
            ScrollView {
                VStack(spacing: NotchGeometry.clipboardRowSpacing) {
                    ForEach(clipboard.items) { item in
                        ClipboardRow(
                            item: item,
                            thumbnail: clipboard.thumbnail(for: item),
                            justCopied: copiedID == item.id,
                            onCopy: {
                                clipboard.copyToClipboard(item)
                                flashCopied(item.id)
                            },
                            onDelete: { clipboard.remove(item) }
                        )
                    }
                }
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 6) {
                Text("\(clipboard.items.count) items · auto-clears after 24h")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                Spacer()
                Button("Clear") {
                    clipboard.clear()
                }
                .buttonStyle(ClipboardPillStyle(tint: .white.opacity(0.12)))
            }
            .frame(height: NotchGeometry.clipboardFooterHeight)
        }
    }

    private func flashCopied(_ id: UUID) {
        copiedID = id
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            if copiedID == id {
                copiedID = nil
            }
        }
    }
}

private struct ClipboardRow: View {
    let item: ClipboardHistoryStore.ClipItem
    let thumbnail: NSImage?
    let justCopied: Bool
    let onCopy: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Button(action: onCopy) {
                HStack(spacing: 7) {
                    leadingIcon
                    Text(item.previewText)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Text(justCopied ? "Copied" : item.ageLabel)
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(justCopied ? .green : .white.opacity(0.48))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.45))
            .help("Remove from history")
        }
        .padding(.horizontal, 8)
        .frame(height: NotchGeometry.clipboardRowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(justCopied ? 0.16 : 0.08))
        )
    }

    @ViewBuilder
    private var leadingIcon: some View {
        if let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .scaledToFill()
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            Image(systemName: symbolName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(symbolTint)
                .frame(width: 18)
        }
    }

    private var symbolName: String {
        switch item.kind {
        case .text: "text.alignleft"
        case .image: "photo"
        case .file: "doc.fill"
        }
    }

    private var symbolTint: Color {
        switch item.kind {
        case .text: .white.opacity(0.78)
        case .image: .cyan
        case .file: .orange
        }
    }
}

private struct ClipboardPillStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.65 : 1)))
    }
}
