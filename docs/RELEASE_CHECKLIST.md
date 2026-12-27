# Release checklist

The current program is development/preview software. A passing CI job creates evidence, not a release approval or license grant.

## Current local evidence

The 27 December local Linux checkpoint at `9abf423`, with the stale-mapping
test assertion tightened in `5dbdb63`, passed 156 JavaScript, 35 KDE CTest,
13 Qt-only native CTest, 219 Qt UI scenarios (218 ordinary plus the required
separate named-screen fixture), the isolated PDF ON/OFF checks, staged Linux
manifest and all 11 private KWin scenarios. The final KWin layout scenario was
rerun after aligning its assertion with synchronous rejection of a consumed
mapping review; actual private window geometry was checked unchanged on failure.
This is not a hosted Windows/macOS CI run, a physical display/device test, or
an end-to-end signed release. The new follow-up commits are being revalidated
locally; see [TODO](../TODO.md) for exact checkpoints. The [asset inventory](ASSET_PROVENANCE.md)
and [vault threat model](VAULT_THREAT_MODEL.md) identify unresolved release gates.

The [real-device acceptance plan](ACCEPTANCE_PLAN.md) lists fixture-safe functional checks and separate native/provider gates.

## Automated checks

- Linux: the Arch-based CI runs the actual KDE build, C++/JS/Qt and Python tests, isolated snapshots and CMake staging. It validates required/allowed staged paths and executable bits and writes `release-manifest.json` in the temporary verification directory. It also runs both Qt-only native layout variants on Linux, simulates an abrupt startup interruption in temporary settings, verifies visual-only `--try`, and checks that smoke/trial modes leave ordinary and stale test settings/cache untouched. Native startup recovery does not claim to restore an OS taskbar: native Prizma does not hide it. Preview and virtual-compositor test profiles drop known live AI/OBS/desktop overrides before running fixtures.
- Windows and macOS: CI builds the real native source for each runner, runs native checks, deploys Qt dependencies and exercises packaged apps with `--check-panels --check-devices`. macOS verifies the DMG read-only and checks Apple Silicon's bundled m1ddc helper/license when applicable. Windows runs the packaged executable without the Qt SDK on PATH. Both packaged hosts also exercise the `--try --check-try` sample window. CI manifests list relative paths, bytes and SHA-256; the macOS manifest covers the final DMG itself, while the mounted app is checked separately (relative in-bundle framework links allowed). Packages upload only on manual workflow dispatch; they are not published automatically.
- Linux KDE protocol notices are exact pinned upstream texts plus separate attribution for only the two generated declarations, staged under `share/licenses/prizma/kde-wayland-protocols/`. The strict manifest requires all three paths and exact SHA-256; missing, changed, empty and linked files fail. This does not select a Prizma license or establish release compliance. See [dependency provenance](DEPENDENCY_PROVENANCE.md).
- Native HIDAPI notices are staged from the existing pinned source, not regenerated: all four upstream license files are required in `licenses/hidapi/` (Windows) or `Contents/Resources/licenses/hidapi/` (macOS mounted app). The validator rejects missing, empty, or linked required notices; no licensing alternative is selected. Verify actual native deployment and complete the dependency review before distribution. See [dependency provenance](DEPENDENCY_PROVENANCE.md).
- The Linux staged manifest includes executable `bin/prizma-local-mcp`. `--check-runtime` verifies the staged Node helper without opening any socket; Node.js 18+ is optional for ordinary panel use and required for this client. Native packages intentionally do not include the unsupported live bridge. Runtime socket directories, locks and saved profile filenames are rejected from package trees.
- For local validation, run `python3 scripts/release_manifest.py linux /path/to/staged/prefix --manifest /tmp/new-manifest.json` (or `windows`, `mac-app`, `mac-dmg` for the corresponding directory). The script intentionally rejects unexpected Linux files, private key/profile-like filenames, non-regular files and escaping or dangling bundle links. When install rules change, review and change the known Linux allowlist alongside them. It reads only the selected tree, never uploads it, and never overwrites an existing manifest or artifact.

