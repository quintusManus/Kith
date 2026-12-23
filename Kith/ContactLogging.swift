import SwiftUI
import SwiftData
import MessageUI

extension Person {
    /// The phone number with only the characters a tel: or sms: link accepts.
    var dialableNumber: String { phone.filter { $0.isNumber || $0 == "+" } }
}

// MARK: - Confirming a call or message after leaving the app

/// iOS doesn't tell apps whether a call connected, so Kith remembers what was started
/// and asks on return. It's stored on disk because a long call can outlast the app.
struct PendingContact: Codable, Equatable {
    enum Kind: String, Codable {
        case call, message
        var method: CatchUpMethod { self == .call ? .call : .text }
    }

    let personID: UUID
    let name: String
    let kind: Kind
    let date: Date

    private static let key = "pendingContact"

    static func start(_ kind: Kind, with person: Person) {
        let pending = PendingContact(personID: person.id, name: person.firstName, kind: kind, date: .now)
        UserDefaults.standard.set(try? JSONEncoder().encode(pending), forKey: key)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// Returns what was started, once. Anything over a day old is dropped.
    static func take() -> PendingContact? {
        defer { clear() }
        guard let data = UserDefaults.standard.data(forKey: key),
              let pending = try? JSONDecoder().decode(PendingContact.self, from: data),
              pending.date > .now.addingTimeInterval(-86_400) else { return nil }
        return pending
    }
}

extension View {
    /// Asks whether to log a call or message once the person comes back to Kith.
    func confirmsPendingContact() -> some View { modifier(PendingContactPrompt()) }
}

private struct PendingContactPrompt: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var pending: PendingContact?

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active, let p = PendingContact.take() { pending = p }
            }
            .alert(
                pending?.kind == .call ? "Did you talk with \(pending?.name ?? "")?" : "Did you message \(pending?.name ?? "")?",
                isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                presenting: pending
            ) { p in
                Button("Log it") { log(p) }
                Button("Not this time", role: .cancel) {}
            } message: { _ in
                Text("Kith will add it to your catch-ups.")
            }
    }

    private func log(_ p: PendingContact) {
        let id = p.personID
        let match = FetchDescriptor<Person>(predicate: #Predicate { $0.id == id })
        guard let person = try? context.fetch(match).first else { return }
        try? person.logCatchUp(direction: .me, method: p.kind.method, date: p.date, oncePerDay: true, in: context)
    }
}

// MARK: - Sending a message inside Kith

/// The system message screen. It reports whether the message was sent,
/// which lets Kith log it without asking.
struct MessageComposer: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let number: String
    let onSent: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.recipients = [number]
        composer.messageComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ composer: MFMessageComposeViewController, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        var parent: MessageComposer
        init(_ parent: MessageComposer) { self.parent = parent }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            if result == .sent { parent.onSent() }
            parent.dismiss()
        }
    }
}
