import SwiftUI

/// Expandable calendar drawer showing upcoming events and one-click meeting join links.
struct CalendarDrawerView: View {
    let calendar: CalendarMonitor

    var body: some View {
        Group {
            switch calendar.accessState {
            case .notDetermined:
                permissionPrompt
            case .denied:
                deniedView
            case .authorized:
                eventsList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 14)
        .padding(.bottom, NotchGeometry.drawerBottomPadding)
        .foregroundStyle(.white)
    }

    private var permissionPrompt: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 16))
                .foregroundStyle(.cyan)
            VStack(alignment: .leading, spacing: 2) {
                Text("Upcoming Meetings")
                    .font(.system(size: 12, weight: .semibold))
                Text("Grant Calendar access to see countdowns and Join links.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer()
            Button("Connect") {
                calendar.requestAccess()
            }
            .buttonStyle(CalendarPillStyle(tint: .cyan.opacity(0.32)))
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }

    private var deniedView: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 15))
                .foregroundStyle(.orange)
            Text("Calendar permission is disabled in System Settings.")
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.75))
            Spacer()
            Button("Open Settings") {
                calendar.openPrivacySettings()
            }
            .buttonStyle(CalendarPillStyle(tint: .white.opacity(0.16)))
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.06))
        )
    }

    @ViewBuilder
    private var eventsList: some View {
        if calendar.upcomingEvents.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.55))
                Text("No upcoming events left today")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(0.05))
            )
        } else {
            ScrollView {
                VStack(spacing: NotchGeometry.calendarRowSpacing) {
                    ForEach(calendar.upcomingEvents) { item in
                        CalendarEventRow(item: item, onJoin: { calendar.joinMeeting(item) })
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

private struct CalendarEventRow: View {
    let item: CalendarMonitor.MeetingItem
    let onJoin: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(CalendarMonitor.color(fromHex: item.accentHex))
                .frame(width: 3, height: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                Text("\(item.timeRangeText) · \(item.calendarTitle)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if item.meetingURL != nil {
                Button("Join", action: onJoin)
                    .buttonStyle(CalendarPillStyle(tint: .cyan.opacity(0.32)))
            } else {
                Button(action: onJoin) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Open in Calendar")
            }
        }
        .padding(.horizontal, 9)
        .frame(height: NotchGeometry.calendarRowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(0.08))
        )
    }
}

private struct CalendarPillStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(configuration.isPressed ? 0.65 : 1)))
    }
}
