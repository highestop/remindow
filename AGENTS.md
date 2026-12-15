# Project Instructions

Apple Event Reminder is a read-only macOS menu bar companion for Apple Reminders. Use SwiftUI and AppKit. The build script compiles every Swift file in `App/` with the Command Line Tools. There is no Xcode project.

- Read this file and check the working tree before each task. Update from the remote without overwriting local work.
- Use English for project documentation, code comments, commits and pull requests.
- Follow [the product specification](docs/spec.md). Update it alongside user-approved behavior changes. For fixes, add a regression test for the existing contract.
- Keep the app read-only. Reminders owns all tasks. Never write, migrate or repair system records from the app. Persist only UI preferences.

## Where to work

| Path | Responsibility |
| --- | --- |
| `App/AppleEventReminderApp.swift` | Status item and anchored popover |
| `App/Rules/` | Foundation-only snapshots, recurrence, focus periods, grouping and sorting |
| `App/Store/` | Authorization, read-only EventKit projection and system changes |
| `App/Views/`, `Resources/*.lproj` | Panel, filters, rows and English and Simplified Chinese text |
| `App/Debug/`, `Tests/` | In-memory examples, read-only diagnostics and automated tests |
| `scripts/build.sh`, `App/Info.plist` | Version, deployment target, packaging and signing |

## Verify the change

- Documentation — check links and examples. Match screenshot language to the document and capture only synthetic data.
- Logic or examples — run `./scripts/test.sh`. Keep example IDs stable in [PreviewFixtures.swift](App/Debug/PreviewFixtures.swift) and update [the expected groups](Tests/PreviewFixturesTests.swift) alongside them.
- UI — check both appearances and languages, the five filters, long text, disclosure, keyboard shortcuts, Escape, outside dismissal, repeated clicks and selection after reopening.
- System integration — base claims about fields, recurrence and sync on observed results. State what remains untested. Record releases and significant validation findings in [validation](docs/validation/README.md). Keep routine build logs local.

## Preview safely

Quit Preview before rebuilding or switching modes. **Without `--demo`, Preview uses real Reminders when authorized.** For English product screenshots, run the following from the repository root and click the menu bar icon.

```sh
./scripts/build.sh Debug
preview=".build/Debug/Apple Event Reminder Preview.app"
open "$preview" --args --demo --dark -AppleLanguages '(en)' -AppleLocale en_US
```

- Use `--light` for light appearance or `-AppleLanguages '(zh-Hans)' -AppleLocale zh_CN` for Simplified Chinese.
- Combine `--demo` with `--edge-cases`, `--permission`, `--denied` or `--empty` to cover alternative states.
- For an authorized live check, quit Preview and run `open -W --stdout "$PWD/.build/read-check.txt" "$preview" --args --read-check`. This checks the entire accessible store and prints aggregate results. It does not compare local examples against the fixtures. Keep the report local.

## Release and installation

- Preview uses `com.highestop.apple-event-reminder.preview`. Release uses `com.highestop.apple-event-reminder`.
- For a new build, increment `build_number` in `scripts/build.sh`. Run `./scripts/release.py check` locally. Push the matching App tag on the approved main commit. Follow the [private release guide](docs/releases.md) to publish manually from a Mac or GitHub Actions. Only the site gets a Release. Keep Pages disabled.
- When installation is requested, quit the matching instance before replacing `~/Applications/Apple Event Reminder.app`. Launch the installed copy and verify the version and main behavior.
