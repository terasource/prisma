# Smooth layout reference: dock and quick settings

Reference: [Smooth by fursonek](https://github.com/fursonek/smooth), specifically the official [dark-theme demonstration](https://github.com/fursonek/smooth/blob/main/docs/images/dark.jpg) (1920×1040). This is an independent Prisma geometry/layout implementation. No Smooth source, images, icons or animation code are included.

Measured reference structure:

- Bar at the bottom, about 40 px high, a series of rounded glass pills separated by roughly 8 px. Resource readings precede the clock/status region and application group; a live media/prompt pill is separate. Optional disk/AI indicators follow the apps.
- Quick settings is approximately 384×458 px: two columns of primary devices, two full-width sliders below, then four columns of smaller actions. Its content is attached to a dock trigger, not a different top-center panel.
- The reference home is a separate taller greeting/media/timer/stash/calendar panel; its launcher is a separate larger search/app grid. This slice does not replace Prisma's existing top notch home or launcher, whose behavior is handled by separate work.

Implemented for explicit `smooth` (not merely a theme):

- Default dock group ordering is status → clock → apps → tray, with available resource readings before date/time; date and time share a single line. Memory is a ring drawn from the actual reported percentage. Song cover/title share one pill and don't overlap their neighboring readings. Separate surfaces, spacing and size still respect user overrides.
- The sound reading opens one existing dock-local quick-settings popup sized to 384×458 where the screen allows it. Its primary tiles are Wi-Fi, Bluetooth, sound (opens the existing mixer) and power (opens the existing supported profile selector). Brightness and volume retain their original sliders and device callbacks; secondary actions retain the original buttons/handlers in a four-column grid. Active tiles and level bars use the actual selected panel accent, including themes without an explicit accent such as Klasik.
- Existing power/profile gating, keyboard controls, popup placement, outside dismissal, and layout switch revocation remain in place. Existing explicit dock-side/group ordering takes precedence; the selected theme, data collection preferences, and per-output profiles are not rewritten. CPU, disk and other optional readings appear if already enabled and available; no new sampling or fabricated values are introduced.

Verification: `test_smooth_reference_structured_dock_and_controls` exercises real QML item geometry, the dock sound click, actual mock-device commands, compact/narrow dock behavior, closing the old popup on layout change and manual whole-side precedence. The regular dock and appearance regressions remain necessary when merging this independently developed slice with other reference layouts. For visual measurement set `PRIZMA_UI_CAPTURES` while running the named test in an isolated profile; it writes the dock and controls screenshots without reading user's personal content. Real compositor glass/blur, exact hardware/provider content, and the reference's complete home/Start layout are not proven by these fixture captures.
