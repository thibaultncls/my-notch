import EventKit
import SwiftUI

/// Événements d'aujourd'hui et de demain.
struct EventsView: View {
    @Environment(CalendarService.self) private var calendar

    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: .now)
        return [today, Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Calendrier", systemImage: "calendar") {
                calendar.openCalendarApp()
            }

            switch calendar.eventsAccess {
            case .unknown:
                AccessPrompt(text: "Autoriser l'accès au calendrier", action: calendar.requestAccessIfNeeded)
            case .denied:
                AccessPrompt(text: "Accès refusé — ouvrir les réglages") {
                    calendar.openPrivacySettings(for: .event)
                }
            case .granted:
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(days, id: \.self) { day in
                            DaySection(day: day, events: calendar.events(on: day))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct DaySection: View {
    @Environment(CalendarService.self) private var calendar
    let day: Date
    let events: [CalendarService.Event]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Calendar.current.isDateInToday(day) ? "Aujourd'hui" : "Demain")
                .font(.system(size: 10, weight: .bold))
                .textCase(.uppercase)
                .foregroundStyle(.white.opacity(0.4))

            if events.isEmpty {
                Text("Aucun événement")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.35))
            } else {
                ForEach(events) { event in
                    EventRow(event: event)
                        .onTapGesture { calendar.openCalendarApp(at: event.start) }
                }
            }
        }
    }
}

struct EventRow: View {
    let event: CalendarService.Event
    var compact = false
    @State private var isHovering = false

    private var isNow: Bool { !event.isAllDay && event.start <= .now && event.end > .now }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.color)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if isNow {
                        Circle().fill(.green).frame(width: 5, height: 5)
                    }
                    Text(timeText)
                    if let location = event.location, !compact {
                        Text("· \(location)").lineLimit(1)
                    }
                }
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 7).fill(event.color.opacity(isHovering ? 0.22 : 0.12)))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }

    private var timeText: String {
        if event.isAllDay { return "Toute la journée" }
        let start = event.start.formatted(date: .omitted, time: .shortened)
        let end = event.end.formatted(date: .omitted, time: .shortened)
        return "\(start) – \(end)"
    }
}

struct SectionHeader: View {
    let title: String
    let systemImage: String
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(.system(size: 12, weight: .semibold))
            Spacer()
            if let action {
                Button(action: action) {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .help("Ouvrir l'app")
            }
        }
        .foregroundStyle(.white.opacity(0.85))
    }
}

struct AccessPrompt: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(text, systemImage: "lock.open")
                .font(.system(size: 11.5, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Résumé compact pour l'onglet Accueil : prochains événements et nombre de rappels.
struct UpcomingCompactView: View {
    @Environment(CalendarService.self) private var calendar
    @Environment(NotchViewModel.self) private var vm

    private var upcoming: [CalendarService.Event] {
        Array(calendar.events(on: .now).prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Date.now.formatted(.dateTime.day()))
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                VStack(alignment: .leading, spacing: 0) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide)).capitalized)
                        .font(.system(size: 12, weight: .semibold))
                    Text(Date.now.formatted(.dateTime.month(.wide)))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            if calendar.eventsAccess != .granted {
                AccessPrompt(text: "Afficher l'agenda", action: calendar.requestAccessIfNeeded)
            } else if upcoming.isEmpty {
                Text("Rien de prévu aujourd'hui")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.4))
                Spacer(minLength: 0)
            } else {
                ForEach(upcoming) { event in
                    EventRow(event: event, compact: true)
                        .onTapGesture { vm.select(.calendar) }
                }
                Spacer(minLength: 0)
            }

            if calendar.remindersAccess == .granted, !calendar.reminders.isEmpty {
                Button {
                    vm.select(.calendar)
                } label: {
                    Label("\(calendar.reminders.count) rappel\(calendar.reminders.count > 1 ? "s" : "")",
                          systemImage: "checklist")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
