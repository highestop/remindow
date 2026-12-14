# Apple Event Reminder

A Mac app that works like the system Reminders app, with a start and an end time on every reminder and smart lists that show what needs attention right now. Your reminders stay in Reminders, so iCloud keeps them in sync with your other devices. Requires macOS 26 or later.

## Smart lists

| List | Shows incomplete reminders that |
| --- | --- |
| 📅 Today | start and end today |
| 🕒 In Progress | have started and not yet ended |
| 🗓️ Not Started | start later |
| ❗ Overdue | have ended |
| ✅ Completed | are completed |

- In Progress, Not Started, and Overdue never overlap. Today is a separate view of today's items.
- A reminder with only an end date starts at the beginning of that day. A date without a time lasts the whole day.
- Lists sort by the earliest end, except Not Started (earliest start) and Completed (most recent first).
- Reminders without dates appear only in their list.

See [the specification](docs/spec.md) for the exact rules.

## Use it like Reminders

- Click the circle to complete a reminder, and `⌘Z` to undo.
- Press `⌘N`, click `+`, or click below the last reminder to add one. Press Return to add the next one.
- Click a title to rename it. Click ⓘ, double-click, or press `⌘I` to set notes, a URL, start and end dates and times, priority, and the list.
- Right-click a reminder to move it to another list or delete it.
- Click Add List at the bottom of the sidebar to add a list. Right-click a list to rename, recolor, or delete it.
- Drag the sidebar edge to switch between compact (icons and counts) and wide (with names). Click the sidebar button next to the window controls to hide or show it.
- Press `⌘F` to search all lists. Press `⇧⌘H` to show or hide completed reminders in a list.

## Your data

- Reminders are read and written through EventKit. The app keeps no copy and no account.
- The start time is the reminder's start date in the system. The system Reminders app doesn't show it. The end is the reminder's due date, which is what the system app shows.
- Edits change only the fields you edit. Flags, tags, subtasks, and other data the system doesn't share with apps stay as they are.
- A timed end gets a notification at that time, as in the system app.

## Build and run

Install the Apple Command Line Tools, then:

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app"
```

To install the release, quit any running copy first:

```sh
./scripts/build.sh Release
mkdir -p "$HOME/Applications"
ditto ".build/Release/Apple Event Reminder.app" "$HOME/Applications/Apple Event Reminder.app"
open "$HOME/Applications/Apple Event Reminder.app"
```

The release is a universal binary with an ad hoc signature. See [AGENTS.md](AGENTS.md) for development and checks.
