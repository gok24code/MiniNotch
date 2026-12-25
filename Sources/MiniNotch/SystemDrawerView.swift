import SwiftUI

/// Live CPU, memory, network throughput, and thermal drawer (sampled only while visible).
struct SystemDrawerView: View {
    let system: SystemMonitor

    var body: some View {
        HStack(spacing: 8) {
            cpuCard
            memoryCard
            networkCard
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 14)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private var cpuCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label("CPU", systemImage: "cpu")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text("\(Int((system.cpuUsage * 100).rounded()))%")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(cpuTint)
            }

            HStack(alignment: .bottom, spacing: 2) {
                let samples = paddedHistory
                ForEach(Array(samples.enumerated()), id: \.offset) { _, val in
                    Capsule()
                        .fill(cpuTint.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(3, CGFloat(val) * 26))
                }
            }
            .frame(height: 26, alignment: .bottom)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
    }

    private var memoryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("RAM", systemImage: "memorychip")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text("\(Int((system.memoryUsage * 100).rounded()))%")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.cyan)
            }

            ProgressView(value: system.memoryUsage)
                .tint(.cyan)
                .scaleEffect(y: 0.85)

            Text(String(format: "%.1f / %.0f GB", system.memoryUsedGB, system.memoryTotalGB))
                .font(.system(size: 9.5).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
    }

    private var networkCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("NET", systemImage: "network")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text("\(system.thermalLabel) · \(system.uptimeText)")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }

            HStack(spacing: 4) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.green)
                Text(system.formattedDownSpeed)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .lineLimit(1)
            }

            HStack(spacing: 4) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.orange)
                Text(system.formattedUpSpeed)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(.white.opacity(0.07))
    }

    private var cpuTint: Color {
        if system.cpuUsage >= 0.8 { return .red }
        if system.cpuUsage >= 0.5 { return .orange }
        return .green
    }

    private var paddedHistory: [Double] {
        let count = 16
        let tail = system.cpuHistory.suffix(count)
        if tail.count >= count { return Array(tail) }
        return Array(repeating: 0.05, count: count - tail.count) + tail
    }
}
