import SwiftUI
import UIKit
import Contacts
import ContactsUI

/// The details Kith copies from a card in the Contacts app.
struct ContactInfo {
    let id: String
    let name: String
    let phone: String
    let email: String
    let birthdayMonth: Int   // 0 means the card has no birthday
    let birthdayDay: Int
    let birthYear: Int       // 0 means year unknown

    init(_ contact: CNContact) {
        id = contact.identifier
        let fullName = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        name = fullName.isEmpty ? contact.organizationName : fullName

        let mobileLabels = [CNLabelPhoneNumberMobile, CNLabelPhoneNumberiPhone]
        let number = contact.phoneNumbers.first { mobileLabels.contains($0.label ?? "") } ?? contact.phoneNumbers.first
        phone = number?.value.stringValue ?? ""
        email = contact.emailAddresses.first.map { $0.value as String } ?? ""

        if let b = contact.birthday, let m = b.month, let d = b.day, (1...12).contains(m), (1...31).contains(d) {
            birthdayMonth = m
            birthdayDay = d
            // Cards without a year can report a placeholder instead of nil.
            birthYear = b.year.flatMap { (1800...3000).contains($0) ? $0 : nil } ?? 0
        } else {
            birthdayMonth = 0
            birthdayDay = 0
            birthYear = 0
        }
    }
}

extension Person {
    var isLinkedToContact: Bool { !contactID.isEmpty }

    /// Links to a contact and fills in details that are still blank.
    /// Anything already typed into Kith is kept.
    func link(to info: ContactInfo) {
        contactID = info.id
        if phone.isEmpty { phone = info.phone }
        if email.isEmpty { email = info.email }
        if !hasBirthday, info.birthdayMonth > 0 {
            birthdayMonth = info.birthdayMonth
            birthdayDay = info.birthdayDay
            birthYear = info.birthYear
        }
    }
}

// MARK: - Choosing a contact

extension View {
    /// Shows the system contact picker. It runs outside the app and shares only
    /// the chosen contact, so it doesn't need Contacts permission.
    func contactPicker(isPresented: Binding<Bool>, onPick: @escaping (ContactInfo) -> Void) -> some View {
        background(ContactPickerPresenter(isPresented: isPresented, onPick: onPick))
    }
}

/// Presents the picker from UIKit. The picker dismisses itself, which would also
/// close the surrounding form if it were placed directly in a SwiftUI sheet.
private struct ContactPickerPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (ContactInfo) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        host.present(picker, animated: true)
    }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        var parent: ContactPickerPresenter
        init(_ parent: ContactPickerPresenter) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            parent.isPresented = false
            parent.onPick(ContactInfo(contact))
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            parent.isPresented = false
        }
    }
}

// MARK: - Viewing the linked contact

struct LoadedContact: Identifiable {
    let contact: CNContact
    var id: String { contact.identifier }
}

enum ContactLookup {
    case found(LoadedContact)
    case noAccess
    case notFound

    /// Opening a saved link needs Contacts permission, so this asks the first time.
    static func load(id: String) async -> ContactLookup {
        let store = CNContactStore()
        guard (try? await store.requestAccess(for: .contacts)) == true else { return .noAccess }
        let keys = [CNContactViewController.descriptorForRequiredKeys()]
        guard let contact = try? store.unifiedContact(withIdentifier: id, keysToFetch: keys) else { return .notFound }
        return .found(LoadedContact(contact: contact))
    }
}

struct ContactCardSheet: View {
    @Environment(\.dismiss) var dismiss
    let contact: CNContact

    var body: some View {
        NavigationStack {
            ContactCard(contact: contact)
                .ignoresSafeArea()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
    }
}

private struct ContactCard: UIViewControllerRepresentable {
    let contact: CNContact

    func makeUIViewController(context: Context) -> CNContactViewController {
        let card = CNContactViewController(for: contact)
        card.contactStore = CNContactStore()
        card.allowsEditing = false
        return card
    }

    func updateUIViewController(_ card: CNContactViewController, context: Context) {}
}
