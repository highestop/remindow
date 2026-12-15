# Apple Event Reminder

A read-only menu bar companion to Apple Reminders on macOS 26 or later. See what deserves attention before the deadline, including the next monthly or yearly task.

Click the checkmark between two lines in the menu bar. The panel opens on **In Progress**. Expand a reminder to see its focus dates and details. Click its URL to open it in the default app. Click the round checklist button next to the power button to edit or complete items in the system app. The power button quits the companion.

## When a reminder appears

| Deadline | What Reminders provides | In Progress |
| --- | --- | --- |
| Dec 31 | Monthly repeat | Dec 1–31 |
| Dec 31 | Yearly repeat | Jan 1–Dec 31 |
| Dec 31 | No repeat, created Dec 15 | Dec 15–31 |
| Dec 31 | No repeat or creation date | Dec 31 only |

The repeat rule takes precedence over creation time. Otherwise, focus starts on the creation day if available. The first line below each title shows the focus period, due time and repeat schedule. The second shows the list and related icons. Expand the row for the full title and creation time when available. A reminder stays current through its entire due day.

| Shortcut | View | Contents |
| --- | --- | --- |
| ⌘1 | Today | Unfinished items due today |
| ⌘2 | In Progress | Active focus periods, including today’s deadlines |
| ⌘3 | Overdue | Unfinished items due before today |
| ⌘4 | Not Started | Focus starts after today |
| ⌘5 | Completed | Finished items, most recent first |

The shortcuts work while the panel has keyboard focus. Press Escape to dismiss it. Unfinished reminders without deadlines stay in Reminders.

## Privacy and system data

- macOS asks for full Reminders access. The companion only reads through EventKit. It keeps no separate database and creates no alerts. Reminders handles syncing.
- Updating from version 1 leaves all reminder fields intact. The companion ignores the old start field.
- The panel shows each reminder’s list and priority. System-only details such as list folders, flags, tags, attachments and subtask relationships remain in Reminders.
- If access is disabled, open System Settings → Privacy & Security → Reminders and allow Apple Event Reminder.

## Build

Install the Apple Command Line Tools. Quit any running Preview, then run

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app"
```

For an in-memory demo, add `--args --demo` to the open command. Build the signed universal app with `./scripts/build.sh Release`. See the [focus rules](docs/spec.md) and [development guide](AGENTS.md).
