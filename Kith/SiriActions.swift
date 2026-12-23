import AppIntents
import SwiftData
import Foundation

// MARK: - People, as Siri and Shortcuts see them

struct PersonEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Person"
    static let defaultQuery = PersonQuery()

    let id: UUID
    let name: String
    let firstName: String
    let relationship: String

    init(_ person: Person) {
        id = person.id
        name = person.name
        firstName = person.firstName
        relationship = person.relationship
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: relationship.isEmpty ? nil : "\(relationship)",
            synonyms: firstName == name ? [] : ["\(firstName)"]
        )
    }
}

struct PersonQuery: EntityStringQuery {
    @MainActor
    private func people() throws -> [Person] {
        try KithStore.container.mainContext.fetch(FetchDescriptor<Person>(sortBy: [SortDescriptor(\.name)]))
    }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [PersonEntity] {
        try people().filter { identifiers.contains($0.id) }.map(PersonEntity.init)
    }

    /// Matches a name, or a relationship such as "sister".
    @MainActor
    func entities(matching string: String) async throws -> [PersonEntity] {
        try people().filter {
            $0.name.localizedCaseInsensitiveContains(string) ||
            $0.relationship.localizedCaseInsensitiveContains(string)
        }.map(PersonEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [PersonEntity] {
        try people().map(PersonEntity.init)
    }
}

enum KithIntentError: Error, CustomLocalizedStringResourceConvertible {
    case personMissing

    var localizedStringResource: LocalizedStringResource { "That person isn't in Kith anymore." }
}

extension PersonEntity {
    @MainActor
    func find(in context: ModelContext) throws -> Person {
        let id = self.id
        let match = FetchDescriptor<Person>(predicate: #Predicate { $0.id == id })
        guard let person = try context.fetch(match).first else { throw KithIntentError.personMissing }
        return person
    }
}

// MARK: - Catch-up details

nonisolated extension CatchUpDirection: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Who Reached Out"
    static let caseDisplayRepresentations: [CatchUpDirection: DisplayRepresentation] = [
        .me: "I reached out", .them: "They reached out", .mutual: "Mutual",
    ]
}

nonisolated extension CatchUpMethod: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Contact Method"
    static let caseDisplayRepresentations: [CatchUpMethod: DisplayRepresentation] = [
        .call: "Call", .text: "Text", .videoCall: "Video call", .inPerson: "In person",
        .email: "Email", .socialMedia: "Social media", .other: "Other",
    ]
}

// MARK: - Actions

struct LogCatchUpIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Catch-up"
    static let description = IntentDescription("Records that you caught up with someone.")

    @Parameter(title: "Person", requestValueDialog: "Who did you catch up with?")
    var person: PersonEntity

    @Parameter(title: "Who reached out")
    var direction: CatchUpDirection?

    @Parameter(title: "How")
    var method: CatchUpMethod?

    @Parameter(title: "Note", description: "What it was about.")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log a catch-up with \(\.$person)") {
            \.$direction
            \.$method
            \.$note
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = KithStore.container.mainContext
        let match = try person.find(in: context)
        try match.logCatchUp(note ?? "", direction: direction, method: method, oncePerDay: true, in: context)
        NotificationManager.shared.reschedule(context: context)
        return .result(dialog: "Logged a catch-up with \(match.firstName).")
    }
}

struct AddNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a Note"
    static let description = IntentDescription("Saves something to remember about someone.")

    @Parameter(title: "Person", requestValueDialog: "Who is the note about?")
    var person: PersonEntity

    @Parameter(title: "Note", requestValueDialog: "What do you want to remember?")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$text) to notes about \(\.$person)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = KithStore.container.mainContext
        let match = try person.find(in: context)
        let note = Note(text: text)
        context.insert(note)
        note.person = match
        try context.save()
        return .result(dialog: "Added to your notes about \(match.firstName).")
    }
}

struct AddReminderIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a Reminder"
    static let description = IntentDescription("Adds a reminder about someone, with an optional due date.")

    @Parameter(title: "Person", requestValueDialog: "Who is the reminder about?")
    var person: PersonEntity

    @Parameter(title: "Reminder", requestValueDialog: "What should Kith remind you about?")
    var text: String

    @Parameter(title: "Due date", kind: .date)
    var due: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Remind me to \(\.$text) for \(\.$person)") { \.$due }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = KithStore.container.mainContext
        let match = try person.find(in: context)
        let reminder = Reminder(text: text, due: due)
        context.insert(reminder)
        reminder.person = match
        try context.save()
        NotificationManager.shared.reschedule(context: context)
        return .result(dialog: "Added a reminder for \(match.firstName).")
    }
}

struct WhoToReachOutToIntent: AppIntent {
    static let title: LocalizedStringResource = "Who to Reach Out To"
    static let description = IntentDescription("Tells you who it's time to check in with.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let due = try KithStore.container.mainContext.fetch(FetchDescriptor<Person>())
            .filter(\.nudgeDue)
            .sorted { $0.daysSinceContact > $1.daysSinceContact }
        guard !due.isEmpty else { return .result(dialog: "You're all caught up.") }
        var names = due.prefix(3).map(\.name)
        if due.count > 3 { names.append("\(due.count - 3) more") }
        return .result(dialog: "It's time to reach out to \(names.formatted(.list(type: .and))).")
    }
}

// MARK: - Phrases Siri knows without any setup

struct KithShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogCatchUpIntent(),
            phrases: [
                "Log a catch-up with \(\.$person) in \(.applicationName)",
                "Tell \(.applicationName) I caught up with \(\.$person)",
                "Log a catch-up in \(.applicationName)",
            ],
            shortTitle: "Log a Catch-up",
            systemImageName: "checkmark.bubble"
        )
        AppShortcut(
            intent: AddNoteIntent(),
            phrases: [
                "Add a note about \(\.$person) in \(.applicationName)",
                "Add a note in \(.applicationName)",
            ],
            shortTitle: "Add a Note",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: AddReminderIntent(),
            phrases: [
                "Add a reminder about \(\.$person) in \(.applicationName)",
                "Add a reminder in \(.applicationName)",
            ],
            shortTitle: "Add a Reminder",
            systemImageName: "bell"
        )
        AppShortcut(
            intent: WhoToReachOutToIntent(),
            phrases: [
                "Who should I reach out to in \(.applicationName)",
                "Ask \(.applicationName) who to reach out to",
            ],
            shortTitle: "Who to Reach Out To",
            systemImageName: "person.2"
        )
    }
}
