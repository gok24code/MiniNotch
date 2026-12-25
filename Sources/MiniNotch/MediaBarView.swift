import SwiftUI

/// Media tab drawer for Apple Music and Spotify with artwork, progress, and quick launch.
struct MediaBarView: View {
    let media: MediaMonitor

    var body: some View {
        Group {
            if let track = media.current {
                playerCard(track)
            } else {
                emptyCard
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 12)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private func playerCard(_ track: MediaMonitor.NowPlaying) -> some View {
        VStack(spacing: 7) {
            HStack(spacing: 9) {
                Button {
                    media.openActivePlayer()
                } label: {
                    Group {
                        if let art = track.artwork {
                            Image(nsImage: art)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill((track.player == .spotify ? Color.green : Color.pink).opacity(0.22))
                                Image(systemName: track.player.symbolName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(track.player == .spotify ? .green : .pink)
                            }
                        }
                    }
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Open \(track.player.rawValue)")

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.58))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 10) {
                    Button {
                        media.previousTrack()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 11.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous track")

                    Button {
                        media.playPause()
                    } label: {
                        Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 14))
                            .frame(width: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(track.isPlaying ? "Pause" : "Play")

                    Button {
                        media.nextTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 11.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next track")
                }
                .foregroundStyle(.white.opacity(0.92))
            }

            if track.duration > 0 {
                HStack(spacing: 6) {
                    Text(MediaMonitor.formatTime(media.displayPosition))
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))

                    GeometryReader { proxy in
                        let fraction = min(max(media.displayPosition / track.duration, 0), 1)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.15))
                            Capsule()
                                .fill(track.player == .spotify ? Color.green : Color.pink)
                                .frame(width: proxy.size.width * fraction)
                        }
                    }
                    .frame(height: 3)

                    Text(MediaMonitor.formatTime(track.duration))
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.5))
                }
                .frame(height: 11)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.08))
        )
    }

    private var emptyCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "music.note")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.55))
            Text("No active track")
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.6))
            Spacer()
            Button("Music") {
                media.launchPlayer(.music)
            }
            .buttonStyle(MediaLauncherPill(tint: .pink.opacity(0.28)))

            Button("Spotify") {
                media.launchPlayer(.spotify)
            }
            .buttonStyle(MediaLauncherPill(tint: .green.opacity(0.28)))
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }
}

private struct MediaLauncherPill: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.65 : 1)))
    }
}
