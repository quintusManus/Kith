import SwiftUI
import SwiftData
import UIKit
import MessageUI

struct PersonDetailView: View {
    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @Bindable var person: Person
    @State var sheet: DetailSheet?
    @State var newGift = ""
    @State var showDone = false
    @State var showAllCatchUps = false
    @State var choosingContact = false
    @State var contactProblem: ContactProblem?

    init(person: Person) {
        self.person = person
    }

    enum ContactProblem {
        case noAccess, notFound
    }

    enum DetailSheet: Identifiable {
        case edit, reminder, keyDate, message
        case catchUp(Note?)
        case note(Note?)
        case contact(LoadedContact)

        var id: String {
            switch self {
            case .edit: return "edit"
            case .catchUp(let n): return "catchUp-\(n?.id.uuidString ?? "new")"
            case .reminder: return "reminder"
            case .keyDate: return "keyDate"
            case .message: return "message"
            case .note(let n): return "note-\(n?.id.uuidString ?? "new")"
            case .contact(let c): return "contact-\(c.id)"
            }
        }
    }

    var body: some View {
        List {
            Section { header }
                .listRowBackground(Color.clear)

            if !person.catchUps.isEmpty {
                Section("Catch-ups") {
                    let all = person.catchUps
                    ForEach(showAllCatchUps ? all : Array(all.prefix(3))) { entry in
                        Button { sheet = .catchUp(entry) } label: { CatchUpRow(entry: entry) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) { removeCatchUp(entry) } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                    if all.count > 3 {
                        Button(showAllCatchUps ? "Show fewer" : "Show all \(all.count)") {
                            withAnimation { showAllCatchUps.toggle() }
                        }
                    }
                }
            }

            Section("Reminders") {
                ForEach(person.openReminders) { r in
                    ReminderRow(reminder: r)
                        .swipeActions {
                            Button(role: .destructive) { remove(r) } label: { Label("Delete", systemImage: "trash") }
                        }
                }
                Button { sheet = .reminder } label: { Label("Add reminder", systemImage: "plus") }
                if !person.doneReminders.isEmpty {
                    DisclosureGroup("\(plural(person.doneReminders.count, "completed reminder"))", isExpanded: $showDone) {
                        ForEach(person.doneReminders) { r in
                            ReminderRow(reminder: r)
                                .swipeActions {
                                    Button(role: .destructive) { remove(r) } label: { Label("Delete", systemImage: "trash") }
                                }
                        }
                    }
                }
            }

            Section("Notes") {
                Button { sheet = .note(nil) } label: { Label("Add note", systemImage: "square.and.pencil") }
                ForEach(person.sortedNotes) { note in
                    Button { sheet = .note(note) } label: { NoteRow(note: note) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .leading) {
                            Button { withAnimation { note.pinned.toggle() } } label: {
                                Label(note.pinned ? "Unpin" : "Pin", systemImage: note.pinned ? "pin.slash" : "pin")
                            }
                            .tint(Theme.accent)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { remove(note) } label: { Label("Delete", systemImage: "trash") }
                        }
                }
            }

            Section("Important dates") {
                ForEach(person.sortedDates) { k in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(k.label)
                            if let nd = k.nextOccurrence {
                                Text(nd.formatted(.dateTime.month(.wide).day().year()) + (k.repeatsYearly ? ", every year" : ""))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 8)
                        if let nd = k.nextOccurrence {
                            let diff = Day.between(.now, nd)
                            Text(diff < 0 ? "Passed" : diff == 0 ? "Today" : "in \(plural(diff, "day"))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { remove(k) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                Button { sheet = .keyDate } label: { Label("Add date", systemImage: "calendar.badge.plus") }
            }

            Section("Gift ideas") {
                ForEach(person.sortedGifts) { g in
                    HStack(spacing: 12) {
                        Button { withAnimation { g.given.toggle() } } label: {
                            Image(systemName: g.given ? "checkmark.circle.fill" : "gift")
                                .font(.title3)
                                .foregroundStyle(g.given ? Theme.accent : Color.secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(g.given ? "Mark as not given" : "Mark as given")
                        Text(g.text)
                            .strikethrough(g.given)
                            .foregroundStyle(g.given ? Color.secondary : Color.primary)
                    }
                    .swipeActions {
                        Button(role: .destructive) { remove(g) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
                TextField("Add a gift idea", text: $newGift)
                    .submitLabel(.done)
                    .onSubmit(addGift)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Edit") { sheet = .edit } }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .edit: PersonEditView(person: person, onDelete: deletePerson)
            case .catchUp(let n): CatchUpSheet(person: person, entry: n)
            case .reminder: ReminderSheet(person: person)
            case .keyDate: KeyDateSheet(person: person)
            case .message:
                MessageComposer(number: person.dialableNumber) {
                    try? person.logCatchUp(direction: .me, method: .text, oncePerDay: true, in: context)
                }
                .ignoresSafeArea()
            case .note(let n): NoteSheet(person: person, note: n)
            case .contact(let c): ContactCardSheet(contact: c.contact)
            }
        }
        .contactPicker(isPresented: $choosingContact) { person.link(to: $0) }
        .alert(
            contactProblem == .noAccess ? "Kith can't open Contacts" : "Contact not found",
            isPresented: Binding(get: { contactProblem != nil }, set: { if !$0 { contactProblem = nil } }),
            presenting: contactProblem
        ) { problem in
            if problem == .notFound {
                Button("Choose another contact") { choosingContact = true }
            }
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { problem in
            Text(problem == .noAccess
                 ? "Allow access to Contacts in Settings to see \(person.firstName)'s card."
                 : "It may have been deleted, or Kith may not have access to it. You can check access in Settings.")
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                WarmthAvatar(person: person, size: 76)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.system(.title, design: .serif))
                    if !person.relationship.isEmpty {
                        Text(person.relationship).foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                if !person.sortedFolders.isEmpty {
                    Label(person.sortedFolders.map(\.name).joined(separator: ", "), systemImage: "folder")
                }
                if let nb = person.nextBirthday {
                    let diff = Day.between(.now, nb)
                    let turns = person.turningAge.map { ", turns \($0)" } ?? ""
                    Label("\(nb.formatted(.dateTime.month(.wide).day())) (\(diff == 0 ? "today" : "in \(plural(diff, "day"))")\(turns))",
                          systemImage: "gift")
                }
                if !person.dialableNumber.isEmpty {
                    Button { leave(for: .call) } label: { Label(person.phone, systemImage: "phone") }
                        .accessibilityHint("Calls \(person.firstName)")
                    Button(action: sendMessage) { Label("Send a message", systemImage: "message") }
                }
                if !person.email.isEmpty, let url = URL(string: "mailto:\(person.email)") {
                    Link(destination: url) { Label(person.email, systemImage: "envelope") }
                }
                if person.isLinkedToContact {
                    Button { openContact() } label: { Label("View in Contacts", systemImage: "person.crop.circle") }
                } else {
                    Button { choosingContact = true } label: {
                        Label("Link to a contact", systemImage: "person.crop.circle.badge.plus")
                    }
                }
            }
            .font(.subheadline)

            Text(statusLine)
                .font(.subheadline)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((person.nudgeDue ? Theme.due : Theme.accent).opacity(0.13),
                            in: RoundedRectangle(cornerRadius: 12))

            Button { sheet = .catchUp(nil) } label: {
                Label("Log a catch-up", systemImage: "checkmark.bubble").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .buttonStyle(.borderless)
        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
    }

    private var statusLine: String {
        var s = person.lastContact == nil
            ? "No catch-ups logged yet."
            : "Last caught up \(Day.ago(person.daysSinceContact))."
        if person.cadenceDays > 0 {
            s += " You want to check in \(Cadence.label(for: person.cadenceDays).lowercased())."
            if person.nudgeDue { s += " It's time to reach out." }
        }
        return s
    }

    // MARK: Actions

    private func sendMessage() {
        if MFMessageComposeViewController.canSendText() {
            sheet = .message
        } else {
            leave(for: .message)
        }
    }

    /// Opens Phone or Messages. Kith asks whether to log it when you come back.
    private func leave(for kind: PendingContact.Kind) {
        let scheme = kind == .call ? "tel" : "sms"
        guard let url = URL(string: "\(scheme):\(person.dialableNumber)") else { return }
        PendingContact.start(kind, with: person)
        openURL(url) { opened in
            if !opened { PendingContact.clear() }
        }
    }

    private func openContact() {
        Task {
            switch await ContactLookup.load(id: person.contactID) {
            case .found(let c): sheet = .contact(c)
            case .noAccess: contactProblem = .noAccess
            case .notFound: contactProblem = .notFound
            }
        }
    }

    private func addGift() {
        let t = newGift.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let g = GiftIdea(text: t)
        context.insert(g)
        g.person = person
        newGift = ""
    }

    private func remove(_ r: Reminder) { person.reminders?.removeAll { $0 === r }; context.delete(r) }
    private func remove(_ n: Note) { person.notes?.removeAll { $0 === n }; context.delete(n) }
    private func removeCatchUp(_ entry: Note) {
        let date = entry.date
        remove(entry)
        person.refreshLastContact(replacing: date)
    }
    private func remove(_ k: KeyDate) { person.keyDates?.removeAll { $0 === k }; context.delete(k) }
    private func remove(_ g: GiftIdea) { person.gifts?.removeAll { $0 === g }; context.delete(g) }

    private func deletePerson() {
        sheet = nil
        dismiss()
        let p = person
        let ctx = context
        // Wait for the screen to close before deleting, so nothing reads the deleted record.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ctx.delete(p) }
    }
}
