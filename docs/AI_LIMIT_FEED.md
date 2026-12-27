# Optional AI usage-limit feeds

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

The panel shows every available window, scrolls a long list, and displays the exact reset when supplied. The existing dock chooses a single account according to the existing dock preference and its tightest window.

## Optional HTTPS source

The globe button in **Model usage → Plan limits** reveals an address field. Typing or editing an endpoint does not contact it. **Enable** explicitly selects that URL and replaces any local-file source. Choosing a file similarly disables/cancels HTTPS, and the remove button disconnects either source. At most one custom source is active.

- Only a user-provided credential-free HTTPS URL with a hostname and path is accepted. User information, query strings, fragments, invalid URLs and insecure protocols are rejected. Do not enter signed links, passwords, or secrets in the path either. A saved URL is local settings data and continues polling after restart only because it was explicitly enabled.
- JSON response uses the same schema as the local file, but must contain a current `checked_at` (or `checkedAt`) timestamp on the top-level object or on every account. A recently downloaded old response must not be mistaken for fresh quota. Add the current measurement time in ISO-8601 with timezone or Unix seconds/milliseconds; no placeholder date should be used.
- Automatic GET requests run no more than once per minute, with a manual refresh option and only one in-flight request. A ten-second hard deadline, 128 KiB response cap, no compression, no redirects (even HTTPS-to-HTTPS), standard TLS certificate validation, no cookies, authorization headers, credential reuse, cache or proxy authentication. No credentials or third-party accounts are collected. The request goes directly to the explicitly entered endpoint; its server naturally sees the normal network connection metadata.
- A response must be HTTP 200 and valid, fresh JSON. Invalid data, timeout, TLS errors or any non-200 response clear the previous custom results. During refresh only still-current readings remain visible; each window/account expires at its reset/freshness deadline without requesting the endpoint more frequently. Only sanitized reading fields are cached in memory, never the raw response body. Disabling or changing the source aborts the request and ignores late responses. The dock continues to hide limits in presentation mode.

Authenticated provider adapters are not included. Keep the endpoint public to your intended network (without exposing secrets in the quota JSON), and use the local file mode for private/authenticated providers.

## Estimated runway (legacy T3 only)

Prizma never infers account identity from cache filenames. When a provider has exactly one cache file, two consecutive fresh observations can show an approximate exhaustion time in Model usage. The measurement must be at least two minutes apart, increase by at least two percentage points, use the same unique labeled window, positive duration and exact reset timestamp, both belong to that window, and project exhaustion before reset. An unchanged timestamp does not add a sample. The in-memory estimate disappears if observations or identities become ambiguous, stale, unavailable, or changed; no history, telemetry, or identifiers are written or shown. This is a conditional linear extrapolation, not a promised quota or an account-level forecast.