### Reproducible fixture coverage

- The normal Linux verification explicitly exercises the default PDF-OFF configuration and fails if no CTest tests are registered. It runs the standalone Today, weather and ambient-tint Qt fixtures, plus a separate required named two-screen offscreen test; the regular single-screen UI suite alone skips that one. These are synthetic fixtures, not live wallpaper/monitor tests.
- To test the optional PDF decoder, use `bash scripts/verify-stash-pdf.sh` on a Linux KDE development environment with an existing matching QtPdf module. `ON` or `OFF` limits the run to one mode. Only the stash Qt test target is built in fresh temporary directories, and the test must confirm that the requested decoder mode is actually active. No dependencies are installed by this script. Enable the **stash_pdf** input when manually dispatching the Linux CI workflow to install the optional module inside the ephemeral runner and exercise ON after the usual OFF suite. Default pull-request and push checks do not install or enable QtPdf. This verifies the decoder fixture, not deployment with QtPdf on Windows or macOS.
- Windows deployment explicitly bundles both `platforms/qwindows.dll` (ordinary launch) and `platforms/qoffscreen.dll` (packaged headless `--try --check-try`); preflight and the release manifest require both files to be nonempty. The smoke still runs with the SDK paths removed. Its failure logs go to the runner temporary directory, not the artifact.
- macOS `macdeployqt` deploys Cocoa, not the SDK offscreen backend. The mounted bundle must contain nonempty `Contents/PlugIns/platforms/libqcocoa.dylib`; the packaged trial runs on Cocoa with a 30-second process deadline and bounded startup diagnostics (`scripts/check_mac_trial.py`). The separate CTest trial still tests the offscreen backend.
- Native CTest jobs also explicitly enable testing and retain PDF-OFF packaging by default. The newly registered focused C++ tests run through the ordinary CTest suite; no special deployment or publishing step is required.

- Arch package generation snapshots one commit for both recipe and source, pins the generated archive hash, and checks the staged `/usr` tree via the existing release manifest before makepkg metadata generation. The builder rejects all passthrough options (including install/dependency/signing flags), works in a private output directory, and publishes exactly one nonempty archive to a real `dist/` directory without overwriting an existing artifact. Synthetic tests use fake build/packaging commands; this is not proof of a real Arch package install.
- Before removing an installed package, use the documented normal exit and opt-in login/integration cleanup. Do not erase settings, notes or an entire desktop configuration to remove Prizma. User-level manual integrations are outside package ownership and may need separate deliberate review. Real uninstall/restoration verification remains a maintainer gate.

## Still requires maintainer approval before public distribution

- [ ] Select and confirm a project license covering original source, documentation and contributions. Audit assets and notices separately; reference projects' licenses do not automatically grant rights to copied code or visual assets. Document third-party dependencies, trademarks and licenses, including the Qt deployment choice, m1ddc MIT notice and vendor license files. A placeholder package license is not distribution permission.
- [ ] Audit tracked source **and Git history** for private data, credentials, generated logs and accidental binaries using an approved secret scanner; review results locally. Never rely solely on filename validation or a package manifest.
- [ ] Run a reviewed platform smoke-test matrix on fresh real hardware with no personal window/data changes: KDE Wayland monitor attach/detach, Windows shell recovery and native shortcuts, macOS permissions and notch behavior; include failure/recovery/uninstall in an isolated test account or VM. Device reads on CI without hardware are not sufficient.
- [ ] Verify package installation/removal in disposable clean environments, and verify the actual release artifacts match their manifests. Sign/notarize and independently verify the final packages if distribution requires it. A plain SHA-256 comparison checks bytes; it is not proof of origin.
- [ ] Prepare versioned README/demo screenshots, reproducible notes, known limitations, support and disclosure channels, and a changelog. Obtain explicit maintainer approval for license, signing, tagging, publishing or changing visibility. No workflow creates a GitHub release, changes repository visibility or requests signing secrets.

### Optional Prizma release availability metadata

Before publishing, decide the canonical public release origin and stable package version. This feature is **disabled** in ordinary developer/source builds and in automated UI checks. The publisher can supply all three CMake cache variables together:

