import SwiftUI

/// Root view: a black shape that morphs between its collapsed form (notch or
/// island pill) and the compact expanded panel.
struct NotchView: View {
    private static let expandedCornerRadius: CGFloat = 20
    private static let collapsedNotchCornerRadius: CGFloat = 8

    let model: NotchViewModel
    let battery: BatteryMonitor
    let capture: CaptureDeviceMonitor
    let awake: AwakeKeeper
    let shelf: FileShelfStore
    let clipboard: ClipboardHistoryStore
    let timer: FocusTimer
    let calendar: CalendarMonitor
    let notes: NotesStore
    let system: SystemMonitor
    let colorPicker: ColorPickerService
    let audio: AudioControlService
    let bluetooth: BluetoothBatteryMonitor
    let media: MediaMonitor
    let settings: AppSettings
    let launchAtLogin: LaunchAtLogin
    let onOuterDropTargetChange: (Bool) -> Void
    let onAirDropTargetChange: (Bool) -> Void
    let onAirDrop: ([URL]) -> Void
    let onShelfTargetChange: (Bool) -> Void
    let onShelfDrop: ([URL]) -> Void
    let onCaptureScreen: () -> Void
    let onToggleDrawer: (NotchViewModel.ActiveDrawer) -> Void
    let onFinishNotesEditing: () -> Void
    let onMirrorChange: (Bool) -> Void

    var body: some View {
        let isExpanded = model.isExpanded
        let size = isExpanded
            ? (model.isMirroring
                ? model.mirrorSize
                : CGSize(width: model.expandedSize.width, height: model.expandedSize.height + model.drawerHeight))
            : CGSize(width: model.collapsedSize.width + 2 * model.wingWidth, height: model.collapsedSize.height)
        let shape = shape(isExpanded: isExpanded)
        let ear = shape.earRadius

        ZStack(alignment: .top) {
            shape.fill(.black)

            // Inserted only while expanded, so the collapsed hierarchy is just one shape.
            if isExpanded, model.isMirroring, let mirror = model.mirror {
                MirrorView(mirror: mirror, onClose: { onMirrorChange(false) })
                    .padding(.top, model.contentTopPadding)
                    .padding(.horizontal, ear)
                    .transition(.notchContent)
            } else if isExpanded {
                VStack(spacing: 0) {
                    ExpandedNotchContent(
                        battery: battery,
                        awake: awake,
                        shelf: shelf,
                        clipboard: clipboard,
                        timer: timer,
                        calendar: calendar,
                        bluetooth: bluetooth,
                        media: media,
                        settings: settings,
                        activeDrawer: model.activeDrawer,
                        isAirDropTargeted: model.isAirDropTargeted,
                        isShelfTargeted: model.isShelfTargeted,
                        onAirDropTargetChange: onAirDropTargetChange,
                        onAirDrop: onAirDrop,
                        onShelfTargetChange: onShelfTargetChange,
                        onShelfDrop: onShelfDrop,
                        onToggleDrawer: onToggleDrawer
                    )
                    .frame(height: NotchGeometry.expandedContentHeight)

                    drawerView
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, model.contentTopPadding)
                .padding(.horizontal, ear)
                .transition(.notchContent)
            } else if model.wingWidth > 0 {
                CollapsedWingsView(
                    wingWidth: model.wingWidth,
                    isShowingChargeToast: model.isShowingChargeToast,
                    colorToastHex: model.colorToastHex,
                    colorToastColor: model.colorToastColor,
                    trackToastTitle: model.trackToastTitle,
                    trackToastIsSpotify: model.trackToastIsSpotify,
                    battery: battery,
                    capture: capture,
                    timer: timer,
                    calendar: calendar,
                    awake: awake
                )
                .frame(height: model.collapsedSize.height)
                .transition(.opacity)
            }
        }
        .frame(width: size.width + 2 * ear, height: size.height)
        .clipShape(shape)
        .contentShape(shape)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            onShelfDrop(files)
            return !files.isEmpty
        } isTargeted: { targeted in
            onOuterDropTargetChange(targeted)
        }
        .contextMenu {
            NotchContextMenu(
                settings: settings,
                launchAtLogin: launchAtLogin,
                awake: awake,
                onCaptureScreen: onCaptureScreen
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var drawerView: some View {
        switch model.activeDrawer {
        case .shelf:
            ShelfDrawerView(
                shelf: shelf,
                isTargeted: model.isShelfTargeted,
                onDropTargetChange: onShelfTargetChange,
                onDrop: onShelfDrop,
                onCaptureScreen: onCaptureScreen
            )
            .frame(height: model.drawerHeight)
        case .clipboard:
            ClipboardDrawerView(
                clipboard: clipboard,
                isEnabled: settings.clipboardHistoryEnabled,
                onEnable: { settings.clipboardHistoryEnabled = true }
            )
            .frame(height: model.drawerHeight)
        case .media:
            MediaBarView(media: media)
                .frame(height: model.drawerHeight)
        case .timer:
            TimerDrawerView(timer: timer)
                .frame(height: model.drawerHeight)
        case .calendar:
            CalendarDrawerView(calendar: calendar)
                .frame(height: model.drawerHeight)
        case .awake:
            AwakeListView(awake: awake)
                .frame(height: model.drawerHeight)
        case .menu:
            MenuDrawerView(
                colorPicker: colorPicker,
                audio: audio,
                clipboard: clipboard,
                notes: notes,
                bluetooth: bluetooth,
                onPickColor: { colorPicker.pickColor() },
                onToggleMic: { audio.toggleMicMute() },
                onCaptureScreen: onCaptureScreen,
                onOpenDrawer: onToggleDrawer,
                onOpenMirror: { onMirrorChange(true) }
            )
            .frame(height: model.drawerHeight)
        case .notes:
            NotesDrawerView(notes: notes, onFinishEditing: onFinishNotesEditing)
                .frame(height: model.drawerHeight)
        case .devices:
            DevicesDrawerView(bluetooth: bluetooth, audio: audio)
                .frame(height: model.drawerHeight)
        case .system:
            SystemDrawerView(system: system)
                .frame(height: model.drawerHeight)
        case nil:
            EmptyView()
        }
    }

    private func shape(isExpanded: Bool) -> NotchShape {
        switch model.style {
        case .notch:
            return NotchShape(
                // Zero when collapsed so the shape matches the hardware notch exactly.
                earRadius: isExpanded ? model.expandedEarRadius : 0,
                topCornerRadius: 0,
                bottomCornerRadius: isExpanded ? Self.expandedCornerRadius : Self.collapsedNotchCornerRadius
            )
        case .island:
            // A capsule when collapsed, a rounded card when expanded.
            let radius = isExpanded ? Self.expandedCornerRadius : model.collapsedSize.height / 2
            return NotchShape(earRadius: 0, topCornerRadius: radius, bottomCornerRadius: radius)
        }
    }
}

extension AnyTransition {
    /// Content fades in from a soft blur slightly after the shape starts growing,
    /// and fades out quickly on collapse so it never looks squeezed.
    static var notchContent: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: NotchContentReveal(progress: 0),
                identity: NotchContentReveal(progress: 1)
            )
            .animation(.smooth(duration: 0.32).delay(0.06)),
            removal: .opacity.animation(.easeOut(duration: 0.12))
        )
    }
}

private struct NotchContentReveal: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: (1 - progress) * 6)
            .scaleEffect(0.92 + 0.08 * progress, anchor: .top)
    }
}
