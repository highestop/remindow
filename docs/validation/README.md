# Validation records

## 1.0.0 (25)

Sidebar revision `R3`. Same environment as 1.0.0 (23). Screenshots use the Debug design fixture, which was removed afterward (`cleaned`).

| Case | Result |
| --- | --- |
| `A-RULES` | 110 of 110 assertions pass in Asia/Shanghai and America/Los_Angeles |
| `A-EK-*`, `A-EK-RULES` | All integration checks pass, temporary lists cleaned |
| `A-UI-SIDEBAR` | Tiles are one column, one row each, 40 pt high; their edges line up with list icons and counts. Dividing at 200 and 1000 points gives 220 and 360. At 220 the longest title and count fit with room to spare |
| Hide and show | `--sidebar-probe`, optimized build, 60 Hz display, final batch of 8 runs: about 61 frames per animation, all at 16.7 ms except the first one or two frames (up to about 42 ms, 0 to 2 dropped per animation). Main-thread samples show only AppKit window and toolbar layout, about 9 ms per frame, and none of the app's own code. One earlier batch of 5 runs dropped 5 to 12 frames; its cause was not found and later batches did not reproduce it |
| Release | Installed at `~/Applications/Apple Event Reminder.app`, version `1.0.0 (25)`, `arm64` and `x86_64`, signature verified, launched |

| Minimum width (220 pt) | Maximum width (360 pt) |
| --- | --- |
| ![Sidebar at minimum width](sidebar-min.jpg) | ![Sidebar at maximum width](sidebar-max.jpg) |

## 1.0.0 (23)

Environment: Mac mini, macOS 27.2.1, Command Line Tools with Swift 6.4.2, Asia/Shanghai. The Reminders data on this Mac uses only a local (On My Mac) account. Screenshots use the Debug design fixture (lists `Work` and `Personal`), which was removed afterward.

| Case | Result |
| --- | --- |
| `A-RULES` | 110 of 110 assertions pass in Asia/Shanghai and America/Los_Angeles |
| `A-EK-*`, `A-EK-RULES` | 15 of 15 integration checks pass, temporary lists cleaned |
| `A-UI-SIDEBAR`, `A-UI-VIEWS` | Checked against system Reminders with the same fixture: every smart list, a list, light and dark appearance, active and inactive window |
| `A-UI-EDIT` | Info popover opens with `⌘I` and shows the stored fields. Inline entry, title editing, context menu, and search were not driven by automation in this round |
| `A-SYNC` | Not verified. Needs an iCloud Reminders account; this Mac has only a local account |
| Release | Installed at `~/Applications/Apple Event Reminder.app`, version `1.0.0 (23)`, `arm64` and `x86_64`, signature verified, launched and showed the fixture data |

| System Reminders | This app, Today | This app, list (dark) |
| --- | --- | --- |
| ![System Reminders Today](native-today.jpg) | ![Today](today-light.jpg) | ![Work list in dark appearance](list-dark.jpg) |

[Work list in light appearance](list-light.jpg)

## EventKit observations

- A reminder saved with only a due date reads back with a start: midnight of the due day for a date-only due, the due time itself for a timed due.
- A date-only start saved next to a timed due date reads back as midnight with a time.
- Timed components read back without a time zone on the local account.
- Moving a reminder between lists in the same account keeps its identifier.
- `calendars(for:)` returns lists in the same order as the system sidebar.

The app reads a start equal to the due date as no start, and a midnight start as date-only. Both keep the same moment and status.
