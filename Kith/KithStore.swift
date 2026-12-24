import Foundation
import SwiftData

/// One database shared by the app's screens and its Siri actions.
///
/// It syncs through the person's private iCloud database when the app is signed with
/// Kith.entitlements, and stays on the device otherwise. iCloud needs a paid Apple Developer
/// account: once the project uses a paid team, set the KITH_ICLOUD_SYNC build setting to YES.
///
/// To keep sync working, every model property needs a default value, every relationship
/// must be optional, and nothing can be marked unique.
enum KithStore {
    static let container: ModelContainer = {
        do {
            return try ModelContainer(
                for: Person.self, Note.self, Reminder.self, KeyDate.self, GiftIdea.self, PersonFolder.self,
                configurations: ModelConfiguration(cloudKitDatabase: .automatic)
            )
        } catch {
            fatalError("Couldn't open Kith's database: \(error)")
        }
    }()
}
