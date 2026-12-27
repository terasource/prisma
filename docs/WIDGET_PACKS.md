# Data-only widget manifest v1 (pilot)

Prizma supports a small, opt-in declarative widget format. It is **not** a script/plugin runtime and does not load QML, JavaScript, native libraries, web pages or external data providers. The first supported type is a compact card for an existing aggregate device metric in Overview. It uses Prizma's own `PanelWidgetSurface`, existing metric values, icons and theme tokens.

Open **Overview → Widget packs (gear)** or **Settings → Widget packs**. Paste a manifest or use Example, inspect the sample-value card (42%, explicitly labeled as an example), then click Add. Preview does not read or change the live metric, theme, arrangement or settings. A valid example is:

```json
{"format":"prizma-widget","version":1,"id":"community.widget.cpu-bar","metric":"cpu","style":"bar"}
```

Optionally prefix the same JSON with `PrizmaWidget/1 `. Fields are exact: version 1, `community.widget.` plus 1–32 ASCII lowercase letters/digits/hyphens (first must be alphanumeric), `metric` in `cpu`, `memory`, `battery`, and `style` in `number`, `bar`. Unknown fields, duplicate keys/IDs, other versions/types and inputs over 1024 characters are rejected. At most three cards are installed. The installed cards show actual existing aggregate readings, or `—` if missing/out of range; the example value is never used for live cards. No new polling, process discovery, file access, credentials, or requests are introduced.

The settings store contains only the validated canonical manifest records. Malformed, duplicate or oversized stored data is left untouched, with an error in the manager rather than silent replacement. A user can explicitly remove an installed manifest or copy it via the manager; the export is only its canonical data definition, never live readings, theme/workspace settings, files, paths, or user information. There is no file import, remote catalog, third-party code execution or external plugin permissions in this pilot.

Cards and manager are hidden in safe mode, presentation, private clipboard or active focus-quiet mode (and when the privacy state is unavailable). Closing privacy/focus mode restores the installed definitions without additional actions. Cards are scoped to Overview's compact row, not the existing monitor-specific rail widget layouts. The built-in WidgetGrid is unchanged.

Tests: `node --test tests/widget_packs.test.js`; offscreen fixture `PanelTest.test_widget_manifest_preview_install_metric_export_and_privacy` in `tests/panel_ui.py`. Real Windows/macOS hardware metrics and distributed third-party manifests remain unverified.
