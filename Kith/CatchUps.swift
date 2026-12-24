import SwiftUI
import SwiftData

/// Who reached out. Stored as text on Note; empty means it wasn't recorded.
nonisolated enum CatchUpDirection: String, CaseIterable, Identifiable, Sendable {
    case me, them, mutual

    var id: String { rawValue }
    func label(for name: String) -> String {
        switch self {
        case .me: return "You reached out"
        case .them: return "\(name) reached out"
        case .mutual: return "Mutual"
        }
    }
}

/// How you were in touch. Stored as text on Note; empty means it wasn't recorded.
nonisolated enum CatchUpMethod: String, CaseIterable, Identifiable, Sendable {
    case call, text, videoCall, inPerson, email, socialMedia, other

    var id: String { rawValue }
    var label: String {
        switch self {
        case .call: return "Call"
        case .text: return "Text"
        case .videoCall: return "Video call"
        case .inPerson: return "In person"
        case .email: return "Email"
        case .socialMedia: return "Social media"
        case .other: return "Other"
        }
    }

    var symbol: String {
        switch self {
        case .call: return "phone"
        case .text: return "message"
        case .videoCall: return "video"
        case .inPerson: return "figure.2"
        case .email: return "envelope"
        case .socialMedia: return "bubble.left.and.bubble.right"
        case .other: return "ellipsis.circle"
        }
    }
}

extension Note {
    var direction: CatchUpDirection? {
        get { CatchUpDirection(rawValue: directionRaw) }
        set { directionRaw = newValue?.rawValue ?? "" }
    }

    var method: CatchUpMethod? {
        get { CatchUpMethod(rawValue: methodRaw) }
        set { methodRaw = newValue?.rawValue ?? "" }
    }
}

extension Person {
    /// Every logged catch-up, newest first.
    var catchUps: [Note] {
        (notes ?? []).filter(\.isCatchUp).sorted { $0.date > $1.date }
    }

    /// Adds a catch-up to the log and saves right away.
    /// With `oncePerDay`, an entry with no note is skipped if that day already has one of
    /// the same kind, so ten texts in a day make a single entry.
    func logCatchUp(_ text: String = "", direction: CatchUpDirection? = nil, method: CatchUpMethod? = nil,
                    date: Date = .now, oncePerDay: Bool = false, in context: ModelContext) throws {
        if lastContact.map({ date > $0 }) ?? true { lastContact = date }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let alreadyLogged = oncePerDay && t.isEmpty && catchUps.contains {
            $0.direction == direction && $0.method == method && Calendar.current.isDate($0.date, inSameDayAs: date)
        }
        if !alreadyLogged {
            let entry = Note(text: t, date: date, isCatchUp: true)
            entry.direction = direction
            entry.method = method
            context.insert(entry)
            entry.person = self
        }
        try context.save()
    }

    /// Call after an entry's date changes or it's deleted. If "last caught up" came from
    /// that entry, it moves to the newest one left.
    func refreshLastContact(replacing oldDate: Date) {
        let newest = catchUps.first?.date
        if lastContact == oldDate {
            lastContact = newest
        } else if let newest, lastContact.map({ newest > $0 }) ?? true {
            lastContact = newest
        }
    }
}

// MARK: - Log entry

struct CatchUpRow: View {
    let entry: Note

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: entry.method?.symbol ?? "checkmark.bubble")
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(entry.method?.label ?? "Catch-up").font(.body.weight(.semibold))
                    Spacer(minLength: 8)
                    Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let direction = entry.direction {
                    Text(direction.label(for: entry.person?.firstName ?? "They")).font(.subheadline).foregroundStyle(.secondary)
                }
                if !entry.text.isEmpty {
                    Text(entry.text)
                        .multilineTextAlignment(.leading)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

// MARK: - Log or edit a catch-up

struct CatchUpDirectionPicker: View {
    let name: String
    @Binding var selection: CatchUpDirection?

    var body: some View {
        Picker("Who reached out?", selection: $selection) {
            Text("You").tag(CatchUpDirection?.some(.me))
            Text(name).tag(CatchUpDirection?.some(.them))
            Text("Mutual").tag(CatchUpDirection?.some(.mutual))
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

struct CatchUpMethodPicker: View {
    @Binding var selection: CatchUpMethod?

    var body: some View {
        Picker("How", selection: $selection) {
            Text("Not set").tag(CatchUpMethod?.none)
            ForEach(CatchUpMethod.allCases) { m in
                Label(m.label, systemImage: m.symbol).tag(CatchUpMethod?.some(m))
            }
        }
    }
}

struct CatchUpSheet: View {
    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    let person: Person
    let entry: Note?
    @State var direction: CatchUpDirection?
    @State var method: CatchUpMethod?
    @State var date: Date
    @State var text: String

    init(person: Person, entry: Note? = nil) {
        self.person = person
        self.entry = entry
        _direction = State(initialValue: entry == nil ? .me : entry?.direction)
        _method = State(initialValue: entry?.method)
        _date = State(initialValue: entry?.date ?? .now)
        _text = State(initialValue: entry?.text ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Who reached out?") {
                    CatchUpDirectionPicker(name: person.firstName, selection: $direction)
                }
                Section {
                    CatchUpMethodPicker(selection: $method)
                    DatePicker("When", selection: $date, in: ...Date.now, displayedComponents: .date)
                }
                Section("What was it about? (optional)") {
                    TextField("New job, weekend plans…", text: $text, axis: .vertical)
                        .lineLimit(4...10)
                }
            }
            .navigationTitle(entry == nil ? "Catch-up with \(person.firstName)" : "Edit catch-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
        }
    }

    private func save() {
        if let entry {
            let oldDate = entry.date
            entry.direction = direction
            entry.method = method
            entry.date = date
            entry.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            person.refreshLastContact(replacing: oldDate)
            try? context.save()
        } else {
            try? person.logCatchUp(text, direction: direction, method: method, date: date, in: context)
        }
        dismiss()
    }
}
