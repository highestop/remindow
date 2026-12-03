import SwiftUI

@main
struct AppleEventReminderApp: App {
    var body: some Scene {
        WindowGroup {
            ContentUnavailableView("Apple Event Reminder", systemImage: "calendar")
                .frame(minWidth: 480, minHeight: 320)
        }
    }
}
