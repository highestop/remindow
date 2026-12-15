<p align="center">
  <img src="Resources/icon-source/AppIcon.svg" width="88" alt="">
</p>

<h1 align="center">Apple Event Reminder</h1>

<p align="center">
  <strong>See what needs attention before it’s due.</strong><br>
  A read-only menu bar companion for Apple Reminders on macOS 26 or later.
</p>

<p align="center">
  <a href="#try-the-demo">Try the demo</a> ·
  <a href="#use-your-own-reminders">Use your own reminders</a>
</p>

It’s December 15 in the demo. You have 16 days to submit your month-end expenses. Open **In Progress** to see the reminder alongside today’s deadlines, then click it to check which receipts to gather.

<p align="center">
  <a href="docs/images/in-progress.png"><img src="docs/images/in-progress.png" width="48%" alt="In Progress on December 15, showing reminders due December 31 with different focus periods"></a>
  <a href="docs/images/reminder-details.png"><img src="docs/images/reminder-details.png" width="48%" alt="Submit month-end expenses expanded to show the December 1–31 focus period, the Work list and notes about travel and hotel costs"></a>
</p>

## One deadline, three start dates

The **focus period** tells you when an unfinished reminder appears in **In Progress**. These three reminders all have the same December 31 deadline.

| Reminder | How it’s scheduled | Focus period |
| --- | --- | --- |
| Prepare for the holiday dinner | Created December 15, no repeat | Dec 15–31 |
| Submit month-end expenses | Last day of every month | Dec 1–31 |
| Review annual goals | Every December 31 | Jan 1–Dec 31 |

**Repeating reminders** come into focus the day after the previous scheduled date. For the expense report, the previous month ended November 30. Its focus period starts on December 1 even though the reminder was created on December 15.

**One-time reminders** use the creation date. If that date is missing or later than the deadline, the focus period covers just the due day.

## Find a reminder

Click the checkmark between two vertical lines in the menu bar. The panel opens on **In Progress** and remembers your last view until you quit. Use the shortcuts while the panel has focus.

| View | Shortcut | What you’ll see |
| --- | --- | --- |
| Today | ⌘1 | Unfinished reminders due today |
| In Progress | ⌘2 | Reminders in their focus period, including everything in Today |
| Overdue | ⌘3 | Unfinished reminders due before today |
| Not Started | ⌘4 | Reminders whose focus period starts after today |
| Completed | ⌘5 | Finished reminders, most recent first |

In the screenshots, the 8 reminders in **Today** are part of the 21 in **In Progress**. A timed reminder stays in Today until midnight, even after its due time. Unfinished reminders without a deadline stay in Apple Reminders.

Below each title, the first line shows dates and the repeat schedule. The second shows the list name and icons for notes, links, locations and alerts.

- Click a row to replace the two-line summary with details. If the title ends in an ellipsis, the full title appears here. The colored dot stays beside the list name.
- Click the title or the arrow beside it to collapse the reminder.
- Click a URL to open it in your default app.
- Click the round **checklist** button to open Apple Reminders for editing or completion.
- Press **Esc** to dismiss the panel. The **power** button quits the app.

## Try the demo

The demo runs in memory with 37 examples and the date fixed at December 15, 2026. It never reads your reminders. The screenshots use Shanghai time (UTC+8). Example 18 repeats at 18:00 UTC, so its group can change with your time zone.

You’ll need the Xcode Command Line Tools. Quit any running copy of Apple Event Reminder Preview, then run these commands from the repository root.

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app" --args --demo --dark -AppleLanguages '(en)' -AppleLocale en_US
```

Click the menu bar icon and scroll down to **In 16 days**. Click **06 · Submit month-end expenses** to reproduce the expanded view.

## Use your own reminders

Quit the demo, then build and open the app from the repository root.

```sh
./scripts/build.sh Release
open ".build/Release/Apple Event Reminder.app"
```

Click the menu bar icon and choose **Allow Access**. macOS asks for full Reminders access, but this app only reads your reminders. It keeps no separate task database and creates no alerts. Apple Reminders handles edits and syncing.

To change access later, open **System Settings → Privacy & Security → Reminders**.

**Upgrading from version 1?** Your reminders and saved start dates stay intact. The panel calculates focus periods independently of those start dates. Open Apple Reminders to see tags, attachments and subtasks.
