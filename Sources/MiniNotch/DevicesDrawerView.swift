import SwiftUI

/// Combined drawer for connected Bluetooth accessory batteries, output volume,
/// and CoreAudio output switching.
struct DevicesDrawerView: View {
    let bluetooth: BluetoothBatteryMonitor
    let audio: AudioControlService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                bluetoothSection
                audioSection
            }
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 14)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private var bluetoothSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("BLUETOOTH BATTERIES")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button {
                    bluetooth.refreshIfNeeded(force: true)
                } label: {
                    Image(systemName: bluetooth.isRefreshing ? "hourglass" : "arrow.clockwise")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Refresh Bluetooth devices")
            }

            if bluetooth.accessories.isEmpty {
                Text("No Bluetooth battery devices detected")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.vertical, 4)
            } else {
                ForEach(bluetooth.accessories) { device in
                    HStack(spacing: 8) {
                        Image(systemName: device.symbolName)
                            .font(.system(size: 12))
                            .frame(width: 18)
                            .foregroundStyle(.white.opacity(0.8))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(device.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                            if let detail = device.detail {
                                Text(detail)
                                    .font(.system(size: 9.5).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.55))
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text("\(device.percent)%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(device.percent <= 20 ? .red : .green)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: device.detail == nil ? 26 : 32)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(0.08))
                    )
                }
            }
        }
    }

    private var audioSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("AUDIO OUTPUT")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.45))

            if audio.canControlOutputVolume {
                HStack(spacing: 8) {
                    Button {
                        audio.toggleOutputMute()
                    } label: {
                        Image(systemName: audio.isOutputMuted || audio.outputVolume <= 0.001
                            ? "speaker.slash.fill"
                            : "speaker.wave.2.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(audio.isOutputMuted ? .red : .white.opacity(0.85))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help(audio.isOutputMuted ? "Unmute output" : "Mute output")

                    Slider(
                        value: Binding(
                            get: { Double(audio.outputVolume) },
                            set: { audio.setOutputVolume(Float32($0)) }
                        ),
                        in: 0...1
                    )
                    .controlSize(.mini)

                    Text("\(Int((audio.outputVolume * 100).rounded()))%")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 32, alignment: .trailing)
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.08))
                )
            }

            ForEach(audio.outputDevices) { device in
                let isSelected = device.id == audio.defaultOutputID
                Button {
                    audio.setDefaultOutput(device.id)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: device.symbolName)
                            .font(.system(size: 12))
                            .frame(width: 18)
                            .foregroundStyle(isSelected ? Color.accentColor : .white.opacity(0.75))
                        Text(device.name)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.white.opacity(isSelected ? 0.16 : 0.08))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
