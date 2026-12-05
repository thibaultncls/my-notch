import EventKit
import SwiftUI

/// Rappels non terminés, cochables.
struct RemindersView: View {
    @Environment(CalendarService.self) private var calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Rappels", systemImage: "checklist") {
                calendar.openRemindersApp()
            }

            switch calendar.remindersAccess {
            case .unknown:
                AccessPrompt(text: "Autoriser l'accès aux rappels", action: calendar.requestAccessIfNeeded)
            case .denied:
                AccessPrompt(text: "Accès refusé — ouvrir les réglages") {
                    calendar.openPrivacySettings(for: .reminder)
                }
            case .granted:
                if calendar.reminders.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 22))
                            .symbolEffect(.bounce, options: .nonRepeating)
                        Text("Tout est fait")
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(calendar.reminders) { reminder in
                                ReminderRow(reminder: reminder) {
                                    calendar.toggle(reminder)
                                }
                                .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .move(edge: .leading))))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.never)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ReminderRow: View {
    let reminder: CalendarService.Reminder
    let onToggle: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(reminder.isCompleted ? reminder.color : .white.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: reminder.isCompleted)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text(reminder.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .strikethrough(reminder.isCompleted)
                    .foregroundStyle(.white.opacity(reminder.isCompleted ? 0.4 : 0.95))
                    .lineLimit(2)
                if let due = reminder.due {
                    Text(dueText(due))
                        .font(.system(size: 10.5))
                        .foregroundStyle(reminder.isOverdue ? .red.opacity(0.9) : .white.opacity(0.5))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(isHovering ? 0.07 : 0)))
        .onHover { isHovering = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: reminder.isCompleted)
    }

    private func dueText(_ date: Date) -> String {
        let calendar = Calendar.current
        let time = reminder.hasTime ? " " + date.formatted(date: .omitted, time: .shortened) : ""
        if calendar.isDateInToday(date) { return "Aujourd'hui" + time }
        if calendar.isDateInTomorrow(date) { return "Demain" + time }
        if calendar.isDateInYesterday(date) { return "Hier" + time }
        return date.formatted(.dateTime.day().month(.abbreviated)) + time
    }
}
