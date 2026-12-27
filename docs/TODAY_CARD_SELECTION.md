# Today rail local card selection
The board's Today rail has an explicit card-selection button. Weather, agenda,
tasks, focus, media and system cards can be individually hidden. The clock remains
the stable default; selecting cards does not open or run a widget. The existing
data source and visibility policies still apply. For example a visible weather
card does not fetch a city, and unavailable metrics remain unavailable.

The local hidden-card array contains only six allowlisted IDs and lives with
runtime organizer settings; no personal values, URLs or references. Defaults
show the ordinary existing cards; malformed settings are left untouched until
the user explicitly resets the card selection. Hidden agenda/tasks/media/weather
projections are not retained in the presentation model. The board closes when
privacy/presentation mode begins, and the rail closes its editing controls.
The synthetic native trial can experiment with card selection only in memory.

The layout remains ordered by its standard categories: custom card sorting,
arbitrary third-party widget types and real OS desktop-overlay integration are
separate work.
