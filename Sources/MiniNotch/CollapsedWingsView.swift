import SwiftUI

/// Content beside the collapsed notch: charging toast, color HEX toast, track toast,
/// active timer, imminent calendar meeting, Always Awake badge, or capture dots.
struct CollapsedWingsView: View {
    let wingWidth: CGFloat
    let isShowingChargeToast: Bool
    let colorToastHex: String?
    let colorToastColor: Color?
    let trackToastTitle: String?
    let trackToastIsSpotify: Bool
    let battery: BatteryMonitor
    let capture: CaptureDeviceMonitor
    let timer: FocusTimer
    let calendar: CalendarMonitor
    let awake: AwakeKeeper

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(width: wingWidth)
            Spacer(minLength: 0)
            trailing
                .frame(width: wingWidth)
        }
    }

    @ViewBuilder private var leading: some View {
        if isShowingChargeToast {
            Image(systemName: "bolt.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.green)
        } else if let swatch = colorToastColor {
            Circle()
                .fill(swatch)
                .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: 1))
                .frame(width: 11, height: 11)
        } else if trackToastTitle != nil {
            Image(systemName: trackToastIsSpotify ? "dot.radiowaves.left.and.right" : "music.note")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(trackToastIsSpotify ? .green : .pink)
        } else if timer.shouldShowWing {
            HStack(spacing: 5) {
                if capture.isCameraInUse { IndicatorDot(color: .green) }
                Image(systemName: timerSymbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(timerTint)
            }
        } else if calendar.wingBadgeText != nil {
            HStack(spacing: 5) {
                if capture.isCameraInUse { IndicatorDot(color: .green) }
                Image(systemName: "calendar")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(calendar.wingTintColor)
            }
        } else if awake.isEnabled {
            HStack(spacing: 5) {
                if capture.isCameraInUse { IndicatorDot(color: .green) }
                Image(systemName: awake.isLidSleepBlocked ? "laptopcomputer.and.arrow.down" : "cup.and.saucer.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(awake.isLidSleepBlocked ? .cyan : .orange)
            }
        } else if capture.isCameraInUse {
            IndicatorDot(color: .green)
                .accessibilityLabel("Camera in use")
        }
    }

    @ViewBuilder private var trailing: some View {
        if isShowingChargeToast, let snapshot = battery.snapshot {
            Text("\(snapshot.percent)%")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
        } else if let hex = colorToastHex {
            Text(hex)
                .font(.system(size: 10.5, weight: .semibold).monospaced())
                .foregroundStyle(.white)
                .lineLimit(1)
        } else if let trackTitle = trackToastTitle {
            Text(trackTitle)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 4)
        } else if timer.shouldShowWing {
            HStack(spacing: 5) {
                Text(timer.state == .finished ? "Done!" : timer.formattedRemaining)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(timer.state == .finished ? .green : .white)
                    .lineLimit(1)
                if capture.isMicrophoneInUse { IndicatorDot(color: .orange) }
            }
        } else if let meetingBadge = calendar.wingBadgeText {
            HStack(spacing: 5) {
                Text(meetingBadge)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if capture.isMicrophoneInUse { IndicatorDot(color: .orange) }
            }
        } else if let awakeLabel = awake.wingLabel {
            HStack(spacing: 5) {
                Text(awakeLabel)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                if capture.isMicrophoneInUse { IndicatorDot(color: .orange) }
            }
        } else if capture.isMicrophoneInUse {
            IndicatorDot(color: .orange)
                .accessibilityLabel("Microphone in use")
        }
    }

    private var timerSymbol: String {
        switch timer.state {
        case .finished: "checkmark.circle.fill"
        case .paused: "pause.fill"
        case .running, .idle: "timer"
        }
    }

    private var timerTint: Color {
        switch timer.state {
        case .finished: .green
        case .paused: .yellow
        case .running, .idle: .orange
        }
    }
}

private struct IndicatorDot: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }
}
