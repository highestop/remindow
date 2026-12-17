# Validation records

## 2.2.3 (61)

Revision `R26` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `7e71261c62c349f0e9b85b9a472063f0a19d20ed8e8118f68244b80e4f3b3c31`.

- **Scroll regression test.** In the English demo, expand sample 28 at the top of In Progress. Its title should stay 101 pt below the viewport edge. Switch directly to 03. The list scrolled 40 pt, leaving 9 pt below the card. Partially scroll 28 off the top, then expand it. The card stopped 9 pt below the top. The last item, 35, also kept a 9 pt gap at the bottom.
- Expand 06 from [this position](../images/in-progress.png). The [old view](https://github.com/highestop/apple-event-reminder/blob/08b2f279280b13d62af9e9d8f35ff01fd5e738ea/docs/images/reminder-details.png) moved it to the top. The [new view](../images/reminder-details.png) kept the date and previous reminder visible.
- With `--demo --edge-cases`, sample 04 was 495 pt tall in a 444 pt viewport. It opened with the title inset 9 pt and allowed manual scrolling. An offscreen SwiftUI check covered six card heights from 151 to 495 pt. A 434 pt card left 5 pt above and below.
- Checked both languages and appearances, all seven shortcuts, retained selection, Escape and outside dismissal. Passed 325 rule checks, 37 fixtures in three time zones and 11 release tests.

## 2.2.2 (56)

Revision `R25` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `27128cfef52b0c072257bf1fd489211f58af943f4825524e07750a4f2df95737`.

- **Header spacing regression test.** In the demo, press ⌘6 and toggle sample 21. Use the accessibility frames of sample 22, “Yesterday” and sample 21. In both states the gap above the heading stayed at 14 pt and the gap below grew from [2 pt](spacing-before.png) to [6 pt](spacing-after.png). Samples 23 and 22 stayed 67 pt apart, measured from the top of each row.
- Checked English and Simplified Chinese, light and dark appearances, seven shortcuts, long title disclosure, repeated clicks, selection on reopening, Escape and outside dismissal. All 325 rule checks, 37 fixtures and 11 release tests passed.

## 2.2.1 (54)

Revision `R24` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `32a48721acbbda5cbbe2f20c15d53ab65177b98d799fb276d6b19d60238e83c5`.

- In the December 15 demo, [3,652 days ago](relative-before.png) became [About 10 years ago](relative-after.png). The date on the right, “4 days ago” and “Yesterday” stayed the same. In Not Started, 47 and 75 days became about 2 and 3 months.
- Checked the seven shortcuts, long title disclosure, Escape, repeated clicks, retained selection and outside dismissal. English dark and Simplified Chinese light previews used synthetic reminders. All kept the unknown creation date group last.
- Passed 325 rule checks, 37 fixtures in two languages and three time zones, 90 matching localization keys and 11 release tests. Checked both sides of the day, month and year cutoffs.

## 2.2.0 (52)

Revision `R23` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `64bcd1fb6e5f49016ec2e4e9219e6b83524643b0c03ff9b5329395ed38df03ec`.

- The [last three rows](../images/in-progress.png) are Unscheduled, Completed and All. The 37 demo records appeared once each in All. Completing sample 28 left it [in place](all-reminders.png) and changed Completed from 4 to 5. All stayed at 37.
- Verified all seven shortcuts in English dark and Simplified Chinese light appearances, long titles, disclosure, re-opening with All selected, Escape, outside dismissal and the empty view. With edge cases enabled, samples 13, 36 and 37 appeared last under Unknown creation date in source order.
- All 299 rule checks, 37 fixtures across two languages and three time zones, 84 localization key pairs and 11 release tests passed. Checked tied and missing timestamps, independent category coverage and erroneous All membership. Only synthetic reminders were completed.

## 2.1.0 (49)

Revision `R22` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `8e46e0e08360d40757586294bfc6e0369ef5bf9bee05075a45c7b3bba93115c8`.

- With Calendar closed, clicked **Open Calendar** in the [demo panel](https://github.com/highestop/apple-event-reminder/blob/c0fdb3d2e24405981b18fd054025adc86e9ff3d7/docs/images/in-progress.png). The system Calendar app became active and the popover closed. Reopened the panel and clicked again. The same Calendar process returned to the foreground. **Open Reminders** still opened the system Reminders app. No calendar event access was requested.
- Checked the three header labels in English dark and Simplified Chinese light appearances, all six shortcuts, [expanded details](https://github.com/highestop/apple-event-reminder/blob/c0fdb3d2e24405981b18fd054025adc86e9ff3d7/docs/images/reminder-details.png), long text, repeated status clicks, retained selection, Escape and outside dismissal. Only synthetic reminders were used in captures.
- All 297 rule checks, 37 fixtures in two languages and three time zones, 79 localization key pairs and 11 release tests passed.

## 2.0.1 (47)

Revision `R21` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `071dfc2fd40503e31bf2067650d80ffc39c231f19cd5d28232322b05df14f108`.

- **Selection regression check.** In the English and Simplified Chinese demos, select each row with Command-1 through Command-6 in light and dark appearance. The selected symbol must contrast with the highlight and match its label. In the first prototype, the In Progress symbol disappeared against the accent color. All 24 final captures showed the symbol, label and count. Compare the [native sidebar](https://github.com/highestop/apple-event-reminder/blob/9094b4e145e7c0928a22026a09ca8d942507ab26/docs/images/in-progress.png) and [expanded reminder](https://github.com/highestop/apple-event-reminder/blob/9094b4e145e7c0928a22026a09ca8d942507ab26/docs/images/reminder-details.png).
- Clicked labels and counts, used arrow keys, expanded a long title, checked Escape, outside dismissal, repeated status clicks and selection on reopening. Completing both undated demo items kept the selected tray visible with a count of zero.
- Verified the installed universal build against the signed bundle and switched filters without editing live reminders. Checked both screenshots, keyboard switching and release link targets in the local website at 390 and 1440 pixels. No public release or sync test.

## 2.0.0 (43)

Revision `R20` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `2b3910a7476a62dcb35f234562c56064df1db69aa5ddc4b014092b106d72aa1a`.

- Compared the [previous horizontal filters](https://github.com/highestop/apple-event-reminder/blob/c6786853b8ae59e5e047ed09113ea5a4d83994e0/docs/images/in-progress.png) with the [sidebar](https://github.com/highestop/apple-event-reminder/blob/22707dafbcf3077d646a91b00f7351812d2888c9/docs/images/in-progress.png) and [expanded details](https://github.com/highestop/apple-event-reminder/blob/22707dafbcf3077d646a91b00f7351812d2888c9/docs/images/reminder-details.png) using the same synthetic data. The panel grew from 464 to 600 points wide at the same 500-point height. All six labels use the same text style, including Unscheduled.
- Checked English and Simplified Chinese, light and dark appearances, all six shortcuts, long titles, scrolling to the final reminder, Escape, outside dismissal, repeated toggling and selection after reopening. Completing both undated examples left the sidebar visible beside the empty state.
- All 297 rule checks, 37 fixtures in two languages and three time zones, and 11 release tests passed. Live edits and cross-device sync were outside this layout check.

## 2.0.0 (42)

Revision `R19` on macOS 27.2.1, Apple silicon. The [source digest](#200-32) was `1826e0c305c3e85b4b8a4b8de93c3ed8d04642674414ba810d36941d429cafd9`.

- Tested Unscheduled with two creation times one minute apart in reverse title order, missing creation times and a monthly repeat missing its due day. All 297 rule checks and the fixture suites passed. The read-only check found zero records missing from the union of all six views. Installed counts matched. No live edits or sync tests were performed.
- All 11 release tests, the universal signature, dSYM, archive and installed copy checks passed. Sizes matched build 41. CPU time held at 0.56 seconds across five idle seconds with no children at either endpoint.

## 2.0.0 (41)

Revision `R18` on macOS 27.2.1, Apple silicon, December 17, 2026. Source digest using the [build 32 method](#200-32) was `e1430ff8576257141c69c6cb647c0a51e0472b91b98b30ed7f3755b7af91b01d`.

- All 297 rule checks passed. Across two languages and three time zones, the five views other than Today contained each of the 37 sample IDs exactly once. Today matched the due-today subset of In Progress. Cases covered partial dates, read-only lists, undated repeats, all-day deadlines, removing a deadline and completion without a timestamp.
- In English dark and Simplified Chinese light demos, checked all six shortcuts, disclosure, long titles, Escape, repeated opening and retained selection. The English Unscheduled label was truncated at 418 points and fit at 464. Completing samples 24 and 25 emptied Unscheduled and raised Completed from 4 to 6. Outside dismissal passed in the light demo.
- The read-only EventKit membership check passed. The installed app showed the same counts in all six views. Only synthetic data was used in screenshots and completion tests. Live edits and cross-device sync were not tested.
- All 11 release tests and 77 localization key pairs passed. Checked the universal binary, dSYM UUIDs, bundle contents, signature, archive and installed copy. Bundle files totaled 1,171,385 bytes and the executable 746,944 bytes, up 336 and 96 bytes from build 40. CPU time stayed at 0.61 seconds over five idle seconds with no children at either endpoint.

## 2.0.0 (40)

Revision `R17` on macOS 27.2.1, Apple silicon.

- Verified native EventKit completion behavior on a temporary isolated local list (deleted on exit): setting `EKReminder.isCompleted = true` and calling `save(_:commit: true)` synchronously populates `completionDate`, moves one-off items to **Completed**, and for repeating reminders creates the completed history record while advancing the existing `calendarItemIdentifier` to the next cycle (preserving time, time zone, notes, priority and rules, decrementing `occurrenceCount`, and stopping past `endDate`).
- Verified `ReminderStore.complete(_:)` end-to-end against EventKit: one-off moved to **Completed** in ~31 ms, daily repeat produced a completed copy plus next-day **Not Started** item in ~32 ms, overdue weekly repeat (-5 days) produced a completed copy plus +2-day **In Progress** item in ~32 ms, and synchronous duplicate completion calls advanced the recurring series only once. Post-check `--read-check` matched all 37 local records.
- Verified English dark and Simplified Chinese light demos: leading completion circles align with titles, hover highlights only the circle, **Completed** omits the circle, and completing examples 01 and 03 updated counts from `8 / 21 / 3 / 7 / 4` to `6 / 19 / 3 / 8 / 6`.
- All 291 rule checks, 37 fixtures across 2 languages and 3 time zones, local example offline tests, 11 release tests, localization key parity (74 keys), universal Release binary (`arm64` + `x86_64`), strict codesign, dSYM UUIDs and binary privacy checks passed.

## 2.0.0 (39)

Revision `R16` on macOS 27.2.1, Apple silicon. In the standard demo, expand 02 and move the pointer from the date header to 03. Wait for scrolling to stop before comparing the two states.

| [Build 38](row-hover-before.png) | [Build 39](row-hover-after.png) |
| --- | --- |
| Hovering over 03 shaded both rows. | Only 02 kept its rounded background. |

- The panel stayed pixel-identical before and during hover in the English dark and Simplified Chinese light demos. Clicking 03 moved the highlight. Clicking it again cleared it. Hover feedback remained on the filters.
- Checked all five filter shortcuts, long titles, Escape, outside clicks and selection after reopening. All 287 rule checks and 37 fixtures passed. Verified both architectures and the signature of the unpacked Release app.

## 2.0.0 (38)

Revision `R15` on macOS 27.2.1, Apple silicon. Both [collapsed](../images/in-progress.png) and [expanded](../images/reminder-details.png) screenshots use the English dark demo.

- Example 06 replaces both captions with details and displays its title once. Example 04 shows its full title in the details when the header is truncated. The list dot follows the list name into the details.
- In the Chinese light demo, opening the final row (35) brought its creation time and list into view. Closing a row restored the summary. Checked filter shortcuts, Escape and selection after reopening.
- All 287 rule assertions passed. Verified 37 fixtures in both languages across three time zones. Both Release architectures and the signature were checked, including after unpacking the archive.

## Multiple repeat rules (R14)

Run Preview with `--demo --edge-cases`. Example 01 has monthly and weekly rules. Its focus period starts on December 9 because the weekly boundary is later. Expanding the row still lists both schedules.

| [Before](multiple-rules-before.png) | [After](multiple-rules-after.png) |
| --- | --- |
| The first rule alone suggested a monthly period. | The count indicates that two rules contribute. |

Verified the English light and Simplified Chinese dark views with the same synthetic data. The standard demo keeps the original 37 examples.

## 2.0.0 (37)

Revision `R13` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the [build 32 method](#200-32) was `fadfb79c2812cf59b83a84e8442d4d8f158ed80fbd487be7aafab4c5873c581b`.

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

Revision `R12` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the [build 32 method](#200-32) was `be676b68752255b66d0260f4843d83d484fd3b82f983ec37620f400eb886b03d`.

| Check | Result |
| --- | --- |
| Headings | The English light and Chinese dark previews kept the 3,652-day offset and the full 2016 date on one line. Both labels used the same rounded bold font. Checked future dates, disclosure, filter shortcuts, Escape and reopening. |
| Data | All 227 checks passed. The read-only EventKit check matched the installed counts. The all-day example due on December 15, 2016 sorted first in Overdue. |
| Delivery | The installed universal app matched the signed build. Bundle files totaled 1,083,856 bytes and the executable 659,872 bytes, unchanged from build 35. CPU time held at 0.17 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `33e1b2c6f3506934a7d181dc2b8a62f5484526a50b254093b061e130bcde524f`. |

## 2.0.0 (35)

Revision `R11` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the [build 32 method](#200-32) was `1538b63b7a10b494de260b83913677c151c61dccf680bee80629387600bf27a6`.

| Check | Result |
| --- | --- |
| Day headings | English light and Chinese dark previews showed 3, 16 and 47 days on the left in the original bold rounded style. Dates appeared on the right with the year for January 2027. Yesterday was red in Overdue. Both today headings stayed single. |
| Interaction and data | Checked all five filters, disclosure, shortcuts, Escape and selection after reopening. All 227 checks passed. The installed counts matched the read-only EventKit check. |
| Delivery | The installed universal app matched the signed build. Bundle files totaled 1,083,856 bytes and the executable 659,872 bytes, unchanged from build 34. CPU time held at 0.16 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `48a88d0948f22174bd2996c8c0ecd52c80a808222460034f6996ed177e207c1a`. |

## 2.0.0 (34)

Revision `R10` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the [build 32 method](#200-32) was `7f84899c1fc1abd434e242573585bb3f2d252b8fb96ad659e24ac591c250df92`.

| Check | Result |
| --- | --- |
| Layout | Checked English light and Chinese dark previews. Daily, weekly and two-month repeat labels matched the list caption. Creation times stayed on the right. Expanding a truncated list showed its full name. |
| Interaction | The sample URL opened the default browser, Safari. Checked filter shortcuts, Escape and selection retention after reopening. |
| Data | All 227 checks passed. The read-only EventKit check passed and the installed app showed matching counts for all five filters. |
| Delivery | The signed universal app matched the installed files. Bundle files totaled 1,083,856 bytes and the executable 659,872 bytes, each up 1,008 bytes from build 33. CPU time held at 0.15 seconds over five idle seconds with no children at either endpoint. Executable SHA-256 was `9bd1f0c63f99a88625a568ea974feb9759a8304826f5675720ddcb93cd26f336`. |

## 2.0.0 (33)

Revision `R9` on macOS 27.2.1, Apple silicon, December 15, 2026. Source digest using the [build 32 method](#200-32) was `a83bbd2bc37b0c858940bb6ef67f4b3b08173f280f0cb603568ff53b2931fe1c`.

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

## Version 1 archive

[Builds 23–31, screenshots and EventKit observations](https://github.com/highestop/apple-event-reminder/blob/cd411ff94b6cb535970632e6ed6ee086228da25f/docs/validation/README.md#100-31) describe the retired sidebar and editor. Their start-date normalization applied to version 1. Version 2 leaves stored start dates untouched and derives [focus periods](../spec.md#focus-period) from repeat rules or creation dates.
