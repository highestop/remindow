# Agent Instructions

- Read this file at the start of each task. Check the working tree and update from the remote without overwriting existing changes.
- Use Chinese for conversation and English for documentation, code comments, commits, and pull requests. End replies with `✅` on its own line.
- [`docs/spec.md`](docs/spec.md) is the approved product specification. Change behavior only after the user approves a new revision, and update the spec with it.
- System Reminders is the only source of task data. Only read EventKit. Store only UI preferences locally. Do not write, migrate or repair system records.
- Use standard SwiftUI and AppKit controls. Check the native popover in light and dark appearance, with keyboard focus and after dismissal. Base claims about sync, recurrence and field availability on actual checks.

## Code layout

| Path | Responsibility |
| --- | --- |
| `App/AppleEventReminderApp.swift` | Accessory application, template status item, one anchored NSPopover |
| `App/Rules/` | Foundation-only snapshots, focus boundaries, membership and sorting |
| `App/Store/` | Authorization, read-only EventKit projection and system changes |
| `App/Views/` | Filter buttons, day sections, reminder rows, expanded details and repeat text |
| `App/Debug/` | In-memory sample data and read-only aggregate check |
| `Resources/*.lproj` | English and Simplified Chinese strings |
| `scripts/build.sh`, `App/Info.plist` | Build, version, minimum system, signing |

`scripts/build.sh` compiles every Swift file under `App/` with `swiftc`. There is no Xcode project.

## Checks

```sh
mkdir -p .build/Tests .build/ModuleCache
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path .build/ModuleCache \
  App/Rules/*.swift Tests/ReminderRulesTests.swift -o .build/Tests/reminder-rules-tests
.build/Tests/reminder-rules-tests
xcrun swiftc -swift-version 5 -D DEBUG -parse-as-library -module-cache-path .build/ModuleCache \
  App/Rules/*.swift App/Debug/PreviewFixtures.swift Tests/PreviewFixturesTests.swift -o .build/Tests/preview-fixtures-tests
.build/Tests/preview-fixtures-tests
```

Quit Preview before rebuilding or switching modes. Click the menu bar item to open the panel.

```sh
./scripts/build.sh Debug
preview=".build/Debug/Apple Event Reminder Preview.app"
open "$preview" --args --demo --light -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
```

- `--demo` uses the 37 numbered examples in `App/Debug/PreviewFixtures.swift` as of December 15, 2026. The demo never reads or writes Reminders. Keep the IDs stable and update `Tests/PreviewFixturesTests.swift` with the examples.
- Add `--edge-cases` to simulate missing and historical creation dates, a non-local account, an alert and a location in memory. Use `--demo` with `--permission`, `--denied` or `--empty` to check alternate states. Use `--dark` or `--light` to override Preview appearance.
- Check all five counts and filters, disclosure, long metadata, keyboard shortcuts, Escape, repeat clicks, outside dismissal and session selection retention. Use only demo content in screenshots.
- For the read-only system check, run `open -W --stdout "$PWD/.build/read-check.txt" "$preview" --args --read-check` with an existing grant. The check prints only aggregate counts and a PASS or FAIL result, then exits. Keep the report local.
- Record each build's results in [`docs/validation/README.md`](docs/validation/README.md).

## App identity and delivery

| Purpose | Path | Bundle identifier |
| --- | --- | --- |
| Preview | `.build/Debug/Apple Event Reminder Preview.app` | `com.highestop.apple-event-reminder.preview` |
| Release | `~/Applications/Apple Event Reminder.app` | `com.highestop.apple-event-reminder` |

Quit a running instance with the same bundle identifier before replacing it. Bump `build_number` in `scripts/build.sh` for each release. After verification, build, verify the signature, install, launch, and confirm the version and main behavior.
