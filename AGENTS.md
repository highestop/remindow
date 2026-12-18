# Project Instructions

Remindow is a macOS menu bar companion for Apple Reminders. Use SwiftUI and AppKit. The build script compiles every Swift file in `App/` with the Command Line Tools. There is no Xcode project.

- Read this file and check the working tree before each task. Update from the remote without overwriting local work.
- Use English for project documentation, code comments, commits and pull requests.
- This repository is public, including its history, screenshots, validation records and CI logs. Never commit credentials, personal reminders, real names, contact details, local usernames or paths, machine details, private links or build logs.
- Follow [the product specification](docs/spec.md). Update it alongside user-approved behavior changes. For fixes, add a regression test for the existing contract.
- Reminders owns all tasks, editing, recurrence advancement and syncing. Only write `isCompleted = true` on user action for incomplete reminders in writable lists; never edit other fields, migrate or repair system records, or keep a separate task database. Persist only UI preferences.

## Where to work

| Path | Responsibility |
| --- | --- |
| `App/RemindowApp.swift` | Status item and anchored popover |
| `App/Rules/` | Foundation-only snapshots, recurrence, focus periods, grouping and sorting |
| `App/Store/` | Authorization, EventKit projection, completion writes and system changes |
| `App/Views/`, `Resources/*.lproj` | Panel, filters, rows and English and Simplified Chinese text |
| `App/Debug/`, `Tests/` | In-memory examples, read-only diagnostics and automated tests |
| `scripts/build.sh`, `App/Info.plist` | Version, deployment target, packaging, dSYM extraction and signing |
| `README.md`, `Site/`, `scripts/release.py`, `.github/workflows/pages.yml` | Product guide, website, public release notes, release staging and Pages deployment |

## Website maintenance

- Keep [the product guide](README.md), [the website](Site/) and public release notes up to date alongside visible App changes. Reuse the demo images in `docs/images/` and the icon and license in `Resources/icon-source/`.
- Pushes to `main` deploy the website to GitHub Pages. Preview it first with `./scripts/release.py site` and follow [the release checklist](docs/releases.md).

## Verify the change

- Documentation — check links and examples. Match screenshot language to the document and capture only synthetic data.
- Logic or examples — run `./scripts/test.sh`. Keep example IDs stable in [PreviewFixtures.swift](App/Debug/PreviewFixtures.swift) and update [the expected groups](Tests/PreviewFixturesTests.swift) alongside them.
- Release scripts — run `python3 -B Tests/test_release.py` after changing `scripts/release.py` or the Site export. `./scripts/release.py check` runs it with the other suites.
- UI — check both appearances in English, every sidebar filter, long text, disclosure, keyboard shortcuts, Escape, outside dismissal, repeated clicks and selection after reopening. Check Simplified Chinese only when localized text changes.
- System integration — base claims about fields, recurrence and sync on observed results. State what remains untested. Record releases and significant validation findings in [validation](docs/validation/README.md). Summarize automated suites in one line of totals and describe only manual checks in detail. Keep routine build logs local.

## Preview safely

Quit Preview before rebuilding or switching modes. **Without `--demo`, Preview uses real Reminders when authorized.** For English product screenshots, run the following from the repository root and click the menu bar icon.

```sh
./scripts/build.sh Debug
preview=".build/Debug/Remindow Preview.app"
open "$preview" --args --demo --dark -AppleLanguages '(en)' -AppleLocale en_US
```

- Use `--light` for light appearance or `-AppleLanguages '(zh-Hans)' -AppleLocale zh_CN` for Simplified Chinese.
- Add a state flag to `--demo` only when the change affects that state. Use `--edge-cases` for missing dates, account labels, locations and multiple rules, and `--permission` or `--denied` for the access views. Complete samples 24 and 25 to see an empty filter.
- For an authorized live check, quit Preview and run `open -W --stdout "$PWD/.build/read-check.txt" "$preview" --args --read-check`. This checks the entire accessible store and prints aggregate results. Keep the report local.

## Release and installation

- Preview uses `com.highestop.apple-event-reminder.preview`. Release uses `com.highestop.apple-event-reminder`. These identifiers predate the Remindow name. Keep them so existing Reminders access and preferences carry over.
- Follow [the release checklist](docs/releases.md). Binary releases are on hold until builds are signed with a Developer ID and notarized.
- Use `v<version>-build.<number>` tags for local test builds only (never pushed) and `v<version>` tags (with `Site/releases/<tag>.md`) for public releases.
- When installation is requested, quit the matching instance before replacing `~/Applications/Remindow.app`. Launch the installed copy and verify the version and main behavior.
