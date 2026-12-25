import AppKit
import EventKit
import Foundation
import Observation
import SwiftUI

/// Event-driven calendar monitor powered by EventKit.
/// Stays completely idle unless authorized, waking only on store changes or
/// an imminent meeting within the wing countdown window.
@MainActor
@Observable
final class CalendarMonitor {
    struct MeetingItem: Identifiable, Equatable, Sendable {
        let id: String
        let title: String
        let startDate: Date
        let endDate: Date
        let isAllDay: Bool
        let calendarTitle: String
        let accentHex: UInt32
        let meetingURL: URL?

        var timeRangeText: String {
            if isAllDay { return "All Day" }
            let start = startDate.formatted(date: .omitted, time: .shortened)
            let end = endDate.formatted(date: .omitted, time: .shortened)
            return "\(start) – \(end)"
        }
    }

    enum AccessState: Equatable {
        case notDetermined, authorized, denied
    }

    private static let wingLeadTime: TimeInterval = 15 * 60
    private static let wingOngoingGrace: TimeInterval = 5 * 60

    private(set) var accessState: AccessState = .notDetermined
    private(set) var upcomingEvents: [MeetingItem] = []
    private(set) var wingBadgeText: String?
    private(set) var wingTintColor: Color = .cyan

    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var storeObserver: NSObjectProtocol?
    @ObservationIgnored private var wakeTask: Task<Void, Never>?

    init() {
        syncAuthorizationState()
        if accessState == .authorized {
            observeStoreChanges()
            refreshEvents()
        }
    }

