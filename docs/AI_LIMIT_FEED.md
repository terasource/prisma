# Optional local AI usage-limit feed

Prizma can display a custom limit provider without signing in, making network requests, running a script, or reading any credentials. Open **Model usage → Plan limits → folder button**, select a local JSON file, and explicitly remove the source with the close button whenever desired. The location is remembered in local settings; no file contents are stored in settings. The manual refresh button re-reads the selected file. Prizma polls it at most once a minute (and clears expired readings when their known deadline arrives).

A producer must keep the file current. Write it atomically where feasible so a reader never sees half a JSON document. Include usage and display labels only, not keys, cookies, e-mail addresses or personal data. The labels are visible on the desktop and should be appropriate for display.

Compatible example:

```json
{
  "accounts": [
    {
      "name": "Personal",
      "windows": [
        {"label": "Daily", "used": 48},
        {"label": "Weekly", "used": 400, "of": 1000, "minutes": 10080}
      ]
    },
    {
      "name": "Work",
      "windows": [
        {"label": "Session", "used": 72, "resets_at": "2099-01-01T00:00:00Z", "minutes": 300}
      ]
    }
  ]
}
```

The sample reset timestamp is illustrative; a real producer must set its actual reset time. A single account object or a top-level array of accounts also works.

- `used` is percent used, unless `of` (positive total capacity) is provided, in which case it is a count. Display values are bounded to 0–100%; negative or invalid numbers are rejected.
- `resets_at` (also `resetsAt`) is optional. Use ISO 8601 with a timezone, date-only UTC, Unix seconds, or Unix milliseconds. An omitted reset is explicitly unknown; an expired window is not shown.
- `minutes` optionally gives a window duration in whole minutes. Explicit labels distinguish windows and accounts.
- `checked_at` (also `checkedAt`) is optional on the root or account. When present it must be current. Otherwise the file modification time represents freshness. Regardless, a file older than 15 minutes (or timestamp more than two minutes in the future) is not displayed.
- Names and window labels must be distinct within their scopes, short, printable plain text, at most 48 characters. A malformed feed shows an error and clears previous custom readings, rather than preserving stale values.
- One local regular JSON file is supported, up to 128 KiB, eight accounts and eight windows per account. Symlinks, remote URLs/UNC paths, non-JSON files, oversized or malformed feeds are rejected. No file watcher or provider authentication is installed.
- Data from a custom account stays separate from the legacy T3 Code provider record. The existing T3 integration still selects the latest account per provider until account identity can be established reliably.

The panel shows every available window, scrolls a long list, and displays the exact reset when supplied. The existing dock chooses a single account according to the existing dock preference and its tightest window. HTTPS sources and authenticated provider adapters are intentionally not enabled by this local-only feature.
