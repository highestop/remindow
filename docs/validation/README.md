# On-device validation records

The screenshots retain the interface language of the builds they document.

## Focus and management release 0.5.0 (20)

The focus and management views show the same 15 reminders. A multi-day reminder due that day appears between two single-day reminders at its `16:15` deadline. Management shows every date and completion state across three lists. The month calendar shows each reminder's date range.

| Due that day | Manage by list | Schedule calendar |
| --- | --- | --- |
| ![Focus view and date picker](focus-v5.jpg) | ![Management across dates](manage-v5.jpg) | ![Schedule calendar](plan-v5.jpg) |

- Screenshots use native windows and in-memory demo data. The focus and management list windows measure `960 × 720` points, and the month calendar measures `1180 × 820` points. To show a single-day bar, the calendar screenshot moves the reminder about planning a weekend city walk from December 11 to December 19. Checks covered all four focus views, date selection, month navigation, completion and undo, grouping by list, filtering by completion, and creating, editing, and deleting reminders and lists. Moving a reminder within the same account preserved its original record and time on readback. Searching after navigating to another month returned results from multiple months. Clearing the search restored the original month.
- The calendar layout passed 13,227 per-cell assertions in both Shanghai and New York. Cases covered different first days of the week, six-week months, leap days, and ranges that span years. A separate check verified overflow counts for up to 12,000 reminders on one day.
- All 61 assertions for dates, sorting, and list rules passed in Shanghai and Los Angeles. All 12 EventKit checks passed, including due-time readback, preservation of independent start times, moves that retain the original record, and temporary list cleanup. [System checks and cleanup](system-v5.json)
- Debug and Release builds passed. The installed release was compared file by file, its signature was verified, and launch confirmed the four focus entries and the calendar. The build contains `arm64` and `x86_64`, both with a macOS 14 minimum. On-device checks ran on Apple silicon with macOS 27.2.1.
- The app bundle grew from 2,331,233 bytes to 2,766,641 bytes. The executable grew from 1,914,640 bytes to 2,350,048 bytes. The main window accumulated 0.01 seconds of CPU time over 10 seconds idle and had zero child processes at the end of sampling.

## Weekly agenda release 0.4.0 (19)

The two screenshots use the same nine synthetic reminders, three lists, and `960 × 720`-point windows. The native UI uses in-memory demo data. A separate launch from the installation directory verified the release files and code signature.

| Before | Weekly agenda |
| --- | --- |
| ![Original status-card window](agenda-before.jpg) | ![Weekly agenda](agenda-light.jpg) |

[Dark appearance](agenda-dark.jpg) · [Date-range editor](agenda-editor.jpg)

- All 29 demo UI checks passed on macOS 27.2.1. They covered date selection, moving by a full week, list filtering and daily counts, completion and undo, the date-range editor, quick entry, drafts, and failed-save feedback.
- All 38 date and sorting assertions passed in Shanghai and Los Angeles. Cases covered the first day of the week, year boundaries, leap days, and existing calendar-day rules.
- The Debug build passed. The release signature was verified and the binary contains `arm64` and `x86_64`, both with a macOS 14 minimum. On-device checks ran on Apple silicon.
- The app bundle grew from 2,246,849 bytes to 2,331,233 bytes. The main window accumulated 0.01 seconds of CPU time over 10 seconds idle and had zero child processes at the end of sampling.
- This round covered the interface, scheduling, and interaction. Earlier system read and write checks are documented below.

## Earlier release 0.3.0 (18)

The release was installed and launched. The installed executable matched the build and passed signature verification. Checks confirmed the version, original icon, main window, and menu bar.

- Environment: macOS 27.2.1, Apple silicon, and Command Line Tools.
- Reminders account: local `Local` account. This run did not verify cross-device iCloud sync, iOS, Intel hardware, or macOS 14.
- Fixture data: both sets of dedicated lists were removed using their creation manifests. Existing reminder lists were retained. [Cleanup record](fixture-cleanup.json)

### Verification results

| Check | Result |
| --- | --- |
| Native layout | Four status cards, a system lists sidebar, a colored large title, native rounded toolbar controls, and search. Notes and dates appear below reminder titles. See the light and dark screenshots below. |
| System SDK | The build fixed the loss of `SDKROOT` when invoking the compiler directly. Both architectures now report `minos 14.0 / sdk 27.2`, previously `14.0 / 14.0`. The build script checks the linked SDK and the release displays the updated system controls. |
| Browsing and filtering | Verified focus, future, overdue, and completed views, Chinese-language search, single-list filtering, flat and grouped layouts, and collapsing groups. Single-day reminders appear first. Ranges sort by earliest due date and then by start date. |
| Row height refresh | Build 17 fixed stale system row heights after returning from one list to all lists. The first row's metadata was verified to be fully visible. The release was also tested when switching between grouped and flat layouts. |
| Entry and editing | Verified inline creation, saving date ranges, displaying notes, the native calendar, and date shortcuts. Invalid ranges prevent saving. Date-only draft edits survive collapsing and reopening quick entry. The editor receives the title, list, and independent start and due dates. |
| Keyboard and accessibility | Verified Space to complete a selected row, `⌘Z` to undo, Down Arrow to select, and Return to edit. Each date field and calendar button for a range is independently accessible. Escape dismisses the date popover and preserves quick entry. |
| System appearance | The installed release followed changes from light to dark to automatic while running. The original automatic preference was restored after testing. |
| Window and menu bar | Closing the main window left the release running. The menu bar showed eight focus reminders and reopened the main window. The sidebar's new-list button opened the native form. |
| System data | After the linked SDK changed, all 10 existing system checks passed. They covered independent dates, completion and reopening, field preservation, nonconflicting changes by other clients, list management, and cleanup. The checks ran on build 17. Build 18 changed card colors and the title bar. [System check report](system-check.json) |
| Date rules | The 33 previously passing assertions remained in place. This release left the data model and sorting algorithm unchanged. |

### UI comparison

The [before](before.jpg) and [after](light.jpg) screenshots use the same Mac, light appearance, flat layout, window size, and two dedicated lists for work and personal reminders. The earlier layout used narrow text navigation, centralized filters, and a right-hand date column. The later layout follows the supplied native Reminders reference. The screenshots were taken one day apart and the fixture was recreated on each day. The later screenshot includes two reminders created during interaction testing, so the images do not compare reminder counts or performance.

| Light release | Dark release |
| --- | --- |
| ![Light reminder list](light.jpg) | ![Dark reminder list](dark.jpg) |

[Grouped lists](grouped.jpg) · [Native date editor](editor.jpg) · [Empty state after cleanup](empty.jpg) · [Installed version and icon](about.jpg)

The main list, grouped list, empty state, and About window are from the installed build 18. The date editor is from build 16 and remained unchanged afterward. The purple indicator in the screenshots is the system's window-sharing indicator.

### Delivery measurements

The [installation measurements](delivery.json) and [source-file hashes](source-files.json) document the final build. The app bundle is 2,246,849 bytes. The executable is 1,830,256 bytes, and the universal binary before stripping removable symbols was 6,072,256 bytes.

During a 10-second idle sample, the main window accumulated 0.01 seconds of CPU time, used 205,094,912 bytes of resident memory at the end of sampling, and had no child processes. These figures describe a short local observation.
