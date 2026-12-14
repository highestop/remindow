# Product Specification

Approved revision: `R5` (2026-12-14). It replaces every earlier requirement.

- `R5`: adds the `All` smart list (all incomplete reminders, including undated); unifies active smart-list sorting to date-first then time-first (`endDay → startDay → end → start`, dated before undated); aligns all main-window typography to SF Pro Rounded; upgrades right-pane reminder selection and inline Title + Notes editing with native neutral selection fills, hairline inset dividers, modifier multi-select, and keyboard navigation (`S1`, `S2`, `S6`).
- `R4`: pure AppKit sidebar (`NSSplitViewController` + `NSTableView(.sourceList)` + `NSToolbar`) keeps sidebar toggle and Add List in system Reminders' toolbar positions with smooth 60 fps hide/show animation; low-saturation smart-list tile palette, SF Pro Rounded typography, and `New List` / `List Info` sheet match system Reminders (`D7`, `S1`, `S10`, `S15`).
- `R3`: smart lists are one column of one-row tiles as wide as the list rows; the sidebar resizes freely above a minimum width (`D7`, `S1`, `S15`). Replaces `R2`, which had fixed compact and wide widths.
- `R1`: first approved version.

## Goal

- 🎯 Give each reminder a start time and an end time, and surface what needs attention by time: overdue, in progress, not started, and today's items.
- 🍎 Keep the system Reminders data as the only store so iCloud sync and the rest of the Apple ecosystem keep working.
- 🪞 Look and behave like the system Reminders app on macOS, so switching between the two has no learning gap.

## Decisions

| ID | Decision |
| --- | --- |
| `D1` | Data lives in `EKReminder`. Start is `startDateComponents`, end is `dueDateComponents`, completion is `isCompleted`. Calendar events are not used because they have no completion state. |
| `D2` | The app stores only UI preferences (selected sidebar item, lists that show completed reminders). |
| `D3` | Edits write only the fields that changed and leave every other field of the system record untouched. |
| `D4` | Platform is macOS only, minimum macOS 26. |
| `D5` | The first version matches system Reminders as closely as possible. No calendar view, menu bar item, Dock badge, or export. JSON export may come later. |
| `D6` | The interface language follows the system: English and Simplified Chinese. |
| `D7` | The sidebar follows system Reminders in a pure AppKit `NSSplitViewController` + `NSToolbar` layout (Add List and Toggle Sidebar above the sidebar, followed by the sidebar tracking separator, flexible space, New Reminder, and Search) with one deliberate difference: smart lists are one column of one-row tiles (glyph, title, and count; Completed omits count) aligned to the exact width of a selected list row, instead of a two-column grid. |

## Status rules

Status uses the exact current time and updates every minute.

| Data | Resolved start | Resolved end |
| --- | --- | --- |
| Start and end | the start | the end |
| End only | beginning of the end day | the end |
| Start only | the start | end of the start day |
| Neither | no span; the reminder appears only in its list | |

- A date without a time starts at the beginning of that day when it is the start, and lasts until the end of that day when it is the end.
- A timed end includes its whole minute.

| Smart list | Contains reminders where | Order |
| --- | --- | --- |
| Today | incomplete; start and end both fall on the current day | end date, start date, end time, start time |
| In Progress | incomplete; start ≤ now ≤ end | end date, start date, end time, start time |
| Not Started | incomplete; now < start | end date, start date, end time, start time |
| Overdue | incomplete; end < now | end date, start date, end time, start time |
| All | all incomplete reminders (including undated) | dated first by end date, start date, end time, start time; undated last by creation order |
| Completed | completed | most recently completed first |

- In Progress, Not Started, and Overdue never overlap. Today and All are separate views across incomplete reminders.
- Active smart lists always compare calendar dates before clock times (`endDay → startDay → endTime → startTime`). On the same day, timed ends come before date-only ends, and date-only starts come before timed starts. Ties sort by title, then creation date.
- If stored data has the start after the end, the reminder stays Not Started until the start and becomes Overdue once the end has passed.

## Scenarios

