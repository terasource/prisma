# Local unit conversion in the launcher

The existing QuickAnswers calculator and conversion result card now also has
an explicit local-only unit mode. Type `birim`, `unit`, `convert` or
`dönüştür`, followed by an amount, source unit and target unit. An arrow,
`to`, or Turkish `kaç` are optional connectors:

- `birim 5 km -> m` → 5000 m
- `unit 5 cm to in` → 1.9685 in
- `dönüştür: 100 °F → °C` → 37.7778 °C
- `unit 1 MB -> Mbit` → 8 Mbit
- `unit 1 MiB -> MB` → 1.0486 MB
- `birim 2 saat dakika` → 120 dakika

Length, mass, volume, area, speed, data size, time and absolute temperatures
reuse the existing local conversion families. Metric ton, US gallon and the
Turkish mile alias `mil` retain the existing converter's
conventions. The result's numeric formatting and dimension label follow the
panel language, and Enter copies the numeric result (the same behavior as
existing calculator answers). No result is copied until the user presses Enter
or selects the result.

The explicit mode uses the **same** launcher, with a compact result panel; it
does not search apps/files, request currency rates, open links or run commands.
An invalid, mismatched or unknown unit, temperature below absolute zero, or
unrepresentable numeric result produces an informational row rather than a
copyable result. The row remains available to correct the input. Standard
unprefixed calculator, unit and currency answers remain available separately.

For data sizes, case matters: `B` is byte, `b`/bit is bit;
`MB` is decimal megabyte, `Mbit` is megabit, and `MiB` is binary mebibyte.
All-lowercase shortcuts such as `mb`, `gb` or `mib` are deliberately
ambiguous; the explicit mode explains how to use a precise symbol. Long forms
such as byte/bayt and mbit are also accepted. This corrects the old shorthand
that silently interpreted lowercase data units as bytes.

Either decimal comma or decimal point works. A lone separator is always
decimal, so enter an ungrouped integer such as `1234` when needed. With both
separators the grouping must be conventional: `1.234,5` or `1,234.5`, not
`1.2,3`. Repeated grouping uses triples. The final conversion and currency
results must be finite; large/small results use localized scientific notation.
The existing arithmetic parser remains non-evaluating and bounded.

Verification: `node --test --test-concurrency=1 tests/quick_answers.test.js`
passed 6/6, including arithmetic, currency, explicit syntax, data-unit casing,
inches, invalid temperature, overflow and malformed input. Two targeted
offscreen launcher UI fixtures passed: explicit mode compact height, localized
valid/error rows, keyboard copy, no rate or file-open request for invalid
explicit input, and the previous arithmetic/file-search behavior. Synthetic
valid and ambiguity screenshots were visually inspected. No full build,
network call or live desktop action was performed.
