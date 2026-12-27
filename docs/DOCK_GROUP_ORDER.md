# Dock group order

Appearance → Dock → Parts → Dock group order controls the left-to-right
order of Apps, Readings, StatusNotifier tray, and Clock independently.
Compact arrow buttons are keyboard accessible and retain focus after a move.
The existing individual readings reorder remains independent. The global setting is shared across outputs and accepts only a complete
four-group permutation. Per-output appearance optionally overrides it for a
unique matching connector slot; reset resumes the current global setting.
See [output appearance](DOCK_OUTPUT_APPEARANCE.md). Invalid/missing values use the existing whole-side preference
and its original geometry; Reset removes the override. Selecting the old
whole-side menu command also restores that legacy arrangement.

With a custom order, only currently visible group widths reserve space.
Groups before/after Apps form independent left/right lanes, with the existing
app packing/overflow policy using their total reserve. Island themes draw
one background for each occupied lane (smooth themes keep per-reading
surfaces). A narrow output first uses the legacy order if it fits; when
neither arrangement fits with launcher/overflow, readings are temporarily
hidden rather than overlapping apps. The saved order does not change, and
returns automatically when room is available. Absent/unsupported tray
and hidden clock remain in their logical order without reserving space.

This changes local presentation only. No platform tray/window operation or
monitor configuration is added. Verification uses all 24 pure permutations
with hidden-group cases, malformed settings, and actual offscreen Qt
settings/keyboard/pointer fixtures. Real physical monitor and native
Windows/macOS checks are separate.
