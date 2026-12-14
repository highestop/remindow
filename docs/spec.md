# Product Specification

Approved revision: `R2` (2026-12-14). It replaces every earlier requirement.

- `R2`: the sidebar is a single column with two fixed layouts and three widths (`D7`, `S1`, `S15`).
- `R1`: first approved version.

## Goal

- 🎯 Give each reminder a start time and an end time, and surface what needs attention by time: overdue, in progress, not started, and today's items.
- 🍎 Keep the system Reminders data as the only store so iCloud sync and the rest of the Apple ecosystem keep working.
- 🪞 Look and behave like the system Reminders app on macOS, so switching between the two has no learning gap.

## Decisions

| ID | Decision |
| --- | --- |
| `D1` | Data lives in `EKReminder`. Start is `startDateComponents`, end is `dueDateComponents`, completion is `isCompleted`. Calendar events are not used because they have no completion state. |
| `D2` | The app stores only UI preferences (selected sidebar item, sidebar width, lists that show completed reminders). |
| `D3` | Edits write only the fields that changed and leave every other field of the system record untouched. |
| `D4` | Platform is macOS only, minimum macOS 26. |
| `D5` | The first version matches system Reminders as closely as possible. No calendar view, menu bar item, Dock badge, or export. JSON export may come later. |
| `D6` | The interface language follows the system: English and Simplified Chinese. |
| `D7` | The sidebar deliberately differs from system Reminders: smart lists are one column of cards, and the sidebar has exactly three widths instead of free resizing. |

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

| Smart list | Contains incomplete reminders where | Order |
| --- | --- | --- |
| Today | start and end both fall on the current day | earliest end first |
| In Progress | start ≤ now ≤ end | earliest end first |
| Not Started | now < start | earliest start first |
| Overdue | end < now | earliest end first |
| Completed | the reminder is completed | most recently completed first |

- In Progress, Not Started, and Overdue never overlap. Today is a separate view across them.
- Ties sort by title, then creation date. Timed ends come before date-only ends on the same day.
- If stored data has the start after the end, the reminder stays Not Started until the start and becomes Overdue once the end has passed.

## Scenarios

| ID | Scenario |
| --- | --- |
| `S1` | The sidebar shows five smart-list cards in one column, then the lists grouped by account, then Add List at the bottom. Cards have the same height and one of two fixed layouts: compact (icon and count) or wide (icon, name, and count). Completed has no count. List rows follow the same layout: icon and count, or icon, name, and count. Compact items show their name as a tooltip. |
| `S15` | The sidebar has three widths: hidden, compact, and wide. Dragging its edge snaps to compact or wide at the midpoint, never to a width in between. The toolbar button next to the window controls hides and shows the sidebar, which returns at its last width. The width is remembered across launches. |
| `S2` | Selecting a smart list shows its reminders with a large colored title, count, date line, and list name. |
| `S3` | Selecting a list shows its incomplete reminders, a completed count with Clear and Show/Hide, and supports adding reminders. |
| `S4` | Clicking the completion circle completes or reopens a reminder; a just-completed reminder stays briefly before leaving the view. Undo with `⌘Z`. |
| `S5` | `⌘N`, the `+` button, or clicking empty space starts a new reminder inline; Return saves it and starts another; Escape cancels. New reminders in Today and In Progress end today, in Not Started end tomorrow, and in a list have no date. Overdue and Completed cannot add reminders. |
| `S6` | Clicking a title edits it in place. The ⓘ button, double-click, or `⌘I` opens the info popover for title, notes, URL, start, end, priority, and list. Changes save when the popover closes. |
| `S7` | Setting a start after the end moves the end, and the reverse moves the start, so the span stays valid. |
| `S8` | A timed end has a notification at that time, as in the system app. Moving the end moves that notification. Other alarms stay. |
| `S9` | The context menu offers Show Info, Mark as Completed, Move To (lists in the same account), and Delete. Delete and `⌫` remove reminders with undo. |
| `S10` | Lists can be created, renamed, recolored, and deleted (with confirmation). |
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
| `A-UI-SIDEBAR` | P0 | `S1`, `S14`, `S15` | Manual: design fixture, compare with system Reminders in light and dark; compact, wide, hidden, and dragging between them |
| `A-UI-VIEWS` | P0 | `S2`, `S3` | Manual: each smart list and a list with the design fixture |
| `A-UI-EDIT` | P0 | `S4`–`S7`, `S9`–`S11` | Manual: on fixture lists |
| `A-SYNC` | P1 | `S12`, `D1` | Manual: change a reminder in system Reminders and on another iCloud device |

Manual cases need a person or desktop automation because they judge visual parity and cross-device behavior. Results for each build go in [`docs/validation/README.md`](validation/README.md).
