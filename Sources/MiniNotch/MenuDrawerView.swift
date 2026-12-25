import SwiftUI

/// Collapsible in-notch dropdown menu for secondary tools and sub-drawers.
struct MenuDrawerView: View {
    let colorPicker: ColorPickerService
    let audio: AudioControlService
    let clipboard: ClipboardHistoryStore
    let notes: NotesStore
    let bluetooth: BluetoothBatteryMonitor
    let onPickColor: () -> Void
    let onToggleMic: () -> Void
    let onCaptureScreen: () -> Void
    let onOpenDrawer: (NotchViewModel.ActiveDrawer) -> Void
    let onOpenMirror: () -> Void

    var body: some View {
        VStack(spacing: NotchGeometry.menuRowSpacing) {
            MenuActionRow(
                symbol: "eyedropper",
                tint: .white.opacity(0.85),
                title: "Color Picker",
                trailingText: colorPicker.lastHex ?? "⌃⌥C",
                swatch: colorPicker.lastColor,
                action: onPickColor
            )

            MenuActionRow(
                symbol: audio.isMicMuted ? "mic.slash.fill" : "mic.fill",
                tint: audio.isMicMuted ? .red : .green,
                title: "Microphone",
                trailingText: audio.canMuteMic ? (audio.isMicMuted ? "Muted" : "Live") : "N/A",
                trailingTint: audio.isMicMuted ? .red : .green,
                disabled: !audio.canMuteMic,
                action: onToggleMic
            )

            MenuActionRow(
                symbol: "camera.viewfinder",
                tint: .cyan,
                title: "Capture Area to Shelf",
                trailingText: "⌃⌥S",
                action: onCaptureScreen
            )

            MenuNavRow(
                symbol: "doc.on.clipboard",
                tint: .accentColor,
                title: "Clipboard History (24h)",
                badge: clipboard.items.isEmpty ? nil : "\(clipboard.items.count)",
                action: { onOpenDrawer(.clipboard) }
            )

            MenuNavRow(
                symbol: "note.text",
                tint: .yellow,
                title: "Scratchpad",
                badge: notes.isEmpty ? nil : "\(notes.text.count) ch",
                action: { onOpenDrawer(.notes) }
            )

            MenuNavRow(
                symbol: "speaker.wave.2.fill",
                tint: .accentColor,
                title: "Audio & Bluetooth",
                badge: devicesBadge,
                action: { onOpenDrawer(.devices) }
            )

            MenuNavRow(
                symbol: "gauge.with.dots.needle.33percent",
                tint: .orange,
                title: "System Monitor",
                badge: nil,
                action: { onOpenDrawer(.system) }
            )

            MenuNavRow(
                symbol: "camera.fill",
                tint: .white.opacity(0.85),
                title: "Camera Mirror",
                badge: nil,
                action: onOpenMirror
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 12)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private var devicesBadge: String? {
        if let first = bluetooth.accessories.first {
            return "\(first.percent)%"
        }
        if audio.canControlOutputVolume {
            return "\(Int((audio.outputVolume * 100).rounded()))%"
        }
        return nil
    }
}

private struct MenuActionRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let trailingText: String
    var trailingTint: Color = .white.opacity(0.55)
    var swatch: Color? = nil
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                Spacer()
                if let swatch {
                    Circle()
                        .fill(swatch)
                        .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 0.75))
                        .frame(width: 9, height: 9)
                }
                Text(trailingText)
                    .font(.system(size: 10, weight: .semibold).monospaced())
                    .foregroundStyle(trailingTint)
            }
            .padding(.horizontal, 9)
            .frame(height: NotchGeometry.menuRowHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(0.08))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}

private struct MenuNavRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let badge: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(.horizontal, 9)
            .frame(height: NotchGeometry.menuRowHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(0.08))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
