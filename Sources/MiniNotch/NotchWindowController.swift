import AppKit
import SwiftUI

/// Owns the panel for one screen and drives its presentation.
///
/// The panel frame always matches the resting shape (the notch or island,
/// plus any side wings), so it never covers more of the menu bar than it
/// draws. When the shape grows, the frame grows first and SwiftUI animates the
/// black shape inside it; when it shrinks, the frame shrinks only after the
/// animation has finished.
@MainActor
final class NotchWindowController {
    private static let toastDuration: Duration = .seconds(3)
    /// Slight overshoot on growth feels alive; shrinking settles without bounce.
    private static let growAnimation = Animation.spring(response: 0.42, dampingFraction: 0.72)
    private static let shrinkAnimation = Animation.spring(response: 0.32, dampingFraction: 1)

    private let model = NotchViewModel()
    private let capture: CaptureDeviceMonitor
    private let awake: AwakeKeeper
    private let shelf: FileShelfStore
    private let clipboard: ClipboardHistoryStore
    private let timer: FocusTimer
    private let calendar: CalendarMonitor
    private let audio: AudioControlService
    private let bluetooth: BluetoothBatteryMonitor
    private let media: MediaMonitor
    private let settings: AppSettings
    private let launchAtLogin: LaunchAtLogin
    private let onPresentationChanged: () -> Void
    private let panel: NotchPanel
    private var geometry: NotchGeometry

    private var isHovering = false
    private var isPinnedOpen = false
    private var wantsMirror = false
    private var wasAwakeEnabled = false
    private var selectedDrawer: NotchViewModel.ActiveDrawer?
    private var isOuterDropTargeted = false
    private var isAirDropTargeted = false
    private var isShelfTargeted = false

    /// One-shot waits for hover delay and temporary wing toasts. Cancelled, never repeated.
    private var hoverDelayTask: Task<Void, Never>?
    private var chargeToastTask: Task<Void, Never>?
    private var colorToastTask: Task<Void, Never>?
    private var trackToastTask: Task<Void, Never>?
    /// Bumped on every transition so a stale shrink completion can't resize the panel.
    private var transitionID = 0

    var isMediaDrawerOpen: Bool { model.isExpanded && !model.isMirroring && model.activeDrawer == .media }
    var isSystemDrawerOpen: Bool { model.isExpanded && !model.isMirroring && model.activeDrawer == .system }

    init(
        screen: NSScreen,
        battery: BatteryMonitor,
        capture: CaptureDeviceMonitor,
        awake: AwakeKeeper,
        shelf: FileShelfStore,
        clipboard: ClipboardHistoryStore,
        timer: FocusTimer,
        calendar: CalendarMonitor,
        notes: NotesStore,
        system: SystemMonitor,
        colorPicker: ColorPickerService,
        audio: AudioControlService,
        bluetooth: BluetoothBatteryMonitor,
        media: MediaMonitor,
        settings: AppSettings,
        launchAtLogin: LaunchAtLogin,
        onCaptureScreen: @escaping () -> Void,
        onPresentationChanged: @escaping () -> Void
    ) {
        self.capture = capture
        self.awake = awake
        self.shelf = shelf
        self.clipboard = clipboard
        self.timer = timer
        self.calendar = calendar
        self.audio = audio
        self.bluetooth = bluetooth
        self.media = media
        self.settings = settings
        self.launchAtLogin = launchAtLogin
        self.onPresentationChanged = onPresentationChanged
        self.wasAwakeEnabled = awake.isEnabled
        let expWidth = NotchGeometry.expandedWidth(for: settings)
        geometry = NotchGeometry(screen: screen, islandWidth: settings.islandSize.width, expandedWidth: expWidth)
        model.apply(geometry)
        panel = NotchPanel(contentRect: geometry.collapsedFrame())

        let container = HoverTrackingView(frame: .zero)
        let hostingView = NSHostingView(rootView: NotchView(
            model: model,
            battery: battery,
            capture: capture,
            awake: awake,
            shelf: shelf,
            clipboard: clipboard,
            timer: timer,
            calendar: calendar,
            notes: notes,
            system: system,
            colorPicker: colorPicker,
            audio: audio,
            bluetooth: bluetooth,
            media: media,
            settings: settings,
            launchAtLogin: launchAtLogin,
            onOuterDropTargetChange: { [weak self] in self?.setOuterDropTargeted($0) },
            onAirDropTargetChange: { [weak self] in self?.setAirDropTargeted($0) },
            onAirDrop: { [weak self] in self?.didAirDrop($0) },
            onShelfTargetChange: { [weak self] in self?.setShelfTargeted($0) },
            onShelfDrop: { [weak self] in self?.didShelfDrop($0) },
            onCaptureScreen: onCaptureScreen,
            onToggleDrawer: { [weak self] in self?.toggleDrawer($0) },
            onFinishNotesEditing: { [weak self] in self?.finishNotesEditing() },
            onMirrorChange: { [weak self] in self?.setMirroring($0) }
        ))
        // The controller owns the window size; SwiftUI must not resize it.
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        container.embed(hostingView)
        container.onHoverChange = { [weak self] in self?.hoverDidChange($0) }
        panel.contentView = container

        model.wingWidth = restingWingWidth
        setPanelFrame(geometry.collapsedFrame(wingWidth: model.wingWidth))
        panel.orderFrontRegardless()
    }

