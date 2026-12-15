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

## Website maintenance

- Maintain [the website and product guide](Site/) here, alongside visible App changes. Reuse the demo images in `docs/images/` and the icon and license in `Resources/icon-source/`. Keep reviews and working material private.
- Follow [the manual checklist](docs/releases.md) even for site-only changes. Mirror only the final seven files. Skip unchanged snapshots. Keep private references, App history and release artifacts out of the Site Git tree.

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
- For every release, follow [the manual checklist](docs/releases.md). Bump the build number, tag approved App main, package locally, review, mirror the website if changed, then publish the same ZIP and checksum to Site. Only Site gets a Release. Keep both repositories private and Pages disabled during testing.
- When installation is requested, quit the matching instance before replacing `~/Applications/Apple Event Reminder.app`. Launch the installed copy and verify the version and main behavior.