```sh
cmake -S . -B build \
  -DPRIZMA_RELEASE_VERSION=1.2.3 \
  -DPRIZMA_RELEASE_MANIFEST=https://release.example.invalid/stable.json \
  -DPRIZMA_RELEASE_PAGE=https://release.example.invalid/releases
```

The `.invalid` host is an illustration, not a live service. Use the version shipped by that package (not the Git revision) and verify the official page before enabling. Current development packaging keeps its existing version schemes. The manifest contract is a UTF-8 JSON object with schema number `1`, a stable `major.minor.patch` version, and optional plain-text notes (max 4096 characters):

```json
{"schema": 1, "version": "1.2.4", "notes": "Improved display recovery.\nSee the release page for full notes."}
```

Only an explicit click in Updates → Prizma checks this manifest, with an eight-second deadline and 64 KiB response cap. HTTPS certificate validation remains enabled; no redirects, cookies, authentication reuse, installation, artifact downloading, telemetry or scheduled polling. The source sees normal request connection metadata (e.g. IP address), and the generic Prizma request header. No profile/version/device details are transmitted. Manifest links are ignored; the separate configured official page opens only on a user click. Manifest information is **not a cryptographic artifact signature**. Signing, notarization, release publication, and update/rollback installation remain separate release gates.

A successfully parsed result has a session-only, monotonic freshness lifetime of at most 24 hours. This is a maximum age for information, not a guarantee the release is still available. Expiry only marks the result stale, clears the old version/notes/link and asks for an explicit new check; no automatic request or background polling. A failed refresh also clears version, notes and release actions, while preserving only the last successful check timestamp. UI status distinguishes connection failure, timeout, TLS, HTTP, unexpected redirects and invalid/oversized metadata using fixed labels rather than raw network errors. Last-check timestamps reflect local wall time; eligibility uses the monotonic age.

The card displays the configured endpoint host and, while a newer version is fresh, the separately configured release-page host. Open/copy are explicit and only use the configured HTTPS page; no manifest-provided links are accepted. Copy shares only the configured URL and rechecks freshness at click time. The card explicitly does not verify an artifact signature; no updater, download, install or rollback is introduced.

Release metadata rejects repeated top-level `schema`, `version` and `notes` members, including JSON escapes that decode to the same key. Unknown fields (including nested objects) remain inert and cannot control the configured release page. This is ambiguity rejection, not a signature or authenticity check.

Offline `release-updates` test exercises default-off, no automatic/duplicate fetch, numeric ordering, malformed/oversized metadata, redirect rejection, fixed failure categories, short injected expiry/deadline, stale action rejection and ignores untrusted URLs. A captured URL handler and fake network replies never contact an actual host. `native-panel` / `native-island` exercise the card disabled in test mode; the focused offscreen release UI fixture uses fake service/clipboard/browser actions.

### CI runtime maintenance (2026-12-27)

The previous hosted jobs ran Node 20 actions under the runner's forced Node 24
compatibility mode. The first-party checkout, setup-python and upload-artifact
actions are now pinned to the following official verified release commits.
The existing parameters, artifact ZIP behavior, package tests and permissions
are unchanged. Hosted runner logs reported 2.338.2.

- [checkout v7.0.1](https://github.com/actions/checkout/releases/tag/v7.0.1):
  `3d3c42e5aac5ba805825da76410c181273ba90b1`
- [setup-python v7.1.0](https://github.com/actions/setup-python/releases/tag/v7.1.0):
  `6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`
- [upload-artifact v7.0.2](https://github.com/actions/upload-artifact/releases/tag/v7.0.2):
  `cf430e030ddbb5b0abf93d22962f4752f3646cd9`; archive remains enabled by default.

All three pinned action manifests declare Node 24. Pinning a verified GitHub
release commit is not a complete supply-chain audit. The Windows MSVC environment
action still declares Node 20 and has no newer published release at this check;
the real hosted runner supplies forced Node 24. Do not replace compiler
environment setup without equivalent hosted verification.
