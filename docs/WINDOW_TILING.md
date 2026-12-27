# Selected-window tiling

The Windows pane's tiling dialog is a manual workspace action, not a global automatic tiling mode. Choose 2–4 eligible windows on the current output and desktop. Their selection order determines their positions. Choose a matching preset and review the geometric preview before explicitly applying it. The configured snap gap is supported from 0–32 pixels.

Presets: side by side, stacked, wide + narrow (two windows); thirds, main + two (three windows); grid (four windows).

Only existing, individually identified, visible, movable and resizable windows belonging to the current desktop and activity qualify. Already maximized, fullscreen, minimized, interactive-move, or native-tiled windows are excluded, as are windows on other outputs, desktops or ambiguous identities. Show-desktop mode is unavailable. No applications or URLs are opened; no virtual desktop reassignment or focus changes are requested.

The preview is valid for 60 seconds. Apply recomputes the plan and rejects stale selection, geometry, desktop, activity or output/work-area topology. Undo is separate from profile/resume undo, session-local, and requires the original live window identities and matching post-apply geometry/context; if these are no longer safe, it does not move windows. KWin owner changes invalidate previews and undo. The UI is disabled in presentation and safe modes. This version uses the KDE/KWin backend; unsupported native hosts do not offer the operation.

Verification uses synthetic KWin fixtures and isolated Qt settings/desktop sessions: all 57 Node tests, the layout-projects C++ test, and four targeted panel UI tests passed. Actual compositor interactions, performance and other platform ports remain to be validated.
