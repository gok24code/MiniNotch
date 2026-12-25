import Carbon.HIToolbox
import Foundation

/// Global hotkey service built on Carbon `RegisterEventHotKey`.
/// Requires zero Accessibility permissions and adds zero idle CPU overhead.
@MainActor
final class HotKeyService {
    enum Action: UInt32, CaseIterable, Sendable {
        case toggleNotch = 1
        case captureShelf = 2
        case pickColor = 3
        case toggleMic = 4
        case toggleAwake = 5
        case openClipboard = 6

        var keyCode: UInt32 {
            switch self {
            case .toggleNotch: UInt32(kVK_ANSI_N)
            case .captureShelf: UInt32(kVK_ANSI_S)
            case .pickColor: UInt32(kVK_ANSI_C)
            case .toggleMic: UInt32(kVK_ANSI_M)
            case .toggleAwake: UInt32(kVK_ANSI_A)
            case .openClipboard: UInt32(kVK_ANSI_V)
            }
        }

        var modifiers: UInt32 {
            UInt32(controlKey | optionKey)
        }

        var shortcutHint: String {
            switch self {
            case .toggleNotch: "⌃⌥N"
            case .captureShelf: "⌃⌥S"
            case .pickColor: "⌃⌥C"
            case .toggleMic: "⌃⌥M"
            case .toggleAwake: "⌃⌥A"
            case .openClipboard: "⌃⌥V"
            }
        }
    }

    private static let signature: OSType = 0x4D4E4348 // 'MNCH'
    private static var activeInstance: HotKeyService?

    var onAction: ((Action) -> Void)?

    private var eventHandler: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var isEnabled = false

    init() {
        Self.activeInstance = self
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            registerAll()
        } else {
            unregisterAll()
        }
    }

    func shutdown() {
        unregisterAll()
        if let handler = eventHandler {
            RemoveEventHandler(handler)
            eventHandler = nil
        }
        if Self.activeInstance === self {
            Self.activeInstance = nil
        }
    }

    private func registerAll() {
        installHandlerIfNeeded()
        unregisterAll()

        let target = GetApplicationEventTarget()
        for action in Action.allCases {
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.rawValue)
            let status = RegisterEventHotKey(action.keyCode, action.modifiers, hotKeyID, target, 0, &ref)
            if status == noErr, let ref {
                hotKeyRefs.append(ref)
            }
        }
    }

    private func unregisterAll() {
        for ref in hotKeyRefs {
            if let ref {
                UnregisterEventHotKey(ref)
            }
        }
        hotKeyRefs.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.signature == HotKeyService.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let rawID = hotKeyID.id
                Task { @MainActor in
                    if let action = Action(rawValue: rawID) {
                        HotKeyService.activeInstance?.onAction?(action)
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            nil,
            &eventHandler
        )
    }
}
