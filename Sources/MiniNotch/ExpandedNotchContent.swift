import SwiftUI

/// Compact mini-tab strip below the notch when expanded.
struct ExpandedNotchContent: View {
    let battery: BatteryMonitor
    let awake: AwakeKeeper
    let shelf: FileShelfStore
    let clipboard: ClipboardHistoryStore
    let timer: FocusTimer
    let calendar: CalendarMonitor
    let bluetooth: BluetoothBatteryMonitor
    let media: MediaMonitor
    let settings: AppSettings
    let activeDrawer: NotchViewModel.ActiveDrawer?
    let isAirDropTargeted: Bool
    let isShelfTargeted: Bool
    let onAirDropTargetChange: (Bool) -> Void
    let onAirDrop: ([URL]) -> Void
    let onShelfTargetChange: (Bool) -> Void
    let onShelfDrop: ([URL]) -> Void
    let onToggleDrawer: (NotchViewModel.ActiveDrawer) -> Void

    var body: some View {
        HStack(spacing: NotchGeometry.tileSpacing) {
            compactBatteryPill

            Spacer(minLength: 2)

            if settings.isModuleEnabled(.airDrop) {
                DropZoneView(isTargeted: isAirDropTargeted)
                    .dropDestination(for: URL.self) { urls, _ in
                        let files = urls.filter(\.isFileURL)
                        onAirDrop(files)
                        return !files.isEmpty
                    } isTargeted: { targeted in
                        onAirDropTargetChange(targeted)
                    }
            }

            if settings.isModuleEnabled(.shelf) {
                ShelfMiniTab(
                    count: shelf.items.count,
                    isActive: activeDrawer == .shelf,
                    isTargeted: isShelfTargeted,
                    action: { onToggleDrawer(.shelf) }
                )
                .dropDestination(for: URL.self) { urls, _ in
                    let files = urls.filter(\.isFileURL)
                    onShelfDrop(files)
                    return !files.isEmpty
                } isTargeted: { targeted in
                    onShelfTargetChange(targeted)
                }
            }

            if settings.isModuleEnabled(.clipboard) {
                ClipboardMiniTab(
                    count: clipboard.items.count,
                    isActive: activeDrawer == .clipboard,
                    action: { onToggleDrawer(.clipboard) }
                )
            }

            if settings.isModuleEnabled(.media) {
                MediaMiniTab(
                    media: media,
                    isActive: activeDrawer == .media,
                    action: { onToggleDrawer(.media) }
                )
            }

            if settings.isModuleEnabled(.timer) {
                TimerMiniTab(
                    timer: timer,
                    isActive: activeDrawer == .timer,
                    action: { onToggleDrawer(.timer) }
                )
            }

            if settings.isModuleEnabled(.calendar) {
                CalendarMiniTab(
                    calendar: calendar,
                    isActive: activeDrawer == .calendar,
                    action: { onToggleDrawer(.calendar) }
                )
            }

            if settings.isModuleEnabled(.awake) {
                AwakeMiniTab(
                    awake: awake,
                    isActive: activeDrawer == .awake,
                    action: { onToggleDrawer(.awake) }
                )
            }

            ToolsMenuMiniTab(
                isActive: isMenuGroupActive,
                action: { onToggleDrawer(.menu) }
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .foregroundStyle(.white)
    }

    private var isMenuGroupActive: Bool {
        switch activeDrawer {
        case .menu, .notes, .devices, .system: true
        default: false
        }
    }

    @ViewBuilder
    private var compactBatteryPill: some View {
        Button {
            onToggleDrawer(.devices)
        } label: {
            HStack(spacing: 4) {
                if let snapshot = battery.snapshot {
                    Image(systemName: batterySymbol(for: snapshot))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(batteryTint(for: snapshot))
                    Text("\(snapshot.percent)%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "headphones")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(bluetooth.accessories.first.map { "\($0.percent)%" } ?? "Audio")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .frame(width: NotchGeometry.batteryPillWidth, height: NotchGeometry.miniTabHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.white.opacity(activeDrawer == .devices ? 0.22 : 0.1))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(batteryTooltip)
    }

    private var batteryTooltip: String {
        guard let snapshot = battery.snapshot else { return "Audio & Bluetooth" }
        let stateText = switch snapshot.state {
        case .charging: "Charging"
        case .onAC: "On AC Power"
        case .onBattery: "On Battery"
        }
        return "\(snapshot.percent)% · \(stateText) (Click for Audio & Bluetooth)"
    }

    private func batterySymbol(for snapshot: BatteryMonitor.Snapshot) -> String {
        switch snapshot.state {
        case .charging: "bolt.fill"
        case .onAC: "powerplug.fill"
        case .onBattery:
            switch snapshot.percent {
            case ..<15: "battery.0percent"
            case ..<40: "battery.25percent"
            case ..<65: "battery.50percent"
            case ..<90: "battery.75percent"
            default: "battery.100percent"
            }
        }
    }

    private func batteryTint(for snapshot: BatteryMonitor.Snapshot) -> Color {
        switch snapshot.state {
        case .charging: .green
        case .onAC: .white.opacity(0.9)
        case .onBattery: snapshot.percent <= 20 ? .red : .white.opacity(0.9)
        }
    }
}

private struct ShelfMiniTab: View {
    let count: Int
    let isActive: Bool
    let isTargeted: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: count > 0 ? "tray.full.fill" : "tray.and.arrow.down.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isTargeted ? Color.accentColor : .white.opacity(0.88))
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .frame(width: NotchGeometry.shelfMiniTabWidth, height: NotchGeometry.miniTabHeight)
            .background(
                shape.fill(
                    isTargeted
                        ? Color.accentColor.opacity(0.28)
                        : .white.opacity(isActive ? 0.24 : 0.1)
                )
            )
            .overlay(
                shape.strokeBorder(
                    isTargeted ? Color.accentColor : .clear,
                    lineWidth: 1.5
                )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("File shelf")
        .help("File Shelf & Screen Capture (⌃⌥S)")
    }
}

private struct ClipboardMiniTab: View {
    let count: Int
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(isActive ? 0.24 : 0.1))
                    )
                    .contentShape(Rectangle())

                if count > 0 {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 5, height: 5)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Clipboard history")
        .help("Clipboard History · 24h (⌃⌥V)")
    }
}

private struct MediaMiniTab: View {
    let media: MediaMonitor
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: media.current?.player.symbolName ?? "music.note")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(iconTint)
                    .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(isActive ? 0.24 : 0.1))
                    )
                    .contentShape(Rectangle())