| ID | Scenario |
| --- | --- |
| `S1` | The sidebar shows six smart-list tiles in one column (`Today`, `In Progress`, `Not Started`, `Overdue`, `All`, `Completed`), then the lists grouped by account. Tiles have one height and one layout: glyph, title, and count (Completed has no count). Tiles are exactly as wide as a selected list row. |
| `S15` | The sidebar resizes freely between 220 and 360 points. 220 points still shows a whole tile with the longest title and a three-digit count, with room to spare. The toggle button hides and shows it with the system animation, which stays smooth in narrow windows. |
| `S2` | Selecting a smart list shows its reminders with a large rounded colored title, hairline inset row dividers, date line, and list name. |
| `S3` | Selecting a list shows its incomplete reminders, a completed count with Clear and Show/Hide, and supports adding reminders. |
| `S4` | Clicking the completion circle completes or reopens a reminder; a just-completed reminder stays briefly before leaving the view. Undo with `⌘Z`. |
| `S5` | `⌘N`, the `+` button, or clicking empty space starts a new reminder inline (with optional inline Notes); Return saves it and starts another; Escape cancels. New reminders in Today and In Progress end today, in Not Started end tomorrow, and in All or a list have no date. Overdue and Completed cannot add reminders. |
| `S6` | Clicking a reminder row selects it with a subtle neutral highlight (supporting `⌘`-click, `⇧`-click, `↑`/`↓`, `⌘A`, `⌫`, and `Return` to edit). Clicking the title or notes edits inline (revealing the inline Notes field while editing); `Tab` moves between title and notes. The ⓘ button, double-click, or `⌘I` opens the info popover for title, notes, URL, start, end, priority, and list. Changes save when editing ends or the popover closes. |
| `S7` | Setting a start after the end moves the end, and the reverse moves the start, so the span stays valid. |
| `S8` | A timed end has a notification at that time, as in the system app. Moving the end moves that notification. Other alarms stay. |
| `S9` | The context menu offers Show Info, Mark as Completed, Move To (lists in the same account), and Delete. Delete and `⌫` remove reminders with undo. |
| `S10` | Lists can be created, renamed, recolored, and deleted (with confirmation) via a sheet matching system Reminders' `New List` / `List Info` dialog (`Name:` / `Color:` form and single-row circular swatches). |
| `S11` | `⌘F` searches titles and notes of incomplete reminders across lists, grouped by list. |
| `S12` | Changes made in other apps or on other devices appear automatically. |
| `S13` | Without Reminders access, the window explains how to allow it. |
| `S14` | Light and dark appearance, an inactive window, and narrow and wide windows all look native. |

## Known limits

- EventKit does not expose flags, tags, subtasks, sections, images, location alarms editing, or the manual order of a list. The app leaves those untouched. Lists show reminders in creation order.
- The system app does not show the start time. A reminder's end appears there as its date.

## Acceptance cases

| Case | Priority | Scenario | Method |
| --- | --- | --- | --- |
| `A-RULES` | P0 | Status rules, sorting, date text | `Tests/ReminderRulesTests.swift` |
| `A-EK-CREATE` | P0 | `S5`, `S8` | `--integration-check`: `reminder.create`, `reminder.create.alarm` |
| `A-EK-PRESERVE` | P0 | `D3` | `--integration-check`: `reminder.edit.preservesFields` |
| `A-EK-ALARM` | P0 | `S8` | `--integration-check`: `reminder.due.movesAlarm`, `reminder.due.allDayDropsAlarm` |
| `A-EK-COMPLETE` | P0 | `S4` | `--integration-check`: `reminder.complete.undo` |
| `A-EK-MOVE` | P1 | `S9` | `--integration-check`: `reminder.move.keepsRecord` |
| `A-EK-DELETE` | P1 | `S9` | `--integration-check`: `reminder.delete.undo` |
| `A-EK-RULES` | P0 | Status rules on system records | `--integration-check`: `rules.*` |
| `A-UI-SIDEBAR` | P0 | `S1`, `S14`, `S15` | Manual: design fixture, compare with system Reminders in light and dark; minimum and maximum width, hide and show animation (`--sidebar-probe`) |
| `A-UI-VIEWS` | P0 | `S2`, `S3` | Manual: each smart list and a list with the design fixture |
| `A-UI-EDIT` | P0 | `S4`–`S7`, `S9`–`S11` | Manual: on fixture lists |
| `A-SYNC` | P1 | `S12`, `D1` | Manual: change a reminder in system Reminders and on another iCloud device |

Manual cases need a person or desktop automation because they judge visual parity and cross-device behavior. Results for each build go in [`docs/validation/README.md`](validation/README.md).
