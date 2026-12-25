import Darwin
import Foundation
import Observation

/// On-demand system telemetry (CPU, RAM, network throughput, thermal state).
/// Sampling runs ONLY while the System drawer is open; idle cost is 0%.
@MainActor
@Observable
final class SystemMonitor {
    private static let sampleInterval: Duration = .seconds(1.5)
    private static let historyCapacity = 24

    private(set) var cpuUsage = 0.0
    private(set) var cpuHistory: [Double] = []
    private(set) var memoryUsage = 0.0
    private(set) var memoryUsedGB = 0.0
    private(set) var memoryTotalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
    private(set) var downBytesPerSec = 0.0
    private(set) var upBytesPerSec = 0.0
    private(set) var thermalState: ProcessInfo.ThermalState = .nominal
    private(set) var uptimeText = ""

    @ObservationIgnored private var isMonitoring = false
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var prevCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    @ObservationIgnored private var prevNetBytes: (rx: UInt64, tx: UInt64, at: ContinuousClock.Instant)?

    func setMonitoring(_ active: Bool) {
        guard active != isMonitoring else { return }
        isMonitoring = active
        if active {
            startLoop()
        } else {
            stopLoop()
        }
    }

    func shutdown() {
        stopLoop()
    }

    var formattedDownSpeed: String {
        Self.formatRate(downBytesPerSec)
    }

    var formattedUpSpeed: String {
        Self.formatRate(upBytesPerSec)
    }

    var thermalLabel: String {
        switch thermalState {
        case .nominal: "Cool"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Throttled"
        @unknown default: "Normal"
        }
    }

    private func startLoop() {
        stopLoop()
        sampleOnce()
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.sampleInterval)
                guard !Task.isCancelled, let self, self.isMonitoring else { return }
                self.sampleOnce()
            }
        }
    }

    private func stopLoop() {
        loopTask?.cancel()
        loopTask = nil
        prevCPUTicks = nil
        prevNetBytes = nil
    }

    private func sampleOnce() {
        if let ticks = Self.readCPUTicks() {
            if let prev = prevCPUTicks {
                let du = ticks.user &- prev.user
                let ds = ticks.system &- prev.system
                let di = ticks.idle &- prev.idle
                let dn = ticks.nice &- prev.nice
                let total = du + ds + di + dn
                if total > 0 {
                    let active = Double(du + ds + dn) / Double(total)
                    cpuUsage = min(max(active, 0), 1)
                    cpuHistory.append(cpuUsage)
                    if cpuHistory.count > Self.historyCapacity {
                        cpuHistory.removeFirst(cpuHistory.count - Self.historyCapacity)
                    }
                }
            }
            prevCPUTicks = ticks
        }

        if let mem = Self.readMemoryUsage(totalBytes: ProcessInfo.processInfo.physicalMemory) {
            memoryUsedGB = mem.usedGB
            memoryTotalGB = mem.totalGB
            memoryUsage = mem.fraction
        }

        let now = ContinuousClock.now
        if let net = Self.readNetworkBytes() {
            if let prev = prevNetBytes {
                let elapsed = prev.at.duration(to: now)
                let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                if seconds > 0.05 {
                    let drx = net.rx >= prev.rx ? Double(net.rx - prev.rx) : 0
                    let dtx = net.tx >= prev.tx ? Double(net.tx - prev.tx) : 0
                    downBytesPerSec = drx / seconds
                    upBytesPerSec = dtx / seconds
                }
            }
            prevNetBytes = (net.rx, net.tx, now)
        }

        thermalState = ProcessInfo.processInfo.thermalState
        uptimeText = Self.formatUptime(ProcessInfo.processInfo.systemUptime)
    }

    // MARK: - Darwin Samplers

    private static func readCPUTicks() -> (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)? {
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var info = host_cpu_load_info_data_t()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return (
            UInt64(info.cpu_ticks.0),
            UInt64(info.cpu_ticks.1),
            UInt64(info.cpu_ticks.2),
            UInt64(info.cpu_ticks.3)
        )
    }

    private static func readMemoryUsage(totalBytes: UInt64) -> (usedGB: Double, totalGB: Double, fraction: Double)? {
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else { return nil }

        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        var vmStats = vm_statistics64_data_t()
        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS, totalBytes > 0 else { return nil }

        let active = UInt64(vmStats.active_count)
        let wired = UInt64(vmStats.wire_count)
        let compressed = UInt64(vmStats.compressor_page_count)
        let usedBytes = (active + wired + compressed) * UInt64(pageSize)
        let totalGB = Double(totalBytes) / 1_073_741_824.0
        let usedGB = min(Double(usedBytes) / 1_073_741_824.0, totalGB)
        return (usedGB, totalGB, min(max(usedGB / totalGB, 0), 1))
    }

    private static func readNetworkBytes() -> (rx: UInt64, tx: UInt64)? {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let first = ifaddrPtr else { return nil }
        defer { freeifaddrs(first) }

        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0,
                  let addr = current.pointee.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_LINK),
                  let rawData = current.pointee.ifa_data
            else { continue }

            let name = String(cString: current.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let data = rawData.assumingMemoryBound(to: if_data.self).pointee
            rx &+= UInt64(data.ifi_ibytes)
            tx &+= UInt64(data.ifi_obytes)
        }
        return (rx, tx)
    }

    private static func formatRate(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_048_576 {
            return String(format: "%.1f MB/s", bytesPerSec / 1_048_576)
        }
        if bytesPerSec >= 1024 {
            return String(format: "%.0f KB/s", bytesPerSec / 1024)
        }
        return String(format: "%.0f B/s", max(bytesPerSec, 0))
    }

    private static func formatUptime(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}
