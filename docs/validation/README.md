# Validation records

## 2.0.0 (37)

Revision `R13` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the build 32 method was `fadfb79c2812cf59b83a84e8442d4d8f158ed80fbd487be7aafab4c5873c581b`.

| Check | Result |
| --- | --- |
| Data | The 37 numbered examples passed ordering and membership tests in both languages. A local comparison matched all 37 entries, including creation times to the minute and normalized recurrence details. The read-only EventKit check and installed filters returned 8, 21, 3, 7 and 4. All 227 rule checks passed. |
| Rows | English light and Chinese dark previews showed a single title line with a trailing ellipsis for item 04. Expanding revealed its full title, creation time and URL. Item 10 showed its focus dates, deadline time and repeat label above its list. Verified completion times, keyboard shortcuts, Escape and retained selection after reopening. |
| Delivery | The installed universal app matched the signed build. Bundle files totaled 1,082,110 bytes and the executable 658,096 bytes, down 1,746 and 1,776 bytes from build 36. CPU time held at 0.15 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `3729e5af1314426a1225ec3cf7e70fc3fb240186be7881e088882d7606f951e8`. |

These screenshots use synthetic reminders. The two versions use different sample sets.

| Previous sidebar | Menu bar focus periods | Expanded details |
| --- | --- | --- |
| ![Version 1 Today list](today-light.jpg) | ![Version 2 focus periods](focus-light.png) | ![Version 2 full title and dates](focus-details-dark.png) |

## 2.0.0 (36)

Revision `R12` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the build 32 method was `be676b68752255b66d0260f4843d83d484fd3b82f983ec37620f400eb886b03d`.

| Check | Result |
| --- | --- |
| Headings | The English light and Chinese dark previews kept the 3,652-day offset and the full 2016 date on one line. Both labels used the same rounded bold font. Checked future dates, disclosure, filter shortcuts, Escape and reopening. |
| Data | All 227 checks passed. The read-only EventKit check matched the installed counts. The all-day example due on December 15, 2016 sorted first in Overdue. |
| Delivery | The installed universal app matched the signed build. Bundle files totaled 1,083,856 bytes and the executable 659,872 bytes, unchanged from build 35. CPU time held at 0.17 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `33e1b2c6f3506934a7d181dc2b8a62f5484526a50b254093b061e130bcde524f`. |

## 2.0.0 (35)

Revision `R11` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the build 32 method was `1538b63b7a10b494de260b83913677c151c61dccf680bee80629387600bf27a6`.

| Check | Result |
| --- | --- |
| Day headings | English light and Chinese dark previews showed 3, 16 and 47 days on the left in the original bold rounded style. Dates appeared on the right with the year for January 2027. Yesterday was red in Overdue. Both today headings stayed single. |
| Interaction and data | Checked all five filters, disclosure, shortcuts, Escape and selection after reopening. All 227 checks passed. The installed counts matched the read-only EventKit check. |
| Delivery | The installed universal app matched the signed build. Bundle files totaled 1,083,856 bytes and the executable 659,872 bytes, unchanged from build 34. CPU time held at 0.16 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `48a88d0948f22174bd2996c8c0ecd52c80a808222460034f6996ed177e207c1a`. |

## 2.0.0 (34)

Revision `R10` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the build 32 method was `7f84899c1fc1abd434e242573585bb3f2d252b8fb96ad659e24ac591c250df92`.

| Check | Result |
| --- | --- |
| Layout | Checked English light and Chinese dark previews. Daily, weekly and two-month repeat labels matched the list caption. Creation times stayed on the right. Expanding a truncated list showed its full name. |
| Interaction | The sample URL opened the default browser, Safari. Checked filter shortcuts, Escape and selection retention after reopening. |
| Data | All 227 checks passed. The read-only EventKit check passed and the installed app showed matching counts for all five filters. |
| Delivery | The signed universal app matched the installed files. Bundle files totaled 1,083,856 bytes and the executable 659,872 bytes, each up 1,008 bytes from build 33. CPU time held at 0.15 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `9bd1f0c63f99a88625a568ea974feb9759a8304826f5675720ddcb93cd26f336`. |

## 2.0.0 (33)

Revision `R9` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the build 32 method was `a83bbd2bc37b0c858940bb6ef67f4b3b08173f280f0cb603568ff53b2931fe1c`.

| Check | Result |
| --- | --- |
| Filters and rows | All 227 assertions passed. Verified Today first, In Progress initially selected, ⌘1 and ⌘2, Escape, caption-sized long list names, spacing without row dividers, the Focus period label and both circular header buttons in the English light Preview. |
| Data | The read-only EventKit check passed. Local records retained their list names and omitted the account prefix. |
| Appearance and launch | Checked the Chinese dark layout offscreen with in-memory sample reminders. The workspace resolved the button target to Reminders.app. The session locked before a live handoff or dark popover could be verified. |
| Delivery | Installed and launched the signed universal app as an accessory. Installed files matched the build. Bundle files totaled 1,082,848 bytes and the executable 658,864 bytes. CPU time stayed at 0.13 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `e37000f9257d49b259c22e320e2db36a100f1d1c3a49005116fa013c61cc0ae7`. |

## 2.0.0 (32)

Revision `R8` on macOS 27.2.1, Apple silicon, Swift 6.4.2, SDK 27.2. Built on December 15, 2026 from `7ee6bc4` plus the menu bar changes. The SHA-256 of the concatenated files under `App/`, `Resources/` and `scripts/build.sh`, sorted by relative path, was `9aeb73d764f5fbb6447a5a8adf71641e0000f481a0316c8b519870cd53666880`.

| Check | Result |
| --- | --- |
| Focus | All 226 assertions passed across Shanghai and Los Angeles. Cases include creation-day fallback, priority of repeats, short months, leap years, weekly patterns, daylight saving, crossing midnight in another zone, missing dates and completion ordering. |
| Read-only access | With the existing grant, the aggregate EventKit check passed and the installed app's five counts matched. No reminders, lists or alarms were changed. No personal records were used for screenshots. The release contains the fetch and creation-date selectors and no reminder or calendar mutation selectors. |
| Menu bar | Fixed an initial offscreen position by supplying the final hosting size before presentation. Checked repeated open/close, outside dismissal, session retention, all five filters, scrolling to details, shortcut switching with keyboard focus and Escape. Verified monthly and one-off December windows and visible creation timestamps. |
| Interface | Inspected light and dark demo panels, English and Simplified Chinese, permission and denial examples, and an empty Today view in the installed app. Both languages have the same 72 string keys. |
| Release | Both slices (`arm64`, `x86_64`) report minimum 26.0 and SDK 27.2. Strict signature checks passed. The installed app matched the build and ran from `~/Applications`. The executable SHA-256 is `44cdf53b6fb3abd9ea4ef392b6f076782605e24b70a23952125be414715dcde7`. |
| Size and idle | Bundle files totaled 1,082,857 bytes, down from 1,905,203. The universal executable was 658,816 bytes, down from 1,482,768. With the panel closed, process CPU time stayed at 0.18 seconds over five seconds, with no child processes at either endpoint. |
| Limits | Did not run on Intel hardware or macOS 26, change a live reminder, test two-device iCloud propagation or revoke an existing grant. Simulated time and recurrence cases used in-memory data. |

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