    func requestAccess() {
        syncAuthorizationState()
        guard accessState == .notDetermined else {
            if accessState == .denied {
                openPrivacySettings()
            } else {
                refreshEvents()
            }
            return
        }

        store.requestFullAccessToEvents { [weak self] granted, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.syncAuthorizationState()
                if granted || self.accessState == .authorized {
                    self.observeStoreChanges()
                    self.refreshEvents()
                }
                self.onChange?()
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func refreshIfAuthorized() {
        syncAuthorizationState()
        guard accessState == .authorized else { return }
        observeStoreChanges()
        refreshEvents()
    }

    func joinMeeting(_ item: MeetingItem) {
        if let url = item.meetingURL {
            NSWorkspace.shared.open(url)
        } else if let calURL = URL(string: "ical://") {
            NSWorkspace.shared.open(calURL)
        }
    }

    func shutdown() {
        wakeTask?.cancel()
        wakeTask = nil
        if let storeObserver {
            NotificationCenter.default.removeObserver(storeObserver)
            self.storeObserver = nil
        }
    }

    // MARK: - EventKit Loading

    private func syncAuthorizationState() {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess, .writeOnly:
            accessState = .authorized
        case .notDetermined:
            accessState = .notDetermined
        case .denied, .restricted:
            accessState = .denied
        @unknown default:
            accessState = .denied
        }
    }

    private func observeStoreChanges() {
        guard storeObserver == nil else { return }
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshEvents()
            }
        }
    }

    private func refreshEvents() {
        guard accessState == .authorized else {
            upcomingEvents = []
            wingBadgeText = nil
            wakeTask?.cancel()
            return
        }

        let now = Date()
        let startWindow = now.addingTimeInterval(-Self.wingOngoingGrace)
        let endOfTomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))
            ?? now.addingTimeInterval(24 * 3600)
        let endWindow = max(endOfTomorrow, now.addingTimeInterval(12 * 3600))

        let predicate = store.predicateForEvents(withStart: startWindow, end: endWindow, calendars: nil)
        let rawEvents = store.events(matching: predicate)
            .filter { $0.endDate > now && $0.status != .canceled }
            .sorted {
                if $0.isAllDay != $1.isAllDay { return !$0.isAllDay }
                return $0.startDate < $1.startDate
            }

        let mapped: [MeetingItem] = rawEvents.prefix(6).map { event in
            let title = (event.title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                ?? "Untitled Event"
            let url = Self.extractMeetingURL(from: event)
            let hex = Self.rgbHex(from: event.calendar.cgColor)
            return MeetingItem(
                id: event.eventIdentifier ?? "\(title)-\(event.startDate.timeIntervalSince1970)",
                title: title,
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                calendarTitle: event.calendar.title,
                accentHex: hex,
                meetingURL: url
            )
        }

        let oldEvents = upcomingEvents
        let oldWing = wingBadgeText
        upcomingEvents = mapped
        updateWingStatus(now: now)
        scheduleNextWake(now: now)

        if oldEvents != upcomingEvents || oldWing != wingBadgeText {
            onChange?()
        }
    }

    private func updateWingStatus(now: Date) {
        guard let next = upcomingEvents.first(where: { !$0.isAllDay }) else {
            wingBadgeText = nil
            return
        }

        let secondsUntilStart = next.startDate.timeIntervalSince(now)
        if secondsUntilStart <= Self.wingLeadTime && secondsUntilStart > 0 {
            let mins = max(1, Int(ceil(secondsUntilStart / 60)))
            wingBadgeText = "\(mins)m"
            wingTintColor = Self.color(fromHex: next.accentHex)
        } else if secondsUntilStart <= 0 && now.timeIntervalSince(next.startDate) <= Self.wingOngoingGrace {
            wingBadgeText = "Now"
            wingTintColor = Self.color(fromHex: next.accentHex)
        } else {
            wingBadgeText = nil
        }
    }

    private func scheduleNextWake(now: Date) {
        wakeTask?.cancel()
        wakeTask = nil

        guard let next = upcomingEvents.first(where: { !$0.isAllDay }) else { return }

        let delay: TimeInterval
        let secondsUntilStart = next.startDate.timeIntervalSince(now)
        if secondsUntilStart > Self.wingLeadTime {
            delay = (secondsUntilStart - Self.wingLeadTime) + 1
        } else if secondsUntilStart > 0 {
            // Refresh once per minute while inside the 15-minute lead window.
            let remainder = secondsUntilStart.truncatingRemainder(dividingBy: 60)
            delay = max(1, remainder > 0.5 ? remainder : 60)
        } else {
            let sinceStart = now.timeIntervalSince(next.startDate)
            if sinceStart < Self.wingOngoingGrace {
                delay = (Self.wingOngoingGrace - sinceStart) + 1
            } else {
                delay = max(1, next.endDate.timeIntervalSince(now) + 1)
            }
        }

        let clamped = min(max(delay, 1), 12 * 3600)
        wakeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(clamped))
            guard !Task.isCancelled, let self else { return }
            self.refreshEvents()
        }
    }

    // MARK: - Helpers

    private static func extractMeetingURL(from event: EKEvent) -> URL? {
        if let url = event.url, isMeetingURL(url) { return url }

        let candidates = [event.location, event.notes].compactMap { $0 }
        guard !candidates.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return event.url }

        for text in candidates {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in detector.matches(in: text, options: [], range: range) {
                if let url = match.url, isMeetingURL(url) {
                    return url
                }
            }
        }
        return event.url
    }

    private static func isMeetingURL(_ url: URL) -> Bool {
        let host = (url.host ?? "").lowercased()
        let meetingHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com"]
        if meetingHosts.contains(where: { host.contains($0) }) { return true }
        return url.scheme?.lowercased() == "facetime"
    }

    private static func rgbHex(from cgColor: CGColor?) -> UInt32 {
        guard let cgColor,
              let converted = cgColor.converted(to: CGColorSpaceCreateDeviceRGB(), intent: .defaultIntent, options: nil),
              let components = converted.components,
              components.count >= 3
        else { return 0x38D2FF }

        let r = UInt32((min(max(components[0], 0), 1) * 255).rounded())
        let g = UInt32((min(max(components[1], 0), 1) * 255).rounded())
        let b = UInt32((min(max(components[2], 0), 1) * 255).rounded())
        return (r << 16) | (g << 8) | b
    }

    static func color(fromHex hex: UInt32) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}
