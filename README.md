# Apple Event Reminder

This repository contains the native macOS menu bar app. It reads Apple Reminders through EventKit, calculates focus periods, groups reminders by deadline and lets you mark incomplete reminders complete. Editing, recurrence advancement and sync stay in Apple Reminders.

[Product guide and downloads](https://github.com/highestop/apple-event-reminder-site#readme) · [Behavior](docs/spec.md) · [Development guide](AGENTS.md) · [Releases](docs/releases.md)

## Run the demo

Use macOS 26 or later and Xcode Command Line Tools with a macOS 26 or newer SDK. Run the scripts from the repository root. No Xcode project or package installation is needed.

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app" --args --demo --dark -AppleLanguages '(en)' -AppleLocale en_US
```

Click the menu bar checkmark. The demo uses 37 in-memory examples with a fixed date of December 15, 2026. To reproduce the guide screenshots, use Shanghai time and expand **06 · Submit month-end expenses** under **In 16 days**.

Quit Preview before rebuilding or switching modes. **Without `--demo`, Preview can read real reminders when authorized.** Use only synthetic data in screenshots and bug reports.

## Make a change

| Work | Start here | Verify |
| --- | --- | --- |
| Dates, recurrence, grouping and sorting | [Rules](App/Rules) | `./scripts/test.sh` |
| Permissions, snapshots, completion and refresh | [Store](App/Store) | [Preview states and read checks](AGENTS.md#preview-safely) |
| Menu bar, filters and rows | [App entry point](App/AppleEventReminderApp.swift) and [views](App/Views) | Both languages and appearances, long text, links and keyboard controls |
| Demo data | [Fixtures](App/Debug/PreviewFixtures.swift) and [expected groups](Tests/PreviewFixturesTests.swift) | `./scripts/test.sh` |
| Packaging and release prep | [Build script](scripts/build.sh) and [release script](scripts/release.py) | `./scripts/release.py check` |

The [local example tool](Tools/LocalExamples/README.md) is separate from the app. Use Preview for routine UI work. Record significant checks in [validation](docs/validation/README.md).

## Prepare a release

Run `./scripts/build.sh Release` to produce `.build/Release/Apple Event Reminder.app` (universal Apple silicon and Intel) alongside `.build/Release/Apple Event Reminder.app.dSYM`. For an isolated test, build, dSYM and packaging check, run `./scripts/release.py check` with Python 3.9 or later.

Follow the [release checklist](docs/releases.md) for tagging (`v<version>-build.<number>` for internal App archives, `v<version>` for public Site releases), local staging (`./scripts/release.py prepare`), optional private App archiving (`./scripts/release.py archive-app`), and syncing the website (`./scripts/release.py sync-site`).
