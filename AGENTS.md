# Agent Instructions

- Read this file at the start of each task. Check the working tree and update from the remote without overwriting existing changes.
- Use Chinese for conversation and English for documentation, code comments, commits, and pull requests. End replies with `✅` on its own line.
- [`docs/spec.md`](docs/spec.md) is the approved product specification. Change behavior only after the user approves a new revision, and update the spec with it.
- System Reminders is the only source of task data. Store only UI preferences locally. Write only changed fields and keep everything else in the system record.
- Match the system Reminders app on the current macOS before adding anything of our own. Use standard SwiftUI and AppKit controls. Check light and dark appearance, inactive windows, and narrow and wide windows.
- Base claims about sync, recurrence, and fields EventKit doesn't expose on actual checks.

## Code layout

| Path | Responsibility |
| --- | --- |
| `App/Rules/` | Status, sorting, search, and date text. Foundation only, covered by the rules tests |
| `App/Store/` | Access, EventKit reads and writes, change observation, alarms, and undo |
| `App/Views/` | Window, sidebar, reminder list and rows, info popover, list editor, menu commands |
| `App/Components/` | Shared visual pieces. See [`App/Components/README.md`](App/Components/README.md) |
| `App/Debug/` | Debug-only integration checks, design fixture, and data survey |
| `Resources/*.lproj` | English and Simplified Chinese strings |
| `scripts/build.sh`, `App/Info.plist` | Build, version, minimum system, signing |

`scripts/build.sh` compiles every Swift file under `App/` with `swiftc`. There is no Xcode project.

## Checks

Rules and sidebar tests

```sh
mkdir -p .build/Tests .build/ModuleCache
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path .build/ModuleCache \
  App/Rules/*.swift Tests/ReminderRulesTests.swift -o .build/Tests/reminder-rules-tests
.build/Tests/reminder-rules-tests
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path .build/ModuleCache \
  App/Rules/*.swift App/Components/{ListIcon,SmartListStyle,SmartListTile}.swift \
  Tests/SidebarTests.swift -o .build/Tests/sidebar-tests
.build/Tests/sidebar-tests
```

System checks run in Debug builds only. Quit the running Preview first.

```sh
./scripts/build.sh Debug
open -W ".build/Debug/Apple Event Reminder Preview.app" --args --integration-check "$PWD/.build/integration-check.json"
```

They create two temporary lists in the default account, touch only their own data, and delete the lists at the end. Check `passed`, `failures`, and `cleanup` in the report.

Other Debug tasks, each followed by an output path:

- `--design-fixture`: creates the lists `Work` and `Personal` with sample reminders for screenshots. Keep the manifest in `.build/`.
- `--remove-design-fixture`: removes only the recorded lists whose names still match. Confirm `status` is `cleaned`.
- `--sidebar-probe`: hides and shows the sidebar twice, records every display frame and any toolbar rearrangement, then requests divider positions of 200, 1000, and 240 points. Each should leave the sidebar at 220 points. Add `--probe-window-width <points>` to test a narrow window. For smoothness numbers, build with optimization; Debug builds are unoptimized.
- `--survey`: read-only aggregate counts of how existing reminders use start dates, due dates, and alarms. It records no titles or names.

Record each build's results in [`docs/validation/README.md`](docs/validation/README.md).

## App identity and delivery

| Purpose | Path | Bundle identifier |
| --- | --- | --- |
| Preview | `.build/Debug/Apple Event Reminder Preview.app` | `com.highestop.apple-event-reminder.preview` |
| Release | `~/Applications/Apple Event Reminder.app` | `com.highestop.apple-event-reminder` |

Quit a running instance with the same bundle identifier before replacing it. Bump `build_number` in `scripts/build.sh` for each release. After verification, build, verify the signature, install, launch, and confirm the version and main behavior.
