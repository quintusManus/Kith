import SwiftUI
import SwiftData

extension Person {
    var sortedFolders: [PersonFolder] {
        (folders ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension PersonFolder {
    var sortedPeople: [Person] {
        (people ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension [PersonFolder] {
    /// The folder with this name, ignoring capitals and accents.
    func named(_ name: String) -> PersonFolder? {
        first { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }
}

// MARK: - One folder

struct FolderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let folder: PersonFolder
    @State private var editing = false
    @State private var addingPerson = false

    var body: some View {
        List {
            ForEach(folder.sortedPeople) { p in
                NavigationLink(value: p) { PersonRow(person: p) }
                    .swipeActions {
                        Button { withAnimation { folder.people?.removeAll { $0 === p } } } label: {
                            Label("Remove", systemImage: "folder.badge.minus")
                        }
                        .tint(.orange)
                    }
            }
        }
        .overlay {
            if folder.sortedPeople.isEmpty {
                ContentUnavailableView {
                    Label("This folder is empty", systemImage: "folder")
                } description: {
                    Text("Tap Edit to choose people, or + to add someone new.")
                }
            }
        }
        .navigationTitle(folder.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Edit") { editing = true }
                Button { addingPerson = true } label: { Label("Add person", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $editing) { FolderEditView(folder: folder, onDelete: deleteFolder) }
        .sheet(isPresented: $addingPerson) { PersonEditView(person: nil, folder: folder) }
    }

    private func deleteFolder() {
        editing = false
        dismiss()
        let f = folder
        let ctx = context
        // Wait for the screen to close before deleting, so nothing reads the deleted record.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ctx.delete(f) }
    }
}

// MARK: - New / edit folder

struct FolderEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Person.name) private var people: [Person]
    @Query private var folders: [PersonFolder]
    let folder: PersonFolder?
    var onDelete: (() -> Void)?

    @State private var name: String
    @State private var chosen: Set<UUID>
    @State private var confirmDelete = false

    init(folder: PersonFolder?, onDelete: (() -> Void)? = nil) {
        self.folder = folder
        self.onDelete = onDelete
        _name = State(initialValue: folder?.name ?? "")
        _chosen = State(initialValue: Set((folder?.people ?? []).map(\.id)))
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var nameTaken: Bool { folders.filter { $0 !== folder }.named(trimmed) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, like UPS or College", text: $name)
                } footer: {
                    if nameTaken { Text("You already have a folder with this name.") }
                }
                if !people.isEmpty {
                    Section("People") {
                        ForEach(people) { p in
                            CheckRow(title: p.name, detail: p.relationship, id: p.id, chosen: $chosen)
                        }
                    }
                }
                if folder != nil {
                    Section {
                        Button("Delete folder", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(folder == nil ? "New folder" : "Edit folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(folder == nil ? "Add" : "Save") { save() }.disabled(trimmed.isEmpty || nameTaken)
                }
            }
            .confirmationDialog("Delete \(folder?.name ?? "this folder")?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { onDelete?() }
            } message: {
                Text("The people in it will stay in Kith.")
            }
        }
    }

    private func save() {
        let f: PersonFolder
        if let folder {
            f = folder
        } else {
            f = PersonFolder(name: trimmed)
            context.insert(f)
        }
        f.name = trimmed
        f.people = people.filter { chosen.contains($0.id) }
        dismiss()
    }
}

/// A row that ticks on and off.
struct CheckRow: View {
    let title: String
    var detail = ""
    let id: UUID
    @Binding var chosen: Set<UUID>

    var body: some View {
        let isOn = chosen.contains(id)
        Button {
            if isOn { chosen.remove(id) } else { chosen.insert(id) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if !detail.isEmpty {
                        Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? Theme.accent : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Choosing folders

/// Ticked folders, plus new ones that are only created on save.
struct FolderChoices {
    var ids: Set<UUID> = []
    var newNames: [String] = []
    var typed = ""

    var trimmed: String { typed.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isEmpty: Bool { ids.isEmpty && newNames.isEmpty && trimmed.isEmpty }

    /// Adds the typed folder to the list, or ticks it if it already exists.
    mutating func addTyped(existing: [PersonFolder]) {
        let name = trimmed
        typed = ""
        guard !name.isEmpty else { return }
        if let match = existing.named(name) {
            ids.insert(match.id)
        } else if !newNames.contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            newNames.append(name)
        }
    }

    /// The chosen folders, creating the new ones. Includes a name that was typed but not added yet.
    func resolved(from existing: [PersonFolder], in context: ModelContext) -> [PersonFolder] {
        var choices = self
        choices.addTyped(existing: existing)
        return existing.filter { choices.ids.contains($0.id) } + choices.newNames.map { name in
            let f = PersonFolder(name: name)
            context.insert(f)
            return f
        }
    }
}

/// Form rows for ticking folders and adding new ones.
struct FolderChoiceRows: View {
    let folders: [PersonFolder]
    @Binding var choices: FolderChoices
    @FocusState private var typing: Bool

    var body: some View {
        ForEach(folders) { f in
            CheckRow(title: f.name, id: f.id, chosen: $choices.ids)
        }
        ForEach(choices.newNames, id: \.self) { name in
            HStack {
                Text(name)
                Spacer(minLength: 8)
                Button { withAnimation { choices.newNames.removeAll { $0 == name } } } label: {
                    Image(systemName: "checkmark.circle.fill").font(.title3)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove \(name)")
            }
        }
        HStack {
            TextField("New folder", text: $choices.typed)
                .focused($typing)
                .submitLabel(.done)
                .onSubmit(add)
            if !choices.trimmed.isEmpty {
                Button("Add", action: add)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Add folder")
            }
        }
    }

    private func add() {
        guard !choices.trimmed.isEmpty else { return }
        withAnimation { choices.addTyped(existing: folders) }
        typing = true
    }
}

/// Adds several people to one or more folders at once.
struct AddToFoldersSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PersonFolder.name) private var folders: [PersonFolder]
    let people: [Person]
    let onAdded: () -> Void
    @State private var choices = FolderChoices()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    FolderChoiceRows(folders: folders, choices: $choices)
                } footer: {
                    Text("They'll stay in any folders they're already in.")
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Add \(people.count == 1 ? people[0].firstName : "\(people.count) people")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save).disabled(choices.isEmpty)
                }
            }
        }
    }

    private func save() {
        for f in choices.resolved(from: folders, in: context) {
            let current = f.people ?? []
            f.people = current + people.filter { p in !current.contains { $0 === p } }
        }
        try? context.save()
        dismiss()
        onAdded()
    }
}
