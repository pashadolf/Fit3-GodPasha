import Foundation
import EventKit
import Fit3Kit
import Combine

/// Reads today's iOS Calendar events via EventKit for SAP Service 8 (`SapService.calendar`).
@MainActor
final class CalendarService: ObservableObject {
    static let shared = CalendarService()

    @Published private(set) var isAuthorized: Bool = false
    @Published private(set) var todayEventCount: Int = 0
    @Published private(set) var lastSyncSummary: String = "Not synced yet"

    private let store = EKEventStore()
    private var observerRegistered = false

    private init() {
        refreshAuthorizationStatus()
    }

    func refreshAuthorizationStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, *) {
            isAuthorized = (status == .fullAccess || status == .authorized)
        } else {
            isAuthorized = (status == .authorized)
        }
        if isAuthorized {
            registerStoreObserver()
        }
    }

    func requestAccess() async -> Bool {
        do {
            let granted: Bool
            if #available(iOS 17.0, *) {
                granted = try await store.requestFullAccessToEvents()
            } else {
                granted = try await store.requestAccess(to: .event)
            }
            isAuthorized = granted
            if granted {
                registerStoreObserver()
                let count = todayEvents().count
                lastSyncSummary = "\(count) event(s) today"
            } else {
                lastSyncSummary = "Calendar access denied"
            }
            return granted
        } catch {
            lastSyncSummary = "Calendar error: \(error.localizedDescription)"
            return false
        }
    }

    func todayEvents() -> [CalendarCodec.CalendarEvent] {
        refreshAuthorizationStatus()
        guard isAuthorized else { return [] }

        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return [] }

        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .prefix(25)
            .map { ev in
                CalendarCodec.CalendarEvent(
                    id: ev.eventIdentifier ?? UUID().uuidString,
                    title: ev.title ?? "Event",
                    location: ev.location,
                    startDate: ev.startDate,
                    endDate: ev.endDate,
                    isAllDay: ev.isAllDay
                )
            }

        todayEventCount = events.count
        lastSyncSummary = "Synced \(events.count) event(s)"
        return events
    }

    private func registerStoreObserver() {
        guard !observerRegistered else { return }
        observerRegistered = true
        NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { _ in
            Task { @MainActor in
                BandManager.shared.notifyCalendarChanged()
            }
        }
    }
}
