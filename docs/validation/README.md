# Validation records

## 1.0.0 (23), in progress

Environment: Mac mini, macOS 27.2.1, Command Line Tools with Swift 6.4.2. The Reminders data on this Mac uses only a local (On My Mac) account.

| Case | Result |
| --- | --- |
| `A-RULES` | 102 of 102 assertions pass in Asia/Shanghai and America/Los_Angeles |
| `A-EK-*`, `A-EK-RULES` | 16 of 16 integration checks pass, temporary lists cleaned |
| `A-UI-*` | Pending |
| `A-SYNC` | Pending. Needs an iCloud Reminders account; this Mac has only a local account |
| Release install | Pending |

## EventKit observations

- A date-only start saved next to a timed due date reads back as midnight with a time.
- A reminder saved with only a due date reads back with a start at midnight of the due day.
- Timed components read back without a time zone on the local account.
- Moving a reminder between lists in the same account keeps its identifier.

The app reads a midnight start as date-only, which keeps the same moment and status.
