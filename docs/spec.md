# Product Specification

The approved revision is `R7` (2026-12-14).

- `R7` preserves the instant of timed reminders across time zones and honors a deadline moved by another app.
- `R6` fixes the sidebar at 220 points, moves the buttons to its trailing edge, shows a count on every tile, and puts All last. List and reminder selections use neutral rounded highlights. Double-clicking a writable list opens its info sheet. Reminder info buttons follow list colors.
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
| `D7` | The AppKit sidebar uses a single column of smart-list tiles as wide as the list rows. Add List and Toggle Sidebar align to the right above the sidebar. New Reminder and Search stay at the right of the main toolbar. |

## Status rules

Status uses the exact current time and updates every minute.

| Data | Resolved start | Resolved end |
| --- | --- | --- |
| Start and end | the start | the end |
| End only | beginning of the end day | the end |
| Start only | the start | end of the start day |
| Neither | no span; the incomplete reminder appears in its list and All | |

- A date without a time starts at the beginning of that day when it is the start, and lasts until the end of that day when it is the end.
- A timed end includes its whole minute.

| Smart list | Contains reminders where | Order |
| --- | --- | --- |
| Today | incomplete; start and end both fall on the current day | end date, start date, end time, start time |
| In Progress | incomplete; start ≤ now ≤ end | end date, start date, end time, start time |
| Not Started | incomplete; now < start | end date, start date, end time, start time |
| Overdue | incomplete; end < now | end date, start date, end time, start time |
| Completed | completed | most recently completed first |
| All | all incomplete reminders (including undated) | dated first by end date, start date, end time, start time; undated last by creation order |

- In Progress, Not Started, and Overdue never overlap. Today and All are separate views across incomplete reminders.
- Active smart lists always compare calendar dates before clock times (`endDay → startDay → endTime → startTime`). On the same day, timed ends come before date-only ends, and date-only starts come before timed starts. Ties sort by title, then creation date.
- If an external edit moves the deadline before the start, display and classify the reminder using the hour before the deadline when both fields have times. Otherwise use the deadline's calendar day. Reading never writes this adjustment back.

## Scenarios

| ID | Scenario |
| --- | --- |
| `S1` | The sidebar shows `Today`, `In Progress`, `Not Started`, `Overdue`, `Completed`, and `All` in order, then lists grouped by account. Each tile displays its glyph, title, and count, including zero. The selected tile has a subtle outer rim. |
| `S15` | The sidebar is 220 points wide when visible. Its divider cannot be dragged. Toggle Sidebar and `⌥⌘S` hide or show it with the system animation. |
| `S2` | Selecting a smart list shows its reminders with a large rounded colored title, hairline inset row dividers, date line, and list name. |
| `S3` | Selecting a list shows its incomplete reminders, a completed count with Clear and Show/Hide, and supports adding reminders. |
| `S4` | Clicking the completion circle completes or reopens a reminder; a just-completed reminder stays briefly before leaving the view. Undo with `⌘Z`. |
| `S5` | `⌘N`, the `+` button, or clicking empty space starts a new reminder inline (with optional inline Notes); Return saves it and starts another; Escape cancels. New reminders in Today and In Progress end today, in Not Started end tomorrow, and in All or a list have no date. Overdue and Completed cannot add reminders. |
| `S6` | The first click selects a reminder immediately, without waiting for a possible double-click. A neutral rounded highlight sits 8 points inside each side of the row. Selection supports `⌘`-click, `⇧`-click, `↑`/`↓`, `⌘A`, `⌫`, and `Return` to edit. Clicking the title or notes starts inline editing and reveals the Notes field. `Tab` moves between title and notes. The ⓘ button appears on hover or selection in the color of the reminder’s own list. The button, a double-click, or `⌘I` opens the info popover for title, notes, URL, start, end, priority, and list. Changes save when editing ends or the popover closes. |
| `S7` | Setting a start after the end moves the end, and the reverse moves the start, so the span stays valid. |
| `S8` | A timed end has a notification at that time, as in the system app. Moving the end moves that notification. Other alarms stay. |
| `S9` | The context menu offers Show Info, Mark as Completed, Move To (lists in the same account), and Delete. Delete and `⌫` remove reminders with undo. |
| `S10` | Add List opens New List. Double-clicking a writable list or choosing Show List Info opens its name and color editor. Renaming preserves the stored color. List icons, headers, completion circles, and ⓘ buttons share the same adaptive preset color or the original custom color. Deletion requires confirmation. |
| `S11` | `⌘F` searches titles and notes of incomplete reminders across lists, grouped by list. |
| `S12` | Changes made elsewhere appear automatically. Timed entries use the system time zone when entered and display the same instant in each device's zone. Calendar days remain local. Edits in the info panel only save fields changed since opening it. |
| `S13` | Without Reminders access, the window explains how to allow it. |
| `S14` | Light and dark appearance, an inactive window, and narrow and wide windows all look native. |

## Known limits

- EventKit does not expose flags, tags, subtasks, sections, images, location alarms editing, or the manual order of a list. The app leaves those untouched. Lists show reminders in creation order.
- The system app does not show the start time. A reminder's end appears there as its date.
- A missing time zone means local wall time. Some accounts drop the zone when removing a deadline or its time. The original instant cannot be inferred from those fields alone.

## Acceptance cases

| Case | Priority | Scenario | Method |
| --- | --- | --- | --- |
| `A-RULES` | P0 | Status rules, sorting, date text | `Tests/ReminderRulesTests.swift` |
| `A-EK-CREATE` | P0 | `S5`, `S8` | `--integration-check`: `reminder.create`, `reminder.create.alarm` |
| `A-EK-PRESERVE` | P0 | `D3`, `S10` | `--integration-check` checks `reminder.edit.preservesFields` and `lists.rename.preservesColor` |
| `A-EK-ALARM` | P0 | `S8` | `--integration-check`: `reminder.due.movesAlarm`, `reminder.due.allDayDropsAlarm` |
| `A-EK-COMPLETE` | P0 | `S4` | `--integration-check`: `reminder.complete.undo` |
| `A-EK-MOVE` | P1 | `S9` | `--integration-check`: `reminder.move.keepsRecord` |
| `A-EK-DELETE` | P1 | `S9` | `--integration-check`: `reminder.delete.undo` |
| `A-EK-RULES` | P0 | Status rules on system records | `--integration-check`: `rules.*` |
| `A-UI-SIDEBAR` | P0 | `S1`, `S10`, `S14`, `S15` | `Tests/SidebarTests.swift`, `--sidebar-probe`, and manual checks of dragging, button placement, and List Info in both appearances |
| `A-UI-VIEWS` | P0 | `S2`, `S3` | Manual: each smart list and a list with the design fixture |
| `A-UI-EDIT` | P0 | `S4`–`S7`, `S9`–`S11` | Manual: on fixture lists |
| `A-SYNC` | P1 | `S12`, `D1` | Manual: change a reminder in system Reminders and on another iCloud device |

Manual cases need a person or desktop automation because they judge visual parity and cross-device behavior. Results for each build go in [`docs/validation/README.md`](validation/README.md).
