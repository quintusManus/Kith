import SwiftUI
import SwiftData

// MARK: - Add / edit person

struct PersonEditView: View {
    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    let person: Person?
    var folder: PersonFolder?
    var onDelete: (() -> Void)?
    @Query(sort: \PersonFolder.name) var folders: [PersonFolder]

    @State var name = ""
    @State var relationship = ""
    @State var phone = ""
    @State var email = ""
    @State var contactID = ""
    @State var choosingContact = false
    @State var firstNote = ""
    @State var folderIDs: Set<UUID> = []
    @State var newFolder = ""
    @State var newFolders: [String] = []   // created when the person is saved
    @FocusState var typingFolder: Bool
    @State var direction: CatchUpDirection? = .me
    @State var method: CatchUpMethod?
    @State var catchUpText = ""
    @State var hasBirthday = false
    @State var month = 1
    @State var day = 1
    @State var year = ""
    @State var cadence = 30
    @State var hasLastContact = false
    @State var lastContact = Date.now
    @State var confirmDelete = false
    @State var loaded = false

    init(person: Person?, folder: PersonFolder? = nil, onDelete: (() -> Void)? = nil) {
        self.person = person
        self.folder = folder
        self.onDelete = onDelete
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name).textContentType(.name)
                    HStack {
                        TextField("Relationship to you", text: $relationship)
                        Menu {
                            ForEach(Relationship.groups, id: \.title) { group in
                                Menu(group.title) {
                                    ForEach(group.options, id: \.self) { option in
                                        Button(option) { relationship = option }
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                                .padding(.leading, 12)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Choose a relationship")
                    }
                }
                Section {
                    Button { choosingContact = true } label: {
                        Label(contactID.isEmpty ? "Link to a contact" : "Change linked contact",
                              systemImage: "person.crop.circle.badge.plus")
                    }
                    if !contactID.isEmpty {
                        Button("Unlink contact", role: .destructive) { contactID = "" }
                    }
                } footer: {
                    Text(contactID.isEmpty
                         ? "Fills in any blank details from your Contacts app."
                         : "Linked to your Contacts app.")
                }
                Section("Folders") {
                    ForEach(folders) { f in
                        CheckRow(title: f.name, id: f.id, chosen: $folderIDs)
                    }
                    ForEach(newFolders, id: \.self) { folderName in
                        HStack {
                            Text(folderName)
                            Spacer(minLength: 8)
                            Button { withAnimation { newFolders.removeAll { $0 == folderName } } } label: {
                                Image(systemName: "checkmark.circle.fill").font(.title3)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(folderName)")
                        }
                    }
                    HStack {
                        TextField("New folder", text: $newFolder)
                            .focused($typingFolder)
                            .submitLabel(.done)
                            .onSubmit(addFolder)
                        if !trimmedFolder.isEmpty {
                            Button("Add", action: addFolder)
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Add folder")
                        }
                    }
                }
                Section("Birthday") {
                    Toggle("Add birthday", isOn: $hasBirthday.animation())
                    if hasBirthday {
                        Picker("Month", selection: $month) {
                            ForEach(1...12, id: \.self) { m in
                                Text(Calendar.current.monthSymbols[m - 1]).tag(m)
                            }
                        }
                        Picker("Day", selection: $day) {
                            ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                        }
                        TextField("Birth year (optional)", text: $year).keyboardType(.numberPad)
                    }
                }
                Section("Contact") {
                    TextField("Phone", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Picker("Check in", selection: $cadence) {
                        ForEach(Cadence.options, id: \.days) { Text($0.label).tag($0.days) }
                    }
                    if person != nil {
                        Toggle("I know when we last caught up", isOn: $hasLastContact.animation())
                        if hasLastContact {
                            DatePicker("Last caught up", selection: $lastContact, in: ...Date.now, displayedComponents: .date)
                        }
                    }
                } footer: {
                    Text("Kith nudges you when it's been this long since your last catch-up.")
                }
                if person == nil {
                    Section {
                        Toggle("Add your last catch-up", isOn: $hasLastContact.animation())
                        if hasLastContact {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Who reached out?")
                                CatchUpDirectionPicker(name: typedFirstName, selection: $direction)
                            }
                            CatchUpMethodPicker(selection: $method)
                            DatePicker("When", selection: $lastContact, in: ...Date.now, displayedComponents: .date)
                            TextField("What was it about? (optional)", text: $catchUpText, axis: .vertical)
                                .lineLimit(2...8)
                        }
                    }
                    Section("Note (optional)") {
                        TextField("Something to remember about them", text: $firstNote, axis: .vertical)
                            .lineLimit(3...8)
                    }
                }
                if person != nil {
                    Section {
                        Button("Delete person", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(person.map { "Edit \($0.firstName)" } ?? "Add person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(person == nil ? "Add" : "Save") { save() }.disabled(trimmedName.isEmpty)
                }
            }
            .confirmationDialog("Delete \(person?.name ?? "")?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { onDelete?() }
            } message: {
                Text("Their notes, reminders, and dates will be deleted too.")
            }
            .contactPicker(isPresented: $choosingContact, onPick: fill)
            .onAppear(perform: load)
        }
    }

    private var trimmedFolder: String { newFolder.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var typedFirstName: String { trimmedName.split(separator: " ").first.map(String.init) ?? "Them" }

    /// Adds the typed folder to the list, or ticks it if it already exists.
    private func addFolder() {
        let folderName = trimmedFolder
        guard !folderName.isEmpty else { return }
        withAnimation {
            if let existing = folders.named(folderName) {
                folderIDs.insert(existing.id)
            } else if !newFolders.contains(where: { $0.localizedCaseInsensitiveCompare(folderName) == .orderedSame }) {
                newFolders.append(folderName)
            }
        }
        newFolder = ""
        typingFolder = true
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let folder { folderIDs = [folder.id] }
        guard let p = person else { return }
        folderIDs = Set((p.folders ?? []).map(\.id))
        name = p.name
        relationship = p.relationship
        phone = p.phone
        email = p.email
        contactID = p.contactID
        hasBirthday = p.hasBirthday
        if p.hasBirthday { month = p.birthdayMonth; day = p.birthdayDay }
        year = p.birthYear > 0 ? String(p.birthYear) : ""
        cadence = p.cadenceDays
        if let lc = p.lastContact { hasLastContact = true; lastContact = lc }
    }

    /// Links the contact and fills in fields that are still blank.
    private func fill(from info: ContactInfo) {
        contactID = info.id
        if trimmedName.isEmpty { name = info.name }
        if phone.isEmpty { phone = info.phone }
        if email.isEmpty { email = info.email }
        if !hasBirthday, info.birthdayMonth > 0 {
            hasBirthday = true
            month = info.birthdayMonth
            day = info.birthdayDay
            year = info.birthYear > 0 ? String(info.birthYear) : ""
        }
    }

    private func save() {
        addFolder()   // includes a folder that was typed but not added yet
        let p: Person
        if let person {
            p = person
        } else {
            p = Person(name: trimmedName)
            context.insert(p)
        }
        let maxDays = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        p.name = trimmedName
        p.relationship = relationship.trimmingCharacters(in: .whitespacesAndNewlines)
        p.phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        p.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        p.contactID = contactID
        p.birthdayMonth = hasBirthday ? month : 0
        p.birthdayDay = hasBirthday ? min(day, maxDays[month - 1]) : 0
        p.birthYear = hasBirthday ? (Int(year) ?? 0) : 0
        p.cadenceDays = cadence
        if person != nil { p.lastContact = hasLastContact ? lastContact : nil }
        var chosenFolders = folders.filter { folderIDs.contains($0.id) }
        for folderName in newFolders {
            let f = PersonFolder(name: folderName)
            context.insert(f)
            chosenFolders.append(f)
        }
        p.folders = chosenFolders
        let noteText = firstNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if person == nil, !noteText.isEmpty {
            let n = Note(text: noteText)
            context.insert(n)
            n.person = p
        }
        if person == nil, hasLastContact {
            try? p.logCatchUp(catchUpText, direction: direction, method: method, date: lastContact, in: context)
        }
        dismiss()
    }
}

// MARK: - New reminder

struct ReminderSheet: View {
    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    let person: Person
    @State var text = ""
    @State var hasDue = true
    @State var due = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @FocusState var focused: Bool

    init(person: Person) { self.person = person }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Reach out about the graduation", text: $text, axis: .vertical)
                        .focused($focused)
                    Toggle("Due date", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Date", selection: $due, displayedComponents: .date)
                    }
                } footer: {
                    if hasDue { Text("You'll get a notification at 9 AM that day.") }
                }
            }
            .navigationTitle("Reminder for \(person.firstName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { save() }.disabled(trimmed.isEmpty) }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let r = Reminder(text: trimmed, due: hasDue ? due : nil)
        context.insert(r)
        r.person = person
        dismiss()
    }
}

// MARK: - New / edit note

struct NoteSheet: View {
    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    let person: Person
    let note: Note?
    @State var text = ""
    @State var pinned = false
    @State var loaded = false
    @FocusState var focused: Bool

    init(person: Person, note: Note?) {
        self.person = person
        self.note = note
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        .focused($focused)
                } footer: {
                    Text("Something to remember about \(person.firstName).")
                }
                Toggle("Pin to top", isOn: $pinned)
            }
            .navigationTitle(note == nil ? "New note" : "Edit note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(trimmed.isEmpty) }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                text = note?.text ?? ""
                pinned = note?.pinned ?? false
                focused = true
            }
        }
    }

    private func save() {
        if let note {
            note.text = trimmed
            note.pinned = pinned
        } else {
            let n = Note(text: trimmed)
            n.pinned = pinned
            context.insert(n)
            n.person = person
        }
        dismiss()
    }
}

// MARK: - New important date

struct KeyDateSheet: View {
    @Environment(\.modelContext) var context
    @Environment(\.dismiss) var dismiss
    let person: Person
    @State var label = ""
    @State var date = Date.now
    @State var repeats = true
    @FocusState var focused: Bool

    init(person: Person) { self.person = person }

    private var trimmed: String { label.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Graduation, anniversary…", text: $label).focused($focused)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Toggle("Repeats every year", isOn: $repeats)
                } footer: {
                    Text("You'll get a notification at 9 AM on the day.")
                }
            }
            .navigationTitle("Date for \(person.firstName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { save() }.disabled(trimmed.isEmpty) }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let k = KeyDate(label: trimmed, date: date, repeatsYearly: repeats)
        context.insert(k)
        k.person = person
        dismiss()
    }
}
