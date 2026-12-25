import AppKit
import SwiftUI

/// Right-click menu: preferences, mini-tab visibility, global shortcuts, Always Awake, and quit.
struct NotchContextMenu: View {
    @Bindable var settings: AppSettings
    let launchAtLogin: LaunchAtLogin
    let awake: AwakeKeeper
    let onCaptureScreen: () -> Void

    var body: some View {
        Button("Capture Area to Shelf (⌃⌥S)") {
            onCaptureScreen()
        }
        Divider()
        Menu("Always Awake") {
            ForEach(AwakeKeeper.durationOptions, id: \.shortTitle) { mode in
                Button {
                    awake.setDuration(mode)
                } label: {
                    if awake.isEnabled && awake.durationMode == mode {
                        Label(title(for: mode), systemImage: "checkmark")
                    } else {
                        Text(title(for: mode))
                    }
                }
            }
            if awake.isEnabled {
                Divider()
                Button("Turn Off") {
                    awake.setEnabled(false)
                }
            }
        }
        Menu("Top Mini-Tabs") {
            ForEach(AppSettings.ToolbarModule.allCases) { module in
                Toggle(module.title, isOn: Binding(
                    get: { settings.isModuleEnabled(module) },
                    set: { settings.setModule(module, enabled: $0) }
                ))
            }
            if !settings.disabledModules.isEmpty {
                Divider()
                Button("Show All Tabs") {
                    settings.resetModules()
                }
            }
        }
        Divider()
        Picker("Hover Delay", selection: $settings.hoverDelay) {
            ForEach(AppSettings.HoverDelay.allCases) { delay in
                Text(delay.title).tag(delay)
            }
        }
        Picker("Island Size", selection: $settings.islandSize) {
            ForEach(AppSettings.IslandSize.allCases) { size in
                Text(size.title).tag(size)
            }
        }
        Toggle("Clipboard History (24h)", isOn: $settings.clipboardHistoryEnabled)
        Toggle("Global Shortcuts (⌃⌥N/V/S/C/M/A)", isOn: $settings.globalHotKeysEnabled)
        Toggle("Launch at Login", isOn: Binding(
            get: { launchAtLogin.isEnabled },
            set: { launchAtLogin.setEnabled($0) }
        ))
        Divider()
        Button("Quit MiniNotch") {
            NSApp.terminate(nil)
        }
    }

    private func title(for mode: AwakeKeeper.DurationMode) -> String {
        switch mode {
        case .smart: "Smart (Until Tasks Finish)"
        case .minutes(60): "1 Hour"
        case .minutes(let mins): "\(mins) Minutes"
        case .indefinite: "Indefinite"
        }
    }
}
