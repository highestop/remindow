<p align="center">
  <img src="Resources/icon-source/AppIcon.svg" width="88" alt="">
</p>

<h1 align="center">Remindow</h1>

<p align="center">
  <strong>Due later. Start today.</strong><br>
  See today’s deadlines and what to start early, right in your Mac’s menu bar.
</p>

<p align="center">
  <a href="https://highestop.github.io/remindow/"><strong>Website</strong></a> ·
  <a href="#build-from-source">Build from source</a><br>
  macOS 26 or later · Apple silicon and Intel · English and Simplified Chinese
</p>

> [!NOTE]
> **No download yet.** A signed and notarized build will be published in [Releases](https://github.com/highestop/remindow/releases). Until then, [build it from source](#build-from-source).

## A head start on month-end expenses

Imagine it’s December 15. Your expense report is due in 16 days, and you already have receipts to sort. Open **In Progress** and click **Submit month-end expenses** to see what to include. The list scrolls only as far as needed to show the details. Click the link to open it in your default browser.

<p align="center">
  <a href="docs/images/in-progress.png"><img src="docs/images/in-progress.png" width="48%" alt="Sample reminders due December 31, grouped under In 16 days in the In Progress view"></a>
  <a href="docs/images/reminder-details.png"><img src="docs/images/reminder-details.png" width="48%" alt="Monthly expense reminder expanded to show the December 1–31 focus period, receipt instructions and a link"></a>
</p>

The **focus period** tells you when an unfinished reminder appears in **In Progress**. These three sample reminders share a December 31 deadline, but each comes into focus on a different day.

| Reminder | Schedule | Focus period |
| --- | --- | --- |
| Prepare for the holiday dinner | Created December 15, no repeat | Dec 15–31 |
| Submit month-end expenses | Last day of every month | Dec 1–31 |
| Review annual goals | Every December 31 | Jan 1–Dec 31 |

One-time reminders usually start on the day you create them. Repeating reminders start the day after the previous scheduled deadline. Both stay in focus through the due date.

## Browse by list, size to fit

Expand **All Lists** in the sidebar to see every Apple Reminders list — including empty lists — filtered to unfinished reminders and ordered by newest creation time first. Drag the bottom edge of the popover to resize its height, and drag the vertical divider to widen or narrow the sidebar; both preferences are remembered automatically.

<p align="center">
  <a href="docs/images/all-lists.png"><img src="docs/images/all-lists.png" width="60%" alt="All Lists expanded in the sidebar with AER Test · Work selected, showing unfinished reminders grouped by creation day"></a>
</p>

## Get started

1. [Build Remindow](#build-from-source), move **Remindow** to **Applications** and open it.
2. Click the checkmark between two vertical lines in the menu bar and choose **Allow Access**.
3. Choose a view in the left sidebar or use its shortcut. On the right, click a reminder to see its full title, dates, repeat schedule and notes, or click the circle beside it to mark it complete right away. For repeating reminders, Apple Reminders automatically adds the next cycle. Click the title again to collapse details, or press **Esc** to close the panel.
4. Use the upper-right buttons to open Apple Calendar, open Apple Reminders, check **Features & Compatibility** (`?`), or quit Remindow.

| View | Shortcut | What you’ll see |
| --- | --- | --- |
| Today | ⌘1 | Unfinished reminders due today, even if the time has passed |
| In Progress | ⌘2 | Today’s reminders and upcoming ones already in focus |
| Overdue | ⌘3 | Unfinished reminders due before today |
| Not Started | ⌘4 | Reminders whose focus period starts later |
| Unscheduled | ⌘5 | Unfinished reminders without a due date, most recently created first |
| Completed | ⌘6 | Finished reminders, most recently completed first |
| All Lists | ⌘7 | Every unfinished reminder across all lists, newest creation time first; expands to filter by individual list |

For dates 30 days or more in the past or future, the heading shows an estimate in months or years. The exact date stays on the right.

**All Lists** counts each unfinished reminder once. In the example above, the 8 reminders due today are already among the 21 in progress, so the incomplete total across all lists is 33. The time on the right shows when you created the reminder. Items without a creation time appear last.

Give an **Unscheduled** reminder a due date in Apple Reminders to move it into a dated view. A date alone is enough. You can also check it off directly in **Unscheduled**.

## Features & compatibility

Remindow uses Apple’s public **EventKit** framework directly, with no separate task database or private APIs. You can also review this summary any time by clicking `?` in the upper-right corner of the panel.

| Status | Capabilities |
| --- | --- |
| **Supported now** | Focus views (`Today`, `In Progress`, `Overdue`, `Not Started`, `Unscheduled`, `Completed`) and expandable `All Lists` with per-list unfinished reminders (including empty lists); expandable details and links; marking incomplete reminders in writable lists complete; resizable popover height and sidebar width with saved preferences |
| **Not yet supported (available in EventKit)** | Creating, editing or deleting reminders (title, notes, URL, location, due date, priority, alerts, repeat rules, moving list, uncompleting); creating, renaming, recoloring or deleting standard lists |
| **Unavailable via EventKit (use Apple Reminders)** | Pinned lists and custom list ordering; list icons, folders/groups, smart lists and templates; flags, tags and subtask hierarchies; list sections, image or file attachments, sharing assignees and Recently Deleted recovery |

## Reminders access

Remindow only asks for access to Apple Reminders. It needs this to show your reminders and mark them complete. Remindow keeps no separate task database and creates no alerts. When you check off a reminder, Apple Reminders records the completion and creates the next cycle for repeating reminders. Click the checklist button to edit details or manage lists in Apple Reminders.

You can change access in **System Settings → Privacy & Security → Reminders**.

## Build from source

You need macOS 26 or later and Xcode Command Line Tools with a macOS 26 or newer SDK. No Xcode project or package installation is needed.

```sh
git clone https://github.com/highestop/remindow.git
cd remindow
./scripts/build.sh Release
open .build/Release/Remindow.app
```

The build is signed ad hoc for your Mac only. To try the app with sample reminders instead of your own, follow the [development guide](docs/development.md#run-the-demo).

## Development

- [Development guide](docs/development.md) — demo mode, project layout and checks
- [Behavior specification](docs/spec.md)
- [Release checklist](docs/releases.md)

## Feedback and contributions

- Report bugs or suggest features in [Issues](https://github.com/highestop/remindow/issues). Use only sample data in screenshots.
- The source is published for reference. Pull requests from outside the project aren't accepted.

## License

Remindow is released under the [MIT License](LICENSE).
