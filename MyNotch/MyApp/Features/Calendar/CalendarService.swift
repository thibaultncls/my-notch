import AppKit
import EventKit
import Observation
import SwiftUI

/// Événements et rappels via EventKit.
@Observable
final class CalendarService {
    enum Access {
        case unknown, granted, denied
    }

    struct Event: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let location: String?
        let color: Color
    }

    nonisolated struct Reminder: Identifiable, Sendable {
        let id: String
        let title: String
        let due: Date?
        let hasTime: Bool
        let color: Color
        var isCompleted: Bool
        var isOverdue: Bool {
            guard let due else { return false }
            return hasTime ? due < .now : due < Calendar.current.startOfDay(for: .now)
        }
    }

    private(set) var eventsAccess: Access = .unknown
    private(set) var remindersAccess: Access = .unknown
    private(set) var events: [Event] = []
    private(set) var reminders: [Reminder] = []

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var refreshTimer: Timer?

    func start() {
        updateAccessStatus()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(storeChanged),
            name: .EKEventStoreChanged,
            object: store
        )
        // Changement de jour, réveil…
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
        requestAccessIfNeeded()
    }

    /// Demande l'accès (appelé à la première ouverture de l'onglet Agenda ou de l'accueil).
    func requestAccessIfNeeded() {
        Task {
            if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
                _ = try? await store.requestFullAccessToEvents()
            }
            if EKEventStore.authorizationStatus(for: .reminder) == .notDetermined {
                _ = try? await store.requestFullAccessToReminders()
            }
            updateAccessStatus()
            refresh()
        }
    }

    private func updateAccessStatus() {
        eventsAccess = Self.access(for: .event)
        remindersAccess = Self.access(for: .reminder)
    }

    private static func access(for type: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: .granted
        case .notDetermined: .unknown
        default: .denied
        }
    }

    @objc private func storeChanged() {
        refresh()
    }

    func refresh() {
        updateAccessStatus()
        if eventsAccess == .granted { loadEvents() }
        if remindersAccess == .granted { loadReminders() }
    }

    // MARK: - Événements

    private func loadEvents() {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        guard let end = calendar.date(byAdding: .day, value: 2, to: start) else { return }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let now = Date()

        let loaded = store.events(matching: predicate)
            .filter { $0.isAllDay || $0.endDate > now }
            .sorted { lhs, rhs in
                // Par jour, journées entières en tête, puis par heure de début.
                let lhsDay = calendar.startOfDay(for: max(lhs.startDate, start))
                let rhsDay = calendar.startOfDay(for: max(rhs.startDate, start))
                if lhsDay != rhsDay { return lhsDay < rhsDay }
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
                return lhs.startDate < rhs.startDate
            }
            .map { event in
                Event(
                    id: event.calendarItemIdentifier + "\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Sans titre",
                    start: event.startDate,
                    end: event.endDate,
                    isAllDay: event.isAllDay,
                    location: event.location.flatMap { $0.isEmpty ? nil : $0 },
                    color: Color(nsColor: event.calendar.color)
                )
            }
        withAnimation(.smooth) { events = loaded }
    }

    func events(on day: Date) -> [Event] {
        events.filter { event in
            let calendar = Calendar.current
            let dayStart = calendar.startOfDay(for: day)
            guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
            return event.start < dayEnd && event.end > dayStart
        }
    }

    // MARK: - Rappels

    private func loadReminders() {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        // Le bloc est appelé sur une file d'EventKit : on n'en extrait que des valeurs simples,
        // puis on revient sur le fil principal pour mettre à jour l'état.
        store.fetchReminders(matching: predicate) { @Sendable [weak self] result in
            let items = Self.makeReminders(from: result ?? [])
            DispatchQueue.main.async {
                withAnimation(.smooth) { self?.reminders = items }
            }
        }
    }

    private nonisolated static func makeReminders(from result: [EKReminder]) -> [Reminder] {
        let items = result.map { reminder -> Reminder in
            let components = reminder.dueDateComponents
            return Reminder(
                id: reminder.calendarItemIdentifier,
                title: reminder.title ?? "Sans titre",
                due: components.flatMap { Calendar.current.date(from: $0) },
                hasTime: components?.hour != nil,
                color: Color(nsColor: reminder.calendar.color),
                isCompleted: reminder.isCompleted
            )
        }
        .sorted { lhs, rhs in
            // Avec échéance d'abord (la plus proche en tête), puis les autres.
            switch (lhs.due, rhs.due) {
            case let (l?, r?): l < r
            case (.some, nil): true
            case (nil, .some): false
            default: lhs.title.localizedCompare(rhs.title) == .orderedAscending
            }
        }
        return Array(items.prefix(50))
    }

    /// Coche (ou décoche) un rappel dans l'app Rappels.
    func toggle(_ reminder: Reminder) {
        guard let item = store.calendarItem(withIdentifier: reminder.id) as? EKReminder else { return }
        item.isCompleted.toggle()
        do {
            try store.save(item, commit: true)
        } catch {
            NSLog("MyNotch: impossible d'enregistrer le rappel (\(error))")
            return
        }
        if let index = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[index].isCompleted = item.isCompleted
        }
        // Laisse l'animation de la coche se jouer avant de retirer la ligne.
        if item.isCompleted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                withAnimation(.smooth) {
                    self?.reminders.removeAll { $0.id == reminder.id && $0.isCompleted }
                }
            }
        }
    }

    // MARK: - Ouvrir les apps

    func openCalendarApp(at date: Date? = nil) {
        if let date, let url = URL(string: "ical://showdate/\(Int(date.timeIntervalSinceReferenceDate))") {
            NSWorkspace.shared.open(url)
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    func openRemindersApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    func openPrivacySettings(for type: EKEntityType) {
        let anchor = type == .event ? "Privacy_Calendars" : "Privacy_Reminders"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}
