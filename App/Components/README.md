# Components

Shared visual pieces. Reuse them wherever the same role appears.

| Component | Role | Used by |
| --- | --- | --- |
| `SmartListTile` | Colored smart-list card with a fixed size per sidebar width: glyph and count (compact), or glyph, title, and count (wide). Fades when the window is inactive, gets a ring when selected | Sidebar |
| `CalendarDayGlyph` | Calendar page with today's day number for the Today tile | `SmartListTile` |
| `SmartListStyle` | Title, color, glyph, count visibility, and new-reminder dates for each smart list | Tiles, list titles, commands |
| `ListIcon` | List color circle with the list glyph | Sidebar rows, list editor |
| `ListPalette` | The twelve list colors and their names | List editor |
| `CompletionButton` | Gray ring when incomplete, ring and dot in the list color when completed | Reminder rows, new reminder row |

- Colors come from system colors so they adapt to light and dark appearance.
- List colors come from the system list. Actions use the system accent color.
