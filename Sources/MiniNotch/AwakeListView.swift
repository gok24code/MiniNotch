import SwiftUI

/// Always Awake drawer: power switch, duration presets, lid-closed status badge, and active busy apps.
struct AwakeListView: View {
    let awake: AwakeKeeper

    var body: some View {
        VStack(spacing: 6) {
            controlsBar

            if !awake.isEnabled {
                Text("Always Awake is off — turn on or pick a duration")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if awake.activeTasks.isEmpty {
                Text(emptyMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: NotchGeometry.awakeRowSpacing) {
                        ForEach(awake.activeTasks) { item in
                            AwakeRow(item: item)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 12)
        .padding(.bottom, NotchGeometry.awakeListBottomPadding)
        .foregroundStyle(.white)
    }

    private var controlsBar: some View {
        HStack(spacing: 5) {
            Toggle("Always Awake", isOn: Binding(
                get: { awake.isEnabled },
                set: { awake.setEnabled($0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)

            ForEach(AwakeKeeper.durationOptions, id: \.shortTitle) { option in
                let isSelected = awake.isEnabled && awake.durationMode == option
                Button {
                    awake.setDuration(option)
                } label: {
                    Text(option.shortTitle)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(isSelected ? Color.orange.opacity(0.35) : .white.opacity(0.1))
                        )
                }
                .buttonStyle(.plain)
            }

            if let remaining = awake.formattedRemaining {
                Text(remaining)
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.orange)
            }

            Spacer()

            if awake.isLidSleepBlocked {
                HStack(spacing: 3) {
                    Image(systemName: "laptopcomputer.and.arrow.down")
                        .font(.system(size: 9))
                    Text("Lid")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(.cyan)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Capsule().fill(.cyan.opacity(0.16)))
                .help("System stays awake even if the lid is closed")
            }
        }
        .frame(height: NotchGeometry.awakeHeaderHeight)
    }

    private var emptyMessage: String {
        switch awake.durationMode {
        case .smart: "Looking for active tasks…"
        case .minutes: "Timed Always Awake active"
        case .indefinite: "Indefinite Always Awake active"
        }
    }
}

private struct AwakeRow: View {
    let item: ActivityItem

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let icon = item.icon {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: "gearshape.fill").resizable().scaledToFit().padding(3)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(width: 20, height: 20)

            Text(item.name)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(item.reasons.map(\.label).joined(separator: " · "))
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: NotchGeometry.awakeRowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(0.08))
        )
    }
}
