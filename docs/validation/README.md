# Validation records

## 1.0.0 (31)

Revision `R7` on macOS 27.2.1, based on `bdc6a5e` with the build 30 changes.

| Check | Result |
| --- | --- |
| Tests | All 137 rules assertions, sidebar checks and 17 EventKit checks passed. The independent reader confirmed whole minutes, zones, and preservation of a deadline edited by another client during a local note edit. All test lists were removed. |
| System Reminders | In a temporary local list, changing the deadline time or date kept the 09:00 Shanghai start. Moving the deadline before the start produced a one-hour effective range ending at the new deadline. All-day edits retained calendar dates. |
| Time zones | A fresh process resolved the same start as 09:00 in Shanghai, 10:00 in Tokyo and 17:00 the previous day in Los Angeles. Two-device iCloud sync remains unverified. |
| Limit | Removing the deadline or its time in Reminders returned the start as 01:00 with no zone. The app honors that floating value. It adds no marker and performs no migration. |
| Release | Installed and verified the signed universal app. Existing dates and counts matched build 30. Bundle totals rose from 1,888,707 to 1,905,203 bytes and the executable from 1,466,272 to 1,482,768 bytes. CPU time remained at 1.20 seconds over five idle seconds, with no child processes at either endpoint. |

## 1.0.0 (30)

Revision `R6` on macOS 27.2.1, based on `6932bdf` with the build 29 sidebar changes.

| Check | Result |
| --- | --- |
| Row selection (`S6`) | Starting from row 1 in All, clicked the detail area of rows 2, 3, 1, 2, 1, 3. With three visible reminders, the median time from local mouse-up handling to the list’s selection `onChange` fell from 369.8 ms (360.3–377.0) to 9.3 ms (9.1–10.7). Both samples used temporary Debug instrumentation and exclude display presentation. |
| Interaction | Verified rapid cross-row clicks, arrow keys, `⌘`-click, `⇧`-click, title editing and cancellation, double-click, and the ⓘ button. Checked light and dark appearances and both sidebar states. Repeated selection, multi-selection, and double-click checks in the installed app. |
| Tests | All 119 rules assertions and the sidebar checks passed. |
| Release | Installed and launched the signed universal build. The installed files matched the build. Bundle file totals rose from 1,887,443 to 1,888,707 bytes and the executable from 1,465,008 to 1,466,272 bytes. CPU time remained at 1.87 seconds over five idle seconds with no child processes at either endpoint. |

## 1.0.0 (29)

Revision `R6` on macOS 27.2.1, based on `8ce59f9`.

| Check | Result |
| --- | --- |
| Rules | All 119 assertions passed, including the sidebar order. |
| Sidebar components | `Tests/SidebarTests.swift` passed for counts of 0, 2, and 123, hit testing, accessibility labels, preset and custom colors, and purple in light and dark appearances. |
| Sidebar width | The Debug probe hid and showed the sidebar twice at window widths of 680 and 1000 points. At both widths, requests for 200, 1000, and 240 points all yielded 220 points. Only the leading flexible space disappeared during collapse. The buttons remained visible. |
| Interaction | Checked dragging in both directions, the toolbar toggle, `⌥⌘S`, tile clicks, list double-click, the context menu, neutral row selection, and the list-colored ⓘ button. Checked light and dark appearances and inactive windows. |
| EventKit | All 16 checks passed in two consecutive runs with an independent reader reset before each read. This resolved missing readbacks in earlier runs. Renaming preserved the stored color. All temporary lists were removed. |
| Release | Installed and launched `1.0.0 (29)` from `~/Applications`. The signed universal app matched the build. File size totals changed from 1,887,107 to 1,887,443 bytes, and the executable from 1,464,672 to 1,465,008 bytes. Process CPU time stayed at 1.77 seconds over a five-second idle sample with no child processes at the end. |

## 1.0.0 (28)

Revision `R5`: adds the `All` smart list, date-first then time-first smart-list sorting (`endDay → startDay → end → start`), unified SF Pro Rounded typography across the main window, and native right-pane selection & inline Title/Notes editing (`RemindersUICore` neutral row selection, hairline inset separators, modifier multi-select, and keyboard navigation). Same environment as 1.0.0 (23). Screenshots use the Debug design fixture, which was removed afterward (`cleaned`).

