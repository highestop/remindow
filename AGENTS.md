# Project Guide

- Read this file at the start of each task. Check the working tree and update from the remote without overwriting existing changes.
- Use Chinese for conversation and English for documentation, code comments, commits, and pull requests. End replies with `✅` on its own line.
- The minimum system version is macOS 14. Implement and verify macOS only at this stage. Keep the Command Line Tools setup and limit verification claims to the platforms and sync behavior actually tested.
- System Reminders is the sole source of task data. Compute status and sorting on demand. Store only UI preferences locally. When editing a record, write only the fields that changed. Preserve the original record and its other fields.
- Evaluate one-time reminders by calendar day. Keep the system's current occurrence behavior for recurring reminders. Base compatibility claims for sync, recurrence, and private system fields on actual verification.

## File responsibilities

| File | Responsibility |
| --- | --- |
| `App/ReminderModels.swift` | Calendar days, status rules, and sorting |
| `App/ReminderStore.swift` | Permissions, system reads and writes, change refresh, and conflict handling |
| `App/MainView.swift`, `App/AgendaWeek.swift`, `App/ManagementMonthCalendar.swift`, `App/ReminderRow.swift`, `App/ReminderEditor.swift` | Focus views, calendar, management across dates, and list editing |
| `App/AppleEventReminderApp.swift` | App entry point, main window, and menu bar |
| `App/IntegrationChecks.swift` | System read and write checks compiled in Debug builds only |
| `scripts/build.sh`, `App/Info.plist`, `AppleEventReminder.xcodeproj` | Builds, permission descriptions, versioning, and signing |

## Build and validation

Build with `./scripts/build.sh Debug` or `./scripts/build.sh Release`. Keep the `.build/` cache. When adding source files, update the references in the Xcode project as well.

The date and sorting suite contains 61 assertions.

```sh
mkdir -p .build/Tests .build/ModuleCache
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path .build/ModuleCache \
  App/ReminderModels.swift Tests/ReminderRulesTests.swift -o .build/Tests/reminder-rules-tests
.build/Tests/reminder-rules-tests
```

On-device system read and write checks run in Debug only. Quit the running Preview before executing the following commands.

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app" --args --integration-check "$PWD/.build/system-check.json"
```

The checks request Reminders access and create temporary lists with random identifiers in the default account. They operate only on the data they create and clean it up at the end. Check `passed`, `failures`, and the cleanup result in `.build/system-check.json`. Local readback verifies local behavior.

Verify the UI separately. Cover creation, editing, completion and undo, all four focus views, browsing and moving reminders between lists in management, the menu bar, light and dark appearance, and error feedback. A failed save must preserve the draft.

Use the Debug fixture for visual checks. Run `--design-fixture <manifest-file>` to create two dedicated lists and representative reminders. Run `--remove-design-fixture <same-manifest-file>` to remove only the recorded lists whose names still match. Store the manifest in `.build/` or outside the project and confirm the final status is `cleaned`. Use fixture data in screenshots. If date rules and system read or write code are untouched, run the checks relevant to the change.

## App identity and delivery

| Purpose | Standard path | Bundle identifier |
| --- | --- | --- |
| Preview | `.build/Debug/Apple Event Reminder Preview.app` | `com.highestop.apple-event-reminder.preview` |
| Release | `~/Applications/Apple Event Reminder.app` | `com.highestop.apple-event-reminder` |

Quit any running instance with the same bundle identifier before updating. Reuse a single Preview. After verification, build, verify the signature, install, and launch the release. Confirm its installation path, version, and main behavior. Keep reusable build caches and clean up one-time test assets once they are no longer needed.
