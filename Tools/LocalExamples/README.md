# Local Reminders examples

This developer tool builds separately from both apps. It uses the Chinese examples in [PreviewFixtures.swift](../../App/Debug/PreviewFixtures.swift). For screenshots, use Preview with `--demo` so personal reminders stay out of view.

Run from the repository root on macOS with the Command Line Tools installed.

| Command | Effect |
| --- | --- |
| `./Tools/LocalExamples/run.sh` | Print the four sample lists and 37 example numbers offline. |
| `./Tools/LocalExamples/run.sh --test` | Test the plan with synthetic inputs offline. |
| `./Tools/LocalExamples/run.sh --check` | Compare managed local examples with the fixtures. Return a nonzero exit code if any are missing or changed. |
| `./Tools/LocalExamples/run.sh --add-missing` | Create absent sample lists and append examples never registered before. Read them back to verify the result. |

Only the last two commands request Reminders access. They inspect calendar names for collisions and fetch records only from registered local lists. Before adding anything, check the reported missing numbers. Run the tool only when explicitly asked to work with local examples.

## Ownership and limits

- Keep `~/Library/Application Support/AER Local Examples/local-examples.json` private. It maps list names and example numbers to system identifiers. For an existing installation, put the original importer's `local-examples.json` with its `lists` and `records` dictionaries there before checking. Keep this file out of Git.
- A fresh import requires one writable local Reminders source. The tool stops on name collisions, changed lists, unrecognized or duplicate records, missing registered IDs or conflicting fields. It never adopts lists by name, edits existing reminders or deletes anything.
- Dates stay fixed. Reminders assigns creation times, so the tool reports differences separately. Focus periods and filter counts can differ from Preview. Only historical alarms on completed examples are allowed.
- Writes to Reminders and the ownership file are separate. If interrupted, run `--check` before continuing. An unregistered list or record blocks further additions. Preserve the original ownership file for inspection.