| Case | Result |
| --- | --- |
| `A-RULES` | 118 of 118 assertions pass in Asia/Shanghai and America/Los_Angeles (including `.all` membership and date-first then time-first sorting) |
| `A-EK-*`, `A-EK-RULES` | 15 of 15 integration checks pass, temporary lists cleaned |
| Hide and show | `--sidebar-probe`, optimized build, 60 Hz display: `0` dropped frames during motion at both `700 pt` and `1000 pt`, `0` toolbar rearrangements, widths clamped to `220–360 pt` |
| `A-UI-SIDEBAR`, `A-UI-VIEWS` | Verified `All` (light & dark) and `Today` (light) with 6 smart-list tiles, SF Pro Rounded typography, and hairline inset row dividers |
| Release | Installed at `~/Applications/Apple Event Reminder.app`, version `1.0.0 (28)`, `arm64` and `x86_64`, signature verified, launched |

| All (light) | All (dark) | Today (light) |
| --- | --- | --- |
| ![All in light appearance](all-light.jpg) | ![All in dark appearance](all-dark.jpg) | ![Today in light appearance](today-light.jpg) |

## 1.0.0 (27)

Revision `R4`: pure AppKit `NSSplitViewController` + `NSTableView(.sourceList)` + `NSToolbar` (native Reminders toolbar order), lightweight idle `Text` rows in the detail list, calibrated low-saturation smart-list tile gradients (`RemindersUICore` palette), SF Pro Rounded / SF Pro typography, and native `New List` / `List Info` sheet. Same environment as 1.0.0 (23). Screenshots use the Debug design fixture, which was removed afterward (`cleaned`).

| Case | Result |
| --- | --- |
| `A-RULES` | 110 of 110 assertions pass in Asia/Shanghai and America/Los_Angeles |
| `A-EK-*`, `A-EK-RULES` | 15 of 15 integration checks pass, temporary lists cleaned |
| `A-UI-SIDEBAR` | All five smart-list tiles span the exact same pixel columns as a selected list row (`20` to `459` at 2x, `220.0 pt` wide inside a `240.0 pt` sidebar). Dividing at `200`, `1000`, and `240` points gives `220`, `360`, and `240` in a `1000 pt` window (`220`, `340`, `240` at `700 pt`; `220`, `320`, `240` at `680 pt`) |
| Hide and show | `--sidebar-probe` (continuous frame intervals across toggle boundaries), optimized build, 60 Hz display, 2 hides and 2 shows per run: `700 pt` window (3 runs) dropped `0` frames across all 850 frames (`maxIntervalMs = 16.67`); `1000 pt` window (3 runs) dropped `0` frames in 2 runs and `3` single-vsync ticks (`maxIntervalMs = 33.34`) in 1 run; `680 pt` window dropped `0` frames during motion (`maxIntervalMs = 33.34` on idle collapsed ticks); `0` toolbar rearrangements across all runs |
| `A-UI-VIEWS`, `A-UI-EDIT` | Verified Light and Dark appearance for Today, Work list, and `New List` sheet against system Reminders |
| Release | Installed at `~/Applications/Apple Event Reminder.app`, version `1.0.0 (27)`, `arm64` and `x86_64`, signature verified, launched |

| Today (light) | Work list (light) | Work list (dark) | New List sheet |
| --- | --- | --- | --- |
| ![Today in light appearance](today-light.jpg) | ![Work list in light appearance](list-light.jpg) | ![Work list in dark appearance](list-dark.jpg) | ![New List sheet](list-editor.jpg) |

## 1.0.0 (26)

Sidebar revision `R3` with the toolbar change. Same environment as 1.0.0 (23). Screenshots use the Debug design fixture, which was removed afterward (`cleaned`).

| Case | Result |
| --- | --- |
| `A-RULES` | 110 of 110 assertions pass in Asia/Shanghai and America/Los_Angeles |
| `A-EK-*`, `A-EK-RULES` | 15 of 15 integration checks pass, temporary lists cleaned |
| `A-UI-SIDEBAR` | Tiles span the same pixel columns as a selected list row (66 to 505 at 2x, measured at each tile's center). Dividing at 200 and 1000 points gives 220 and 360. The toggle button hides and shows the sidebar when the window is in the background |
| Hide and show | `--sidebar-probe`, optimized build, 60 Hz display, 3 runs each at 700 and 1000 point windows, 2 shows and 2 hides per run: at most 1 dropped frame per animation, none at 1000, no toolbar rearrangement. With the buttons above the sidebar (1.0.0 (25)), showing it in a 700 point window dropped 5 to 8 frames (up to 116 ms) while the toolbar moved them into its overflow menu and shrank the search field |
| Release | Installed at `~/Applications/Apple Event Reminder.app`, version `1.0.0 (26)`, `arm64` and `x86_64`, signature verified, launched |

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