    // MARK: - External events

    /// Re-applies geometry after the screen, its menu bar, island size, or module visibility changed.
    func update(screen: NSScreen) {
        let expWidth = NotchGeometry.expandedWidth(for: settings)
        let newGeometry = NotchGeometry(screen: screen, islandWidth: settings.islandSize.width, expandedWidth: expWidth)
        guard newGeometry != geometry else { return }
        geometry = newGeometry
        model.apply(newGeometry)
        setPanelFrame(model.isExpanded ? expandedFrame : newGeometry.collapsedFrame(wingWidth: model.wingWidth))
    }

    /// Removes the panel when its screen is disconnected.
    func close() {
        transitionID += 1
        hoverDelayTask?.cancel()
        chargeToastTask?.cancel()
        colorToastTask?.cancel()
        trackToastTask?.cancel()
        model.mirror?.stop()
        panel.allowsKeyFocus = false
        panel.orderOut(nil)
        panel.close()
    }

    func togglePinnedExpansion() {
        if model.isExpanded {
            isPinnedOpen = false
            isHovering = false
            if panel.isKeyWindow { panel.resignKey() }
        } else {
            isPinnedOpen = true
        }
        updatePresentation()
    }

    func openShelfDrawerPinned() {
        selectedDrawer = .shelf
        isPinnedOpen = true
        updatePresentation()
    }

    func openClipboardDrawerPinned() {
        clipboard.pruneExpired()
        selectedDrawer = .clipboard
        isPinnedOpen = true
        updatePresentation()
    }

    func showChargeToast() {
        chargeToastTask?.cancel()
        model.isShowingChargeToast = true
        updatePresentation()
        chargeToastTask = Task { [weak self] in
            try? await Task.sleep(for: Self.toastDuration)
            guard !Task.isCancelled, let self else { return }
            self.model.isShowingChargeToast = false
            self.updatePresentation()
        }
    }

    func showColorToast(hex: String, color: Color) {
        colorToastTask?.cancel()
        model.colorToastHex = hex
        model.colorToastColor = color
        updatePresentation()
        colorToastTask = Task { [weak self] in
            try? await Task.sleep(for: Self.toastDuration)
            guard !Task.isCancelled, let self else { return }
            self.model.colorToastHex = nil
            self.model.colorToastColor = nil
            self.updatePresentation()
        }
    }

    func showTrackToast(_ track: MediaMonitor.NowPlaying) {
        guard !model.isExpanded else { return }
        trackToastTask?.cancel()
        model.trackToastTitle = track.title
        model.trackToastIsSpotify = (track.player == .spotify)
        updatePresentation()
        trackToastTask = Task { [weak self] in
            try? await Task.sleep(for: Self.toastDuration)
            guard !Task.isCancelled, let self else { return }
            self.model.trackToastTitle = nil
            self.updatePresentation()
        }
    }

    func stateDidChange() {
        if awake.isEnabled && !wasAwakeEnabled {
            selectedDrawer = nil
        }
        wasAwakeEnabled = awake.isEnabled
        updatePresentation()
    }

