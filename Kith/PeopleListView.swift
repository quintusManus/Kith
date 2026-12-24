import SwiftUI
import SwiftData

struct PeopleListView: View {
    @Environment(\.modelContext) var context
    @Query(sort: \Person.name) var people: [Person]
    @Query(sort: \PersonFolder.name) var folders: [PersonFolder]
    @State var search = ""
    @State var showingAdd = false
    @State var pendingDelete: Person?
    @State var addingFolder = false
    @State var pendingFolderDelete: PersonFolder?
    @State var editMode: EditMode = .inactive
    @State var selection: Set<UUID> = []
    @State var choosingFolders = false

    init() {}

    private var filtered: [Person] {
        guard !search.isEmpty else { return people }
        return people.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.relationship.localizedCaseInsensitiveContains(search) ||
            $0.sortedFolders.contains { $0.name.localizedCaseInsensitiveContains(search) }
        }
    }

    private var selecting: Bool { editMode.isEditing }
    private var selectedPeople: [Person] { people.filter { selection.contains($0.id) } }

    private func stopSelecting() {
        withAnimation { editMode = .inactive }
        selection = []
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if selecting {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel", action: stopSelecting)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add to folder") { choosingFolders = true }.disabled(selectedPeople.isEmpty)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button { addingFolder = true } label: { Label("New folder", systemImage: "folder.badge.plus") }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                if !people.isEmpty {
                    Button("Select") { withAnimation { editMode = .active } }
                }
                Button { showingAdd = true } label: { Label("Add person", systemImage: "plus") }
            }
        }
    }

    private var personRows: some View {
        ForEach(filtered) { p in
            NavigationLink(value: p) { PersonRow(person: p) }
                .swipeActions {
                    Button(role: .destructive) { pendingDelete = p } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
        }
    }

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                if search.isEmpty && !folders.isEmpty && !selecting {
                    Section("Folders") {
                        ForEach(folders) { f in
                            NavigationLink(value: f) {
                                Label(f.name, systemImage: "folder")
                                    .badge(f.people?.count ?? 0)
                            }
                            .swipeActions {
                                Button(role: .destructive) { pendingFolderDelete = f } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    if !people.isEmpty {
                        Section("Everyone") { personRows }
                    }
                } else {
                    personRows
                }
            }
            .overlay {
                if people.isEmpty && folders.isEmpty {
                    ContentUnavailableView {
                        Label("No one here yet", systemImage: "person.2")
                    } description: {
                        Text("Tap + to add someone you want to keep up with.")
                    }
                } else if !search.isEmpty && filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .searchable(text: $search, prompt: "Search people")
            .navigationTitle(!selecting ? "People" : selection.isEmpty ? "Select people" : "\(selection.count) selected")
            .environment(\.editMode, $editMode)
            .sheet(isPresented: $choosingFolders) {
                AddToFoldersSheet(people: selectedPeople, onAdded: stopSelecting)
            }
            .toolbar { toolbar }
            .navigationDestination(for: Person.self) { PersonDetailView(person: $0) }
            .navigationDestination(for: PersonFolder.self) { FolderView(folder: $0) }
            .sheet(isPresented: $addingFolder) { FolderEditView(folder: nil) }
            .confirmationDialog(
                "Delete \(pendingFolderDelete?.name ?? "this folder")?",
                isPresented: Binding(get: { pendingFolderDelete != nil }, set: { if !$0 { pendingFolderDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let f = pendingFolderDelete { context.delete(f) }
                    pendingFolderDelete = nil
                }
            } message: {
                Text("The people in it will stay in Kith.")
            }
            .sheet(isPresented: $showingAdd) { PersonEditView(person: nil) }
            .confirmationDialog(
                "Delete \(pendingDelete?.name ?? "this person")?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let p = pendingDelete { context.delete(p) }
                    pendingDelete = nil
                }
            } message: {
                Text("Their notes, reminders, and dates will be deleted too.")
            }
        }
    }
}
