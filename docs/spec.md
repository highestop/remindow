# Focus in the menu bar

Revision R30 · macOS 26 or later · December 25, 2026

A single menu bar popover shows when to pay attention to a reminder and lets you mark incomplete reminders complete. Reminders owns every record and handles editing, recurrence advancement and syncing. There is no separate task database or migration. The companion keeps the app identity and leaves old start fields untouched.

## Membership

All comparisons use civil days in the current time zone. The native macOS sidebar shows all seven filters in the order below, with uniform labels and right-aligned counts, including zero. Use the system selection highlight. Symbols use the accent color, except for Overdue, which uses red when it has items, including while selected on the standard highlight. On the emphasized accent highlight, the selected symbol uses the system foreground so it stays legible. The panel opens on In Progress. Command-1 through Command-7 follow the seven main filters from top to bottom. **All Lists** starts collapsed and can expand to reveal a second-level directory of all Reminders lists, including empty lists with count zero, each marked with its list color dot and right-aligned incomplete count. Selecting a list filters **All Lists** to that list while keeping the same incomplete-only membership, ordering, grouping and completion controls as **All Lists**; the other six filters are unchanged. Collapsing **All Lists** while a list is selected, or removing the selected list in Reminders, returns selection to **All Lists**. Switching filters or lists scrolls the right pane to the top. The sidebar stays available when a list is empty or a reminder expands. Closing the panel keeps the current selection for this session.

| Filter | Included |
| --- | --- |
| Today | Incomplete and due today, including earlier times today |
| In Progress | Incomplete and focus start ≤ today ≤ due day |
| Overdue | Incomplete and due before today |
| Not Started | Incomplete and focus start after today |
| Unscheduled | Incomplete with no usable due day, including partial dates missing a year, month or day |
| Completed | All finished reminders, even without a deadline or completion timestamp |
| All Lists | Every incomplete reminder returned by EventKit, once per record, regardless of deadline |

- Every reminder returned by EventKit belongs to exactly one of In Progress, Overdue, Not Started, Unscheduled or Completed. Today is a subset of In Progress. The All Lists count equals the sum of the four incomplete nonoverlapping views (In Progress, Overdue, Not Started and Unscheduled).
- A date without a time counts as an all-day deadline. Unscheduled reminders have no focus period, even if they have a creation date or repeat rule. Adding or removing a due date in Reminders moves an unfinished item between views.
- Dated active groups sort by earliest due day, timed deadlines before all-day items, then by time. Completed sorts by completion time and Unscheduled by creation time, both newest first with missing times last. These views break ties by title and then record identifier.
- All Lists and its per-list views include only incomplete reminders and sort solely by creation timestamp, newest first. Equal timestamps preserve source order. Reminders without a creation timestamp appear last in source order. Group by local creation day and show the creation time beside the list metadata.
- Match repeat patterns in the deadline’s source time zone, then convert the previous and current deadlines to local days. Floating times and all-day dates keep their local meaning. The old start field never participates.
- Changes to Reminders, permission, local day and time zone refresh the projection. The app checks for missed day changes on wake and before opening. It does not poll.

## Focus period

A one-off reminder enters focus on its local creation day and remains in focus through its due day. When creation is unavailable or later than the deadline, use the due day alone. Expanded details show the creation time when available. Creation never changes the period for a repeating reminder.

For a repeat, the period starts the day after the previous cycle boundary and includes the entire current due day. Compute boundaries from the current deadline and rule, independent of when a previous instance was completed. Only display records actually returned by EventKit.

| Due | Repeat or creation | First day in focus |
| --- | --- | --- |
| Dec 31 | Created Dec 15, no repeat | Dec 15 |
| Dec 31 | Neither available | Dec 31 |
| Dec 31 | Monthly | Dec 1 |
| Feb 28 in a common year | Monthly | Feb 1 |
| Dec 15 | Monthly | Nov 16 |
| Dec 31 | Yearly | Jan 1 |
| Dec 31 | On the 15th and last day of each month | Dec 16 |