                if let track = media.current, track.isPlaying {
                    Circle()
                        .fill(track.player == .spotify ? Color.green : Color.pink)
                        .frame(width: 5, height: 5)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Media player")
        .help(media.current.map { "\($0.title) — \($0.artist)" } ?? "Music & Spotify")
    }

    private var iconTint: Color {
        guard let track = media.current else { return .white.opacity(0.85) }
        return track.player == .spotify ? .green : .pink
    }
}

private struct TimerMiniTab: View {
    let timer: FocusTimer
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: timer.state == .paused ? "pause.fill" : "timer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(isActive || timer.isActive ? 0.22 : 0.1))
                    )
                    .contentShape(Rectangle())

                if timer.isActive {
                    Circle()
                        .fill(tint)
                        .frame(width: 5, height: 5)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Focus timer")
        .help(timer.isActive ? "Focus Timer (\(timer.formattedRemaining))" : "Focus Timer")
    }

    private var tint: Color {
        switch timer.state {
        case .running: .orange
        case .paused: .yellow
        case .finished: .green
        case .idle: .white.opacity(0.85)
        }
    }
}

private struct CalendarMiniTab: View {
    let calendar: CalendarMonitor
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "calendar")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(calendar.wingBadgeText != nil ? calendar.wingTintColor : .white.opacity(0.85))
                    .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(isActive ? 0.24 : 0.1))
                    )
                    .contentShape(Rectangle())

                if calendar.wingBadgeText != nil {
                    Circle()
                        .fill(calendar.wingTintColor)
                        .frame(width: 5, height: 5)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Calendar")
        .help(calendar.wingBadgeText.map { "Next meeting in \($0)" } ?? "Upcoming Meetings")
    }
}

private struct AwakeMiniTab: View {
    let awake: AwakeKeeper
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: awake.isEnabled ? "cup.and.saucer.fill" : "cup.and.saucer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(awake.isEnabled ? .orange : .white.opacity(0.85))
                    .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(isActive || awake.isEnabled ? 0.22 : 0.1))
                    )
                    .contentShape(Rectangle())

                if awake.isLidSleepBlocked {
                    Circle()
                        .fill(.cyan)
                        .frame(width: 5, height: 5)
                        .padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Always Awake")
        .help(awake.isEnabled ? "Always Awake Active (⌃⌥A)" : "Always Awake (⌃⌥A)")
    }
}

private struct ToolsMenuMiniTab: View {
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isActive ? "chevron.up" : "chevron.down")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: NotchGeometry.miniTabWidth, height: NotchGeometry.miniTabHeight)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(isActive ? 0.26 : 0.12))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("More tools menu")
        .help("Tools Menu (Color, Mic, Capture, Notes, System, Mirror)")
    }
}
