import SwiftUI

/// Focus countdown drawer with quick presets and live playback-style controls.
struct TimerDrawerView: View {
    let timer: FocusTimer

    var body: some View {
        VStack(spacing: 8) {
            if timer.isActive {
                activeView
            } else {
                presetsView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 12)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private var presetsView: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: timer.state == .finished ? "checkmark.circle.fill" : "timer")
                    .font(.system(size: 13))
                    .foregroundStyle(timer.state == .finished ? .green : .white.opacity(0.75))
                Text(timer.state == .finished ? "Done!" : "Timer")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(timer.state == .finished ? .green : .white.opacity(0.85))
            }

            Spacer()

            ForEach(FocusTimer.presetsMinutes, id: \.self) { minutes in
                Button {
                    timer.start(minutes: minutes)
                } label: {
                    Text("\(minutes)m")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(.white.opacity(0.12))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }

    private var activeView: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: timer.state == .paused ? "pause.circle.fill" : "timer")
                        .font(.system(size: 12.5))
                        .foregroundStyle(timer.state == .paused ? .yellow : .orange)
                    Text(timer.formattedRemaining)
                        .font(.system(size: 17, weight: .semibold).monospacedDigit())
                }
                ProgressView(value: timer.progress)
                    .tint(.orange)
                    .scaleEffect(y: 0.75)
            }

            Spacer()

            Button {
                timer.addMinutes(5)
            } label: {
                Text("+5m")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.12)))
            }
            .buttonStyle(.plain)

            Button {
                timer.togglePause()
            } label: {
                Image(systemName: timer.state == .paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 11.5))
                    .frame(width: 28, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(timer.state == .paused ? "Resume timer" : "Pause timer")

            Button {
                timer.reset()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel timer")
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }
}
