import Foundation
import IOKit
import Observation

/// Reads battery levels of connected Bluetooth peripherals on demand (never polls while collapsed).
/// Combines instant IOKit HID queries (mouse/keyboard/trackpad) with throttled `system_profiler`
/// queries for AirPods and Bluetooth headsets.
@MainActor
@Observable
final class BluetoothBatteryMonitor {
    struct Accessory: Identifiable, Equatable, Sendable {
        let id: String
        let name: String
        let percent: Int
        let detail: String?
        let symbolName: String
    }

    private static let refreshCooldown: Duration = .seconds(20)

    private(set) var accessories: [Accessory] = []
    private(set) var isRefreshing = false

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var lastProfilerRun: ContinuousClock.Instant?
    @ObservationIgnored private var activeRefreshTask: Task<Void, Never>?

    init() {
        accessories = Self.readHIDBatteries()
    }

    /// Updates instant HID peripherals immediately, and refreshes full Bluetooth list if stale.
    func refreshIfNeeded(force: Bool = false) {
        let hid = Self.readHIDBatteries()
        mergeAndPublish(hid: hid, bluetooth: nil)

        if !force, let last = lastProfilerRun, ContinuousClock.now - last < Self.refreshCooldown {
            return
        }
        guard activeRefreshTask == nil else { return }

        isRefreshing = true
        activeRefreshTask = Task { [weak self] in
            let bt = await Self.readSystemProfilerBluetooth()
            guard let self else { return }
            self.lastProfilerRun = .now
            self.isRefreshing = false
            self.activeRefreshTask = nil
            self.mergeAndPublish(hid: Self.readHIDBatteries(), bluetooth: bt)
        }
    }

    private func mergeAndPublish(hid: [Accessory], bluetooth: [Accessory]?) {
        var combined: [Accessory]
        if let bluetooth {
            var seenNames = Set(bluetooth.map { $0.name.lowercased() })
            combined = bluetooth
            for item in hid where seenNames.insert(item.name.lowercased()).inserted {
                combined.append(item)
            }
        } else {
            // Keep previously fetched AirPods/headsets while refreshing HID values in place.
            var map = Dictionary(uniqueKeysWithValues: accessories.map { ($0.name.lowercased(), $0) })
            for item in hid {
                map[item.name.lowercased()] = item
            }
            combined = Array(map.values)
        }
        combined.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if combined != accessories {
            accessories = combined
            onChange?()
        }
    }

    // MARK: - Instant IOKit HID Query

    private static func readHIDBatteries() -> [Accessory] {
        guard let matching = IOServiceMatching("AppleDeviceManagementHIDEventService") else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var results: [Accessory] = []
        var seen = Set<String>()
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var unmanagedProps: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &unmanagedProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = unmanagedProps?.takeRetainedValue() as? [String: Any],
                  let percent = dict["BatteryPercent"] as? Int,
                  let product = dict["Product"] as? String
            else { continue }

            let transport = (dict["Transport"] as? String) ?? ""
            guard transport.localizedCaseInsensitiveContains("Bluetooth") else { continue }

            let address = (dict["DeviceAddress"] as? String) ?? product
            guard seen.insert(address).inserted else { continue }

            results.append(Accessory(
                id: "hid:\(address)",
                name: product,
                percent: min(max(percent, 0), 100),
                detail: nil,
                symbolName: symbol(forName: product, minorType: nil)
            ))
        }
        return results
    }

    // MARK: - On-demand System Profiler Query (AirPods / Headsets)

    private static func readSystemProfilerBluetooth() async -> [Accessory] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
                process.arguments = ["SPBluetoothDataType", "-json"]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: [])
                    return
                }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else {
                    continuation.resume(returning: [])
                    return
                }
                continuation.resume(returning: parseBluetoothJSON(data))
            }
        }
    }

    nonisolated private static func parseBluetoothJSON(_ data: Data) -> [Accessory] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["SPBluetoothDataType"] as? [[String: Any]]
        else { return [] }

        var accessories: [Accessory] = []
        for entry in entries {
            guard let connected = entry["device_connected"] as? [[String: Any]] else { continue }
            for deviceWrapper in connected {
                for (name, rawProps) in deviceWrapper {
                    guard let props = rawProps as? [String: Any] else { continue }
                    let main = parsePercent(props["device_batteryLevelMain"])
                    let left = parsePercent(props["device_batteryLevelLeft"])
                    let right = parsePercent(props["device_batteryLevelRight"])
                    let caseLevel = parsePercent(props["device_batteryLevelCase"])

                    let primary = [left, right, main].compactMap { $0 }.min() ?? caseLevel
                    guard let percent = primary else { continue }

                    var parts: [String] = []
                    if let left { parts.append("L \(left)%") }
                    if let right { parts.append("R \(right)%") }
                    if let caseLevel { parts.append("Case \(caseLevel)%") }
                    let detail = parts.isEmpty ? nil : parts.joined(separator: " · ")

                    let minorType = props["device_minorType"] as? String
                    let address = (props["device_address"] as? String) ?? name
                    accessories.append(Accessory(
                        id: "bt:\(address)",
                        name: name,
                        percent: min(max(percent, 0), 100),
                        detail: detail,
                        symbolName: symbol(forName: name, minorType: minorType)
                    ))
                }
            }
        }
        return accessories
    }

    nonisolated private static func parsePercent(_ value: Any?) -> Int? {
        if let intVal = value as? Int { return intVal }
        guard let str = value as? String else { return nil }
        let digits = str.filter(\.isNumber)
        return Int(digits)
    }

    nonisolated private static func symbol(forName name: String, minorType: String?) -> String {
        let lower = "\(name) \(minorType ?? "")".lowercased()
        if lower.contains("airpods pro") { return "airpodspro" }
        if lower.contains("airpods max") { return "airpodsmax" }
        if lower.contains("airpods") { return "airpods" }
        if lower.contains("headphone") || lower.contains("headset") || lower.contains("beats") { return "headphones" }
        if lower.contains("mouse") { return "computermouse" }
        if lower.contains("keyboard") { return "keyboard" }
        if lower.contains("trackpad") { return "rectangle.and.hand.point.up.left" }
        if lower.contains("gamepad") || lower.contains("controller") { return "gamecontroller" }
        return "wave.3.right"
    }
}
