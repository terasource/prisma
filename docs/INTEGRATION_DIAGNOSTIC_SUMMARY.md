# Copyable integration diagnostic summary

Open **Settings → General → Platform support** or **Device Studio → Diagnostics**. Click **Preview** to produce a compact read-only text snapshot, then **Copy** to copy exactly the reviewed version. **New summary** explicitly takes another snapshot. This is not a live export, a support upload, or a permission/polling action. The clipboard adapter reports a request (not a guaranteed external clipboard delivery); when unavailable, select/copy the displayed text manually.

The stable English field/code schema contains only:

- UTC capture timestamp, fixed platform identifier, configured semantic Prizma release version when available (strict numeric major.minor.patch; otherwise unreported). Numeric OS version is not currently exposed and is marked unreported.
- Existing KWin layout bridge availability (snapshot, not a fresh response).
- Browser native-messaging manifest state and local listener state, plus the timestamp of the existing installation/listener check.
- Per-browser reply codes from any already-requested project-tab check, if its observation was less than 60 seconds old when the summary was captured. Older reply status and timestamp are shown as expired, not live. Code-only metadata is retained in memory, without any project association.
- Kate plugin presence, fixed connection state, and observation timestamp (unreported when no check completed).
- OBS fixed connection/error code and state-transition timestamp, or unsupported/unreported. It does not read the localized/raw error message, connection port, credentials, stream or recording activity, or raw OBS payload.

Fixed values are explicitly allowlisted and unknown/malformed values map to unknown or unreported. No raw source object is serialized. No names of local files, paths, URLs, host labels, tabs, windows, projects, device names, credentials, request IDs, raw logs, release notes, or arbitrary error strings enter this report. The existing probe cadence is unchanged: opening the platform status card or taking/copying a summary does not start a new KWin/browser/Kate/OBS query. The existing Device Studio diagnostics tab continues its own pre-existing local checks. Timestamps are attached when those existing checks or OBS connection transitions happen; no independent timer is added.

Safe mode, presentation mode, private clipboard mode, closing/collapsing the view, or leaving the diagnostics tab immediately clears the preview and disables copy. The copy action checks the same privacy guard again. Any already explicitly copied text is not recalled from the OS clipboard; the app does not automatically transmit the summary.

Tests: adversarial pure projection fixtures (unknown codes, malicious text, invalid versions/timestamps, expiry, unsupported platforms and privacy); isolated Qt UI tests (preview, exact snapshot copy, no extra probes, private/safe/presentation clear, both UI surfaces); existing synthetic backend fixtures assert that static/Kate observations are timestamped and browser reply metadata contains only fixed adapter status codes and timestamps. Actual Windows/macOS and real external integration availability are not asserted by the fixture.