Use calendar units and the rule interval. A monthly deadline at month end aligns with the preceding month end. For shorter target months, clamp to their last day. Multi-date and ordinal patterns use Foundation to look for the previous matching day within the current and preceding active periods. If that search has no match, use the frequency and interval. For multiple rules use the latest boundary. This is an attention heuristic, not a reconstruction of historical occurrences or exceptions.

## Interaction and limits

- A template status item opens a transient native popover. Drag the bottom edge to adjust the popover height between 360 pt and the current screen’s available height while keeping the overall width fixed, and drag the vertical divider to adjust the sidebar width between 176 pt and 280 pt (while preserving at least 300 pt for the list pane). Persist both preferences in `UserDefaults` and clamp to the active screen when reopening. The top-right buttons open Apple Calendar, open Apple Reminders, open the in-panel Features & Compatibility help sheet, and quit the companion, in that order. The help sheet concisely lists what is supported now, what is not yet implemented despite Apple EventKit support, and what Apple EventKit does not expose, and dismisses with Escape, Done, Close, or clicking the backdrop without closing the popover. The Calendar button launches or activates the app without requesting access to calendar events. No Dock icon, window, task editor or list manager.
- Incomplete reminders in writable lists show a circular completion button on the leading edge of the title line. Clicking it sets `isCompleted = true` via EventKit and refreshes the board immediately: the completed reminder moves to **Completed**, and for repeating reminders Reminders generates the next cycle’s occurrence, which appears in its new focus filter. Hovering over the button highlights only the circle. Completed reminders and read-only lists omit the button. Completing a one-off reminder removes it from All Lists and its list view as it moves to Completed.
- Day headers use the same bold, rounded subheadline font for the relative time on the left and the date on the right. Leave 14 pt above each header and 6 pt below it so it stays closer to the group it introduces. Dates use the secondary text color. Overdue relative times are red. Today's groups, unknown creation or completion dates and the **No due date** group each use a single heading.
- Relative labels use the local calendar day difference. Keep yesterday, tomorrow and exact day counts below 30 days. For longer intervals, round to the nearest 30-day month. When that rounds to 12 months or more, use years rounded to the nearest half year. Mark estimates as approximate in both directions. Keep the exact date on the right and group by the original day.
- Separate reminders with spacing. Only the expanded reminder has a rounded background. Hovering over a reminder leaves its background unchanged.
- Keep the title on one line with a trailing ellipsis for overflow. Center the disclosure arrow vertically on the title. It rotates in place from right to down when expanded.
- When collapsed, show the focus period, due time, repeat summary and completion time as applicable in a left-aligned caption. Omit this line for unscheduled reminders without a repeat rule. Show a single date for a one-day period and a count for multiple repeat rules. The last line shows the list color and name with icons for notes, a URL, a location or alerts.
- When expanded, replace the captions with details directly below the title. Include a **Title** field with the full text only when the one-line title is truncated. Show the creation timestamp when available and list each repeat rule. Place the color dot beside the list name in the **List** field.
- On expansion, scroll only as far as needed to show the card with 9 pt above and below, matching the horizontal inset. Exclude the day header. If only the card fits, divide the available margin evenly. If the card exceeds the viewport, show the title with the usual top inset. Collapsing a reminder and reading its details manually should leave scroll control with the user.
- Click the URL in expanded details to open it with the default macOS app.
- Expanded details show the list name alone for local lists. For other accounts, the account name precedes the list name. EventKit’s public reminder model in the tested SDK does not expose pinned lists, list ordering, list icons, list group folders, smart lists, sections, flags, tag relationships, images/attachments or a subtask hierarchy. Leave those to Reminders.
- The full-access prompt is required to read reminders. Request it on user action. On denial, remove loaded data and offer System Settings. Distinguish a failed fetch from an empty result.
- Support English and Simplified Chinese, light and dark appearance, keyboard navigation and reduced motion.
