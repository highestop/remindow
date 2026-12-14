# Components

Shared visual pieces. Reuse them wherever the same role appears.

| Component | Role | Used by |
| --- | --- | --- |
| `SmartListTile` | AppKit one-row smart-list tile (`NSView` + `CAGradientLayer`) with glyph, SF Pro Rounded title, and tabular count. Adapts to light/dark and active/inactive state, draws a subtle selection ring when selected | Sidebar |
| `CalendarDayGlyphView` | Crisp 18×17 pt calendar page with today's day number for the Today tile | `SmartListTile` |
| `SmartListStyle` | `RemindersPalette` (adaptive `RemindersUICore` colors), `RemindersFont` (SF Pro / SF Pro Rounded), low-saturation tile gradients, glyph, and new-reminder dates for each smart list | Tiles, list titles, sidebar, commands |
| `ListIcon` / `ListIconView` | 24 pt list color circle with the list glyph (SwiftUI and AppKit variants) | Sidebar rows |
| `ListPalette` | Adaptive list colors and localized names for the twelve presets. Custom colors keep their original values | List snapshots and list editor |
| `CompletionButton` | 17 pt gray ring when incomplete, ring and dot in the list color when completed | Reminder rows, new reminder row |

- Colors follow `RemindersUICore` adaptive light and dark palettes so headers stay vivid while smart-list tiles stay calm and low-saturation over the sidebar material.
- The list badge, title, completed circles, and reminder info buttons share the list color.