    // MARK: - Panel events

    private func hoverDidChange(_ hovering: Bool) {
        hoverDelayTask?.cancel()
        hoverDelayTask = nil

        // Once the pointer enters, normal hover exit takes over unpinning.
        isPinnedOpen = false

        let delay = settings.hoverDelay.duration
        guard hovering, delay > .zero, !model.isExpanded else {
            isHovering = hovering
            updatePresentation()
            return
        }
        // Expand only if the pointer is still inside once the delay has passed.
        hoverDelayTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.isHovering = true
            self.updatePresentation()
        }
    }

    private func setOuterDropTargeted(_ targeted: Bool) {
        isOuterDropTargeted = targeted
        syncDropTargets()
    }

    private func setAirDropTargeted(_ targeted: Bool) {
        isAirDropTargeted = targeted
        syncDropTargets()
    }

    private func setShelfTargeted(_ targeted: Bool) {
        isShelfTargeted = targeted
        syncDropTargets()
    }

    private func syncDropTargets() {
        let anyTargeted = isOuterDropTargeted || isAirDropTargeted || isShelfTargeted
        model.isAirDropTargeted = isAirDropTargeted
        model.isShelfTargeted = isShelfTargeted
        model.isDropTargeted = anyTargeted
        if !anyTargeted {
            // Tracking areas may not report exits during a drag session, so
            // re-derive the hover state from the actual pointer position.
            isHovering = panel.frame.contains(NSEvent.mouseLocation)
        }
        updatePresentation()
    }

    private func clearDropTargets() {
        isOuterDropTargeted = false
        isAirDropTargeted = false
        isShelfTargeted = false
        model.isAirDropTargeted = false
        model.isShelfTargeted = false
        model.isDropTargeted = false
    }

    private func didAirDrop(_ urls: [URL]) {
        clearDropTargets()
        isHovering = false
        isPinnedOpen = false
        updatePresentation()
        // Let the drag session finish before presenting the sharing sheet.
        DispatchQueue.main.async {
            AirDropService.share(urls)
        }
    }

    private func didShelfDrop(_ urls: [URL]) {
        clearDropTargets()
        _ = shelf.add(urls)
        if !urls.isEmpty {
            selectedDrawer = .shelf
        }
        isHovering = panel.frame.contains(NSEvent.mouseLocation)
        updatePresentation()
    }

    private func toggleDrawer(_ drawer: NotchViewModel.ActiveDrawer) {
        if wantsMirror {
            setMirroring(false)
        }
        if drawer == .menu, let current = selectedDrawer,
           current == .notes || current == .devices || current == .system {
            selectedDrawer = .menu
        } else {
            selectedDrawer = (selectedDrawer == drawer) ? nil : drawer
        }

        if selectedDrawer == .devices || selectedDrawer == .menu {
            bluetooth.refreshIfNeeded()
        } else if selectedDrawer == .clipboard {
            clipboard.pruneExpired()
        } else if selectedDrawer == .calendar {
            calendar.refreshIfAuthorized()
        } else if selectedDrawer == .media {
            media.refreshRunningPlayerIfNeeded()
        }
        updatePresentation()
    }

    private func finishNotesEditing() {
        if panel.isKeyWindow {
            panel.resignKey()
        }
        isPinnedOpen = false
        isHovering = panel.frame.contains(NSEvent.mouseLocation)
        updatePresentation()
    }

    private func setMirroring(_ on: Bool) {
        guard on != wantsMirror else { return }
        wantsMirror = on
        if on {
            let mirror = model.mirror ?? CameraMirror()
            model.mirror = mirror
            mirror.start()
        } else {
            model.mirror?.stop()
        }
        updatePresentation()
    }

    // MARK: - Presentation

    private var effectiveDrawer: NotchViewModel.ActiveDrawer? {
        guard !wantsMirror else { return nil }
        if let selectedDrawer { return selectedDrawer }
        return awake.isEnabled ? .awake : nil
    }

    private func height(for drawer: NotchViewModel.ActiveDrawer?) -> CGFloat {
        switch drawer {
        case .shelf:
            NotchGeometry.shelfHeight(itemCount: shelf.items.count)
        case .clipboard:
            NotchGeometry.clipboardHeight(
                itemCount: clipboard.items.count,
                isEnabled: settings.clipboardHistoryEnabled
            )
        case .media:
            NotchGeometry.mediaDrawerHeight
        case .timer:
            NotchGeometry.timerDrawerHeight
        case .calendar:
            NotchGeometry.calendarHeight(
                eventCount: calendar.upcomingEvents.count,
                accessState: calendar.accessState
            )
        case .awake:
            NotchGeometry.awakeListHeight(taskCount: awake.activeTasks.count)
        case .menu:
            NotchGeometry.menuHeight(rowCount: 8)
        case .notes:
            NotchGeometry.notesDrawerHeight
        case .devices:
            NotchGeometry.devicesHeight(
                accessories: bluetooth.accessories,
                outputCount: audio.outputDevices.count,
                hasVolumeSlider: audio.canControlOutputVolume
            )
        case .system:
            NotchGeometry.systemDrawerHeight
        case nil:
            0
        }
    }

    private var expandedFrame: NSRect {
        if wantsMirror { return geometry.mirrorFrame }
        return geometry.expandedFrame(extraHeight: height(for: effectiveDrawer))
    }

    private var restingWingWidth: CGFloat {
        if model.isShowingChargeToast {
            return NotchGeometry.chargeToastWingWidth
        }
        if model.colorToastHex != nil {
            return NotchGeometry.colorToastWingWidth
        }
        if model.trackToastTitle != nil {
            return NotchGeometry.trackToastWingWidth
        }
        if timer.shouldShowWing {
            return NotchGeometry.timerWingWidth
        }
        if calendar.wingBadgeText != nil {
            return NotchGeometry.calendarWingWidth
        }
        if awake.isEnabled {
            return NotchGeometry.awakeWingWidth
        }
        if capture.isCameraInUse || capture.isMicrophoneInUse {
            return NotchGeometry.captureWingWidth
        }
        return 0
    }

    /// Moves the panel to the state implied by hover, pin, drag, mirror, drawers, toast and capture inputs.
    private func updatePresentation() {
        let expand = isHovering || isPinnedOpen || model.isDropTargeted
        if !expand && wantsMirror {
            // Leaving the panel closes the mirror and turns the camera off.
            wantsMirror = false
            model.mirror?.stop()
        }
        let wingWidth = restingWingWidth
        let drawer = effectiveDrawer
        let drawerH = height(for: drawer)

        let allowsFocus = expand && !wantsMirror && drawer == .notes
        if panel.allowsKeyFocus != allowsFocus {
            panel.allowsKeyFocus = allowsFocus
            if !allowsFocus && panel.isKeyWindow {
                panel.resignKey()
            }
        }

        guard expand != model.isExpanded
            || wingWidth != model.wingWidth
            || wantsMirror != model.isMirroring
            || drawer != model.activeDrawer
            || drawerH != model.drawerHeight else {
            return
        }

        let target = expand ? expandedFrame : geometry.collapsedFrame(wingWidth: wingWidth)
        let grows = target.width >= panel.frame.width && target.height >= panel.frame.height
        if expand && !model.isExpanded {
            launchAtLogin.refresh()
            shelf.pruneMissing()
            clipboard.pruneExpired()
            bluetooth.refreshIfNeeded()
            calendar.refreshIfAuthorized()
            media.refreshRunningPlayerIfNeeded()
        }

        transitionID += 1
        let id = transitionID
        if grows {
            setPanelFrame(target)
        }
        withAnimation(grows ? Self.growAnimation : Self.shrinkAnimation, completionCriteria: .removed) {
            model.isExpanded = expand
            model.wingWidth = wingWidth
            model.isMirroring = wantsMirror
            model.activeDrawer = drawer
            model.drawerHeight = drawerH
        } completion: { [weak self] in
            guard let self, !grows, id == self.transitionID else { return }
            self.setPanelFrame(target)
        }

        onPresentationChanged()
    }

    /// Resizes the panel and lays SwiftUI out for the new size immediately.
    private func setPanelFrame(_ frame: NSRect) {
        panel.setFrame(frame, display: false)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
    }
}
