import SwiftUI
import SwiftData
import UIKit

enum Theme {
    static let accent = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.55, green: 0.76, blue: 0.66, alpha: 1)
            : UIColor(red: 0.24, green: 0.42, blue: 0.35, alpha: 1)
    })
    static let due = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.91, green: 0.56, blue: 0.48, alpha: 1)
            : UIColor(red: 0.66, green: 0.27, blue: 0.18, alpha: 1)
    })

    /// Green right after a catch-up (1), through amber halfway, to red when it's time to check in (0).
    static func warmth(_ value: Double) -> Color {
        typealias RGB = (r: Double, g: Double, b: Double)
        return Color(uiColor: UIColor { trait in
            let dark = trait.userInterfaceStyle == .dark
            let green: RGB = dark ? (0.42, 0.80, 0.56) : (0.18, 0.56, 0.36)
            let amber: RGB = dark ? (0.96, 0.76, 0.32) : (0.88, 0.62, 0.10)
            let red: RGB = dark ? (0.95, 0.45, 0.38) : (0.80, 0.24, 0.16)
            let w = min(max(value, 0), 1)
            let (from, to, t) = w < 0.5 ? (red, amber, w * 2) : (amber, green, w * 2 - 1)
            return UIColor(red: from.r + (to.r - from.r) * t,
                           green: from.g + (to.g - from.g) * t,
                           blue: from.b + (to.b - from.b) * t, alpha: 1)
        })
    }
}

/// Initials inside a ring that drains as time passes since your last catch-up,
/// fading from green through amber to red. When it's time to reach out, it turns dashed.
struct WarmthAvatar: View {
    let person: Person
    var size: CGFloat = 44

