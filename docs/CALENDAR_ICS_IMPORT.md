# Import local iCalendar files

Use **Calendar → ICS import** to choose a local `.ics` file. Prizma reads only that selected file and previews the number of new, existing and skipped events, with up to three example titles. **Import** applies the preview; **Cancel** leaves the calendar unchanged. Confirmation uses the already-inspected in-memory records, not a file that may have changed after preview.

This is a one-time import into Prizma's ordinary local calendar, not an ongoing sync subscription. Re-importing the same event UID (or the same recurring occurrence) does not create duplicates or overwrite previously imported events; existing manually-created events remain untouched. Deleting an imported event is done through the normal calendar UI. The original file is never changed.

## Supported

- iCalendar 2.0 `VEVENT` with UID, SUMMARY and DTSTART, including folded UTF-8 lines and escaped summary text.
- UTC times, OS-recognized IANA timezone IDs, and floating local times (interpreted in the current system timezone at import). A timed event retains the exact instant in local storage and displays it using the local timezone whenever the calendar is read. Ambiguous or nonexistent times at DST transitions are skipped rather than guessed.
- All-day dates with `VALUE=DATE`, optionally with an exclusive `DTEND` date; a multi-day entry appears on every covered calendar date without cloning its records. All-day entries have no invented meeting hour and do not trigger timed meeting reminders/countdowns.
- An optional valid compatible `DTEND` and an explicit HTTP(S) `URL`. A timed event appears on its starting date; its end can be retained for export. Joining a meeting still requires a click.
- On export, imported times use UTC and all-day dates keep their original date semantics.

## Limits and privacy

Only regular local `.ics` files are accepted, no remote URLs or UNC paths, symlinks, credential access, network sync or background downloads. Imports are bounded to 1 MiB, 20,000 lines, 8 KiB per unfolded content line, 500 events and a bounded nesting depth. A malformed calendar is rejected in full; unsupported/invalid entries are skipped with a count. Only the finite recurring subset below is interpreted. Calendar-wide scheduling requests with `METHOD:CANCEL`, ambiguous/unknown zones, and the `DURATION` shortcut are not interpreted. Detached instance cancellations in a finite snapshot are supported as described below. Custom `VTIMEZONE` rules are not executed; standard IANA IDs must exist in the local timezone database.

Prizma stores event title, date/start, optional end, optional selected meeting link, and a hash of the UID for duplicate detection. Attendees, organizer addresses, descriptions, alarms, attachments, and other private metadata are ignored. No invitation messages are sent, no alarm instructions execute, and no URL is opened by importing an event. Once confirmed, ordinary timed events use Prizma's already-existing reminders; presentation mode hides these alerts.

## Supported recurring events

- DAILY and WEEKLY rules with exactly one explicit finite COUNT or inclusive UNTIL, optionally INTERVAL; weekly BYDAY supports unique two-letter weekdays with a Monday-start week (WKST omitted or MO). The original DTSTART must match the rule. COUNT counts generated occurrences before exclusions.
- EXDATE accepts comma-separated exclusions and repeated EXDATE lines with the same date/time type as DTSTART. Timed exclusions compare exact instants; a timezone-aware recurrence repeats at the original local clock hour across DST. Timed DTEND preserves the original exact elapsed duration; all-day spans preserve their date duration.
- Each series is bounded to 500 generated occurrences and a five-year scan, and the whole file to 500 materialized events. Infinite, oversized or unsupported series (including RDATE, EXRULE, monthly/yearly frequencies, other BY rules, ambiguous DST times) are skipped as a whole, not partially imported. A file exceeding the total materialization cap is rejected.
- Preview shows the actual number of occurrences to be added, duplicates already stored, and skipped entries/duplicates. Excluded dates are not imported. Recurring occurrences get a stable hash of UID + date/instant, so repeat imports do not duplicate existing occurrences. This is still a snapshot: later changes/cancellations do not edit or remove imported records.


## Detached recurrence exceptions (local snapshots)

This supports a bounded subset of [RFC 5545 recurrence identifiers](https://www.rfc-editor.org/rfc/rfc5545.html#section-3.8.4.4), applied only inside the selected file, not calendar synchronization:

- The same file must contain exactly one valid finite recurring master VEVENT per UID. A detached VEVENT can occur before or after the master. Its RECURRENCE-ID must identify exactly one **original** generated occurrence, not its replacement start. Dates and date-times retain their original value type; UTC/floating/explicit TZID forms must match the master, and an explicit TZID must be the same installed IANA identifier. The importer does not guess another zone or resolve ambiguous DST times.
- A valid detached `STATUS:CANCELLED` removes that occurrence from the materialized snapshot. Its exact UID/reference is sufficient; no fabricated DTSTART, title or link is imported. COUNT still counts original generated instances, before cancellations. A cancellation overlapping an EXDATE is harmless.
- An active detached replacement must include its own valid SUMMARY and DTSTART, with explicit DTEND if the master has one. The value type (date vs date-time) cannot change. The event may move, change title/duration, and carry its own explicit HTTP(S) URL. Missing/incomplete fields are not inherited; attendees, alarms, descriptions and attachments remain ignored. Its duplicate key is still the hash of the UID and **original** occurrence identity, never the moved start.
- Orphaned or unmatched references, multiple masters, duplicate detached references, range changes (including `RANGE=THISANDFUTURE`), unsupported recurrence constructs, or an active replacement conflicting with EXDATE cause that whole UID group to be skipped; other valid groups are still imported. A detached record without a valid UID, or conflicting UID fields in a file containing detached exceptions, rejects the file because group attribution cannot be trusted. Valid cancellations are not counted as unsupported entries, even when they leave no occurrences.
- These exceptions do not change the existing add-only confirmation workflow. Re-importing a changed snapshot does **not** delete a canceled existing entry or overwrite an existing moved one: the matching original-key records remain duplicates. Floating times retain the importer’s existing local-time interpretation; importing from a different system timezone can therefore produce different timed keys. To change previously imported records, the user must edit/delete them explicitly. No network sync, scheduling messages, version/SEQUENCE reconciliation, recurring rules beyond the finite daily/weekly subset, range operations, or ongoing exceptions are implemented.

Verified by the focused synthetic QtTest suite: moved/canceled Warsaw timed occurrences across the DST change, all-day and floating instances, inclusive UNTIL, limits, exact UID/reference matching, conflicting/invalid cases, stable duplicate hashes, and preview/cancel/add-only re-import behavior. No original calendar or file was modified.
