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
