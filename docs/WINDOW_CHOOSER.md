# Window chooser interaction

The Prizma window chooser preserves the selected **exact live window ID** across
backend list refresh and reorder. It never treats an old array index as a
window target. If the selected ID disappears, becomes ambiguous, or leaves
the filtered results, the chooser clears the selection and shows a reselect
message. Enter/Delete then do nothing until the user explicitly chooses
another row. Typing a new query intentionally resets to the first selectable
matching row.

The keyboard continues to support arrows, Enter, Alt+1–9, Delete in the grid,
and Shift+F10 (or Menu) for actions. Home/End select the first/last available
row. The action popup is tied to an exact current live ID; it closes if that
window or its move-destination context changes. The backend's existing
window identities, permissions and action implementation are unchanged.

A compact count and clear button are visible next to the filter. The filter
guide shows the existing app/title/desktop/output syntax, including quoted
terms. An unavailable thumbnail shows the existing app icon (or a generic
window icon if the icon is also unavailable) and an explicit status rather
than a blank picture. No new preview capture or polling was added.

The tile-selection rank uses readable foreground ink for the actual accent
fill. The separate KWin Alt+Tab switcher retains its original native order,
key handling and activation behavior; this change is confined to Prizma's
chooser.
