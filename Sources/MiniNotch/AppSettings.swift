import CoreGraphics
import Foundation
import Observation

/// User preferences shown in the context menu, persisted in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    enum HoverDelay: String, CaseIterable, Identifiable {
        case off, short, long

        var id: Self { self }
        var title: String {
            switch self {
            case .off: "Off"
            case .short: "Short"
            case .long: "Long"
            }
        }
        var duration: Duration {
            switch self {
            case .off: .zero
            case .short: .milliseconds(150)
            case .long: .milliseconds(350)
            }
        }
    }

    enum IslandSize: String, CaseIterable, Identifiable {
        case small, medium, large

        var id: Self { self }
        var title: String {
            switch self {
            case .small: "Small"
            case .medium: "Medium"
            case .large: "Large"
            }
        }
        var width: CGFloat {
            switch self {
            case .small: 90
            case .medium: 110
            case .large: 150
            }
        }
    }

    enum ToolbarModule: String, CaseIterable, Identifiable, Sendable {
        case airDrop
        case shelf
        case clipboard
        case media
        case timer
        case calendar
        case awake

        var id: Self { self }

        var title: String {
            switch self {
            case .airDrop: "AirDrop"
            case .shelf: "File Shelf"
            case .clipboard: "Clipboard History"
            case .media: "Media Player"
            case .timer: "Focus Timer"
            case .calendar: "Calendar"
            case .awake: "Always Awake"
            }
        }
    }

    private enum Key {
        static let hoverDelay = "hoverDelay"
        static let islandSize = "islandSize"
        static let disabledModules = "disabledMiniTabModules"
        static let globalHotKeysEnabled = "globalHotKeysEnabled"
        static let clipboardHistoryEnabled = "clipboardHistoryEnabled"
    }

    var hoverDelay: HoverDelay {
        didSet { defaults.set(hoverDelay.rawValue, forKey: Key.hoverDelay) }
    }

    var islandSize: IslandSize {
        didSet {
            defaults.set(islandSize.rawValue, forKey: Key.islandSize)
            onIslandSizeChange?()
        }
    }

    private(set) var disabledModules: Set<ToolbarModule> {
        didSet {
            defaults.set(disabledModules.map(\.rawValue).sorted(), forKey: Key.disabledModules)
            onLayoutSettingChange?()
        }
    }

    var globalHotKeysEnabled: Bool {
        didSet {
            defaults.set(globalHotKeysEnabled, forKey: Key.globalHotKeysEnabled)
            onHotKeySettingChange?()
        }
    }

    var clipboardHistoryEnabled: Bool {
        didSet {
            defaults.set(clipboardHistoryEnabled, forKey: Key.clipboardHistoryEnabled)
            onClipboardSettingChange?()
        }
    }

    /// Island geometry lives in the window controllers, so they must re-layout.
    @ObservationIgnored var onIslandSizeChange: (() -> Void)?
    @ObservationIgnored var onLayoutSettingChange: (() -> Void)?
    @ObservationIgnored var onHotKeySettingChange: (() -> Void)?
    @ObservationIgnored var onClipboardSettingChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hoverDelay = defaults.string(forKey: Key.hoverDelay).flatMap(HoverDelay.init) ?? .off
        islandSize = defaults.string(forKey: Key.islandSize).flatMap(IslandSize.init) ?? .medium
        let savedDisabled = defaults.stringArray(forKey: Key.disabledModules) ?? []
        disabledModules = Set(savedDisabled.compactMap(ToolbarModule.init))
        if defaults.object(forKey: Key.globalHotKeysEnabled) == nil {
            globalHotKeysEnabled = true
        } else {
            globalHotKeysEnabled = defaults.bool(forKey: Key.globalHotKeysEnabled)
        }
        if defaults.object(forKey: Key.clipboardHistoryEnabled) == nil {
            clipboardHistoryEnabled = true
        } else {
            clipboardHistoryEnabled = defaults.bool(forKey: Key.clipboardHistoryEnabled)
        }
    }

    func isModuleEnabled(_ module: ToolbarModule) -> Bool {
        !disabledModules.contains(module)
    }

    func setModule(_ module: ToolbarModule, enabled: Bool) {
        if enabled {
            disabledModules.remove(module)
        } else {
            disabledModules.insert(module)
        }
    }

    func resetModules() {
        disabledModules.removeAll()
    }
}
