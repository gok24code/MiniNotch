import AppKit

/// Keeps one `NotchWindowController` per connected screen and shares the
/// monitors, settings and services across all displays.
@MainActor
final class ScreenCoordinator {
    private let battery = BatteryMonitor()
    private let capture = CaptureDeviceMonitor()
    private let awake = AwakeKeeper()
    private let shelf = FileShelfStore()
    private let clipboard = ClipboardHistoryStore()
    private let timer = FocusTimer()
    private let calendar = CalendarMonitor()
    private let notes = NotesStore()
    private let system = SystemMonitor()
    private let colorPicker = ColorPickerService()
    private let audio = AudioControlService()
    private let bluetooth = BluetoothBatteryMonitor()
    private let media = MediaMonitor()
    private let screenCapture = ScreenCaptureService()
    private let hotKeys = HotKeyService()
    private let settings = AppSettings()
    private let launchAtLogin = LaunchAtLogin()
    private var controllers: [CGDirectDisplayID: NotchWindowController] = [:]

    init() {
        battery.onPowerConnected = { [weak self] in
            self?.controllers.values.forEach { $0.showChargeToast() }
        }
        colorPicker.onPicked = { [weak self] hex, color in
            self?.controllers.values.forEach { $0.showColorToast(hex: hex, color: color) }
        }
        media.onTrackToast = { [weak self] track in
            self?.controllers.values.forEach { $0.showTrackToast(track) }
        }

        let notifyStateChange: @MainActor () -> Void = { [weak self] in
            self?.controllers.values.forEach { $0.stateDidChange() }
        }
        capture.onChange = notifyStateChange
        awake.onChange = notifyStateChange
        shelf.onChange = notifyStateChange
        clipboard.onChange = notifyStateChange
        timer.onChange = notifyStateChange
        calendar.onChange = notifyStateChange
        notes.onChange = notifyStateChange
        audio.onChange = notifyStateChange
        bluetooth.onChange = notifyStateChange
        media.onChange = notifyStateChange

        settings.onIslandSizeChange = { [weak self] in
            self?.syncWithScreens()
        }
        settings.onLayoutSettingChange = { [weak self] in
            self?.syncWithScreens()
        }
        settings.onHotKeySettingChange = { [weak self] in
            guard let self else { return }
            self.hotKeys.setEnabled(self.settings.globalHotKeysEnabled)
        }
        settings.onClipboardSettingChange = { [weak self] in
            guard let self else { return }
            self.clipboard.setEnabled(self.settings.clipboardHistoryEnabled)
        }

        hotKeys.onAction = { [weak self] action in
            self?.handleHotKey(action)
        }
        hotKeys.setEnabled(settings.globalHotKeysEnabled)
        clipboard.setEnabled(settings.clipboardHistoryEnabled)

        syncWithScreens()
    }

    func shutdown() {
        hotKeys.shutdown()
        clipboard.shutdown()
        system.shutdown()
        calendar.shutdown()
        media.shutdown()
        awake.shutdown()
        timer.shutdown()
    }

    /// Adds panels for new screens, updates existing ones and removes panels of disconnected screens.
    func syncWithScreens() {
        var next: [CGDirectDisplayID: NotchWindowController] = [:]

        for screen in NSScreen.screens {
            guard let id = screen.displayID else { continue }
            if let existing = controllers.removeValue(forKey: id) {
                existing.update(screen: screen)
                next[id] = existing
            } else {
                next[id] = NotchWindowController(
                    screen: screen,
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
                    onCaptureScreen: { [weak self] in self?.captureToShelf() },
                    onPresentationChanged: { [weak self] in self?.syncTransientSamplers() }
                )
            }
        }

        for removed in controllers.values {
            removed.close()
        }
        controllers = next
        syncTransientSamplers()
    }

    private func syncTransientSamplers() {
        let anyMediaOpen = controllers.values.contains { $0.isMediaDrawerOpen }
        let anySystemOpen = controllers.values.contains { $0.isSystemDrawerOpen }
        media.setPanelExpanded(anyMediaOpen)
        system.setMonitoring(anySystemOpen)
    }

    private func captureToShelf() {
        screenCapture.captureToShelf { [weak self] url in
            guard let self else { return }
            self.shelf.add([url])
            self.activeController()?.openShelfDrawerPinned()
        }
    }

    private func handleHotKey(_ action: HotKeyService.Action) {
        switch action {
        case .toggleNotch:
            activeController()?.togglePinnedExpansion()
        case .captureShelf:
            captureToShelf()
        case .pickColor:
            colorPicker.pickColor()
        case .toggleMic:
            audio.toggleMicMute()
        case .toggleAwake:
            awake.toggle()
        case .openClipboard:
            activeController()?.openClipboardDrawerPinned()
        }
    }

    private func activeController() -> NotchWindowController? {
        let mousePoint = NSEvent.mouseLocation
        if let hoveredScreen = NSScreen.screens.first(where: { $0.frame.contains(mousePoint) }),
           let id = hoveredScreen.displayID,
           let controller = controllers[id] {
            return controller
        }
        if let mainID = NSScreen.main?.displayID, let controller = controllers[mainID] {
            return controller
        }
        return controllers.values.first
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
