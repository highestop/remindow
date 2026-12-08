# Apple Event Reminder

Work through reminders in deadline order and manage them in their system lists. Apple Event Reminder runs on macOS 14 or later.

## Focus views

| View | Incomplete reminders shown |
| --- | --- |
| Day | Reminders due on the selected date, including multi-day reminders that end that day. Use the week strip to change dates, the calendar button to jump to a date, and Today or `⌘T` to return to today. |
| Current Focus | Reminders that have started and have not passed their due date, including both endpoints of a date range. |
| Upcoming | Reminders whose start date is after today. A reminder with only a due date uses that date as its start date. |
| Overdue | Reminders whose due date is before today. |

All four views sort by due date, earliest first. Within a day, reminders with specific due times come before all-day reminders. A dot under a date indicates an incomplete reminder due that day. Expand the Completed section in the Day view to see finished reminders. Use `⌘1` through `⌘4` to switch views. Click a completion button or select a reminder and press Space to complete it. Press `⌘Z` to undo. The menu bar lets you view and complete reminders in Current Focus, and the Dock shows the focus count.

## Manage reminders

- Use `⌘5` or All Reminders in the sidebar to browse across dates. Groups correspond to system reminder lists and include completed and unscheduled reminders. You can also open a specific list and filter by completion status. Use the More Actions menu to export the current results as JSON.
- Use `⌘6` or the schedule calendar in the sidebar to plan reminders and filter by list and completion status. Multi-day reminders extend from their start date through their due date and use their list color. Select a date to view its reminders in a side pane on a wide window or a popover on a narrow window. You can add or complete reminders there. Click a reminder on the calendar to edit it. Unscheduled contains reminders with no due date.
- Press `⌘N` to start a reminder and Return to add it. Reminders created in list management are unscheduled by default. Reminders created from the Day view or the calendar start with the selected date. Double-click a reminder to edit its list, notes, start date, due date, or due time. Use the calendar button to choose a date or shift the entire date range.
- Right-click a reminder to move it to another writable list in the same account or delete it. Create lists from the sidebar. Use list management to rename, recolor, or delete lists. New lists go into the default Reminders account.
- Press `⌘F` to search. In management views, search matches the selected list across all dates. Clearing the search restores the original view. In a list, use the Up and Down arrow keys to select a reminder and Return to edit it. Collapsing quick entry preserves the draft.

## Data and compatibility

- The app reads and writes system reminders directly through EventKit. Grant Reminders access on first use. Edits and moves update only the fields that changed, and deletion removes the system record.
- You can adjust the due time of a reminder whose start time has a time zone. The app retains a specific due time for these reminders because switching them to all-day can change the original start time.
- Status is based on calendar days. Specific due times determine the order within a due date. Existing recurring reminders use the system's current occurrence and completion behavior. The system handles existing notifications.
- The system handles cross-device sync for iCloud lists. Validation to date covers local macOS behavior.

See the [reason for building the app](https://github.com/highestop/apple-event-reminder/issues/6) and the [early requirements discussion](https://github.com/highestop/apple-event-reminder/issues/1).

## Build and run

Install the Apple Command Line Tools to build the app.

Run the development preview.

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app"
```

Quit any running release instance before installing the new build.

```sh
./scripts/build.sh Release
mkdir -p "$HOME/Applications"
ditto ".build/Release/Apple Event Reminder.app" "$HOME/Applications/Apple Event Reminder.app"
open "$HOME/Applications/Apple Event Reminder.app"
```

The release is a universal binary for Apple silicon and Intel and uses an ad hoc code signature. See [AGENTS.md](AGENTS.md) for validation steps.

## UI components

`App/ReminderDesign.swift` defines roles for headings, body text, and metadata, along with spacing, corner radii, and semantic colors. Focus lists, the calendar agenda, and the menu bar share reminder titles and completion controls. The week strip and both calendars share date numbers and selection states. A ring marks today. A fill and outline mark the selected date. Editors share action layouts and feedback.

Reuse the component for the same visual or interaction role when adding UI. Check narrow and wide windows, light and dark appearance, and keyboard focus. List colors come from system Reminders. Actions follow the system accent color. Toolbars, form controls, and focus use native SwiftUI behavior.