    var body: some View {
        let hasRing = person.cadenceDays > 0
        let color = Theme.warmth(person.warmth)
        let width = max(3, size * 0.055)
        ZStack {
            if hasRing {
                if person.nudgeDue {
                    Circle().stroke(color, style: StrokeStyle(lineWidth: width, dash: [width, width * 1.2]))
                } else {
                    Circle().stroke(color.opacity(0.25), lineWidth: width)
                    Circle()
                        .trim(from: 0, to: max(0.01, person.warmth))
                        .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            Circle()
                .fill(Color(hue: person.hue, saturation: 0.28, brightness: 0.93))
                .padding(hasRing ? size * 0.12 : size * 0.04)
            Text(person.initials)
                .font(.system(size: size * 0.34, weight: .regular, design: .serif))
                .foregroundStyle(Color(hue: person.hue, saturation: 0.55, brightness: 0.35))
        }
        .frame(width: size, height: size)
        .padding(1.5)
        .accessibilityHidden(true)
    }
}

/// How long it's been since you caught up, and when to check in next.
struct LastContactCard: View {
    let person: Person

    var body: some View {
        let days = person.daysSinceContact
        let tint = person.cadenceDays > 0 ? Theme.warmth(person.warmth) : Theme.accent
        VStack(alignment: .leading, spacing: 2) {
            if person.lastContact == nil {
                Text("No catch-ups yet").font(.system(.title2, design: .serif))
            } else {
                Text(days < 2 ? Day.ago(days).capitalizedFirst : Day.span(days))
                    .font(.system(.title, design: .serif))
                Text(days < 2 ? "was your last catch-up" : "since you last caught up")
                    .foregroundStyle(.secondary)
            }
            if let next = person.nextCheckIn {
                let left = Day.between(.now, next)
                Text(left <= 0
                     ? "It's time to reach out. You check in \(Cadence.label(for: person.cadenceDays).lowercased())."
                     : "Next check-in \(left == 1 ? "tomorrow" : "in \(plural(left, "day"))") (\(Cadence.label(for: person.cadenceDays).lowercased()))")
                    .padding(.top, 6)
            }
        }
        .font(.subheadline)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

struct PersonRow: View {
    let person: Person

    var body: some View {
        HStack(spacing: 12) {
            WarmthAvatar(person: person, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.body.weight(.semibold))
                Text(person.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(person.nudgeDue ? Theme.due : Color.secondary)
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if person.lastContact != nil {
                Spacer(minLength: 8)
                Text(Day.ago(person.daysSinceContact).capitalizedFirst)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .accessibilityLabel("Last caught up \(Day.ago(person.daysSinceContact))")
            }
        }
        .padding(.vertical, 2)
    }
}

/// A reminder with a tappable check circle. Pass `person` to show their name
/// and make the row open their page (used on the Today tab).
struct ReminderRow: View {
    let reminder: Reminder
    var person: Person? = nil

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation {
                    reminder.done.toggle()
                    reminder.doneAt = reminder.done ? .now : nil
                }
            } label: {
                Image(systemName: reminder.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(reminder.done ? Theme.accent : Color.secondary)
                    .frame(width: person == nil ? nil : 34)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(reminder.done ? "Mark as not done" : "Mark as done")

            if let person {
                NavigationLink(value: person) { content(person) }
            } else {
                content(nil)
            }
        }
    }

    @ViewBuilder
    private func content(_ person: Person?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.text)
                    .strikethrough(reminder.done)
                    .foregroundStyle(reminder.done ? Color.secondary : Color.primary)
                if let person {
                    Text(person.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let due = reminder.due {
                let diff = Day.between(.now, due)
                Text(reminder.done ? due.formatted(.dateTime.month(.abbreviated).day()) : Day.relative(diff, date: due))
                    .font(.subheadline)
                    .foregroundStyle(!reminder.done && diff < 0 ? Theme.due : Color.secondary)
            }
        }
    }
}

struct EventRow: View {
    let event: UpcomingEvent

    /// The first gift idea you haven't given yet, when it's a birthday.
    private var gift: GiftIdea? {
        event.isBirthday ? event.person.sortedGifts.first { !$0.given } : nil
    }

    var body: some View {
        NavigationLink(value: event.person) {
            HStack(spacing: 12) {
                Image(systemName: event.isBirthday ? "gift" : "calendar")
                    .foregroundStyle(Theme.accent)
                    .font(.title3)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                    Text(event.person.name).font(.subheadline).foregroundStyle(.secondary)
                    if let gift {
                        Text("Gift idea: \(gift.text)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text(Day.relative(event.diff, date: event.date))
                    .font(event.diff == 0 ? .subheadline.weight(.semibold) : .subheadline)
                    .foregroundStyle(event.diff == 0 ? Theme.accent : Color.secondary)
            }
        }
    }
}

/// One thing to do on the Today tab.
struct TimelineRow: View {
    let entry: TimelineEntry

    var body: some View {
        switch entry.kind {
        case .reminder(let r): ReminderRow(reminder: r, person: entry.person)
        case .event(let e): EventRow(event: e)
        case .checkIn: CheckInRow(person: entry.person, diff: entry.diff)
        }
    }
}

/// Someone to get in touch with, now or in the next few days.
struct CheckInRow: View {
    @Environment(\.modelContext) private var context
    let person: Person
    let diff: Int

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: person) {
                HStack(spacing: 12) {
                    WarmthAvatar(person: person, size: 31)
                        .frame(width: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Catch up with \(person.firstName)")
                        Text(person.lastContact == nil ? "No catch-ups yet" : "Last: \(Day.ago(person.daysSinceContact))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if diff > 0, let next = person.nextCheckIn {
                        Spacer(minLength: 8)
                        Text(Day.relative(diff, date: next))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if diff <= 0 {
                Button("Caught up") {
                    withAnimation { try? person.logCatchUp(in: context) }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 46 }
    }
}

struct NoteRow: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(note.text)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if note.pinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(Theme.accent)
                        .accessibilityLabel("Pinned")
                }
                Text(note.date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
