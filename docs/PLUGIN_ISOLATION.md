# Trust boundary for extension packs (current and proposed)

**Status:** Prizma ships declarative theme/widget definitions, not executable
plugins. This document is a security design and evaluation plan for a possible
future executable extension runtime; it is not approval to ship one. No sandbox,
signing infrastructure, download service, executable loader, or new OS permission
is implemented by this plan.

## What the current packs can and cannot do

| Input | What Prizma consumes | What it must never grant |
| --- | --- | --- |
| Theme v1 | A bounded complete set of visual tokens, contrast-checked; short inert name/author/description and license metadata | Code, QML imports, commands, dynamic assets, URLs/paths as configuration, fonts, new APIs, changes to workspace or permissions |
| Widget v1 | Exactly one fixed local aggregate reading; host-defined number/bar style | Provider registration, network calls, file paths, clipboard, notifications, individual process/account data, arbitrary labels or code, new timers |
| Remote theme index | Explicitly fetched metadata from one configured HTTPS origin; digest-bound validated theme bytes on separate selection | Arbitrary destination/origin from pack, executable downloads, runtime refresh, trusted publisher identity just from a SHA-256 digest |

The real widget card selects from the existing host projections. A valid
network-rate widget does **not** turn on network-speed tracking: it requires
the existing user opt-in and a fresh valid aggregate sample. The preflight is
a human-readable description of that one data path, not an API permission or
probe. A theme's author, name and description remain bounded plain metadata;
even if text contains URL-like punctuation, it is not interpreted as a location,
link, command or asset. A theme file chooser reads/writes only a separately
user-selected local file, never a file named inside a manifest.

Untrusted complete JSON is parsed and schema-checked before preview/install.
Duplicate object member names (including escape-equivalent spellings) are
rejected rather than trusting a parser's last-key-wins behavior. Theme
store loading skips only an ambiguous/invalid record and keeps valid siblings;
reading does not itself rewrite the store. Widget store updates continue to
fail closed on ambiguity. Unknown fields/versions, excess size, bad namespaces
and arbitrary metric/provider names are not extension hooks. There is no
way to request a broader capability from v1 metadata.

## Threat model for executable extensions

Assume an extension, its maintainer account, dependency chain, index service,
or update could be malicious. Attacks include reading API credentials,
clipboard, private project files and notifications; invoking shell/OS APIs or
moving windows; collecting/forwarding host telemetry; persistence at startup;
spoofing approval prompts and official package identity; malicious archive
paths/links; denial of service (CPU, memory, storage, IPC flood); downgrade or
replay across versions; and leaking previous readings after revocation or
presentation mode. The user may decide that even a signed extension is
untrusted. A signature authenticates exact bytes and a signer, not safety.

Protected assets: personal files and project paths, credentials, provider
tokens, clipboard, display/request identity, private/presentation state,
desktop configuration, existing shell/desktop operation, app integrity and
machine resources. The extension must be disposable; failure cannot take down
the main panel or alter personal settings. Defend against same-user malicious
plugin code within supported sandbox boundaries; do not claim to defend a
compromised kernel, administrator, or host application.

## Architecture to evaluate, not silently enable

1. **Keep pack v1 unchanged.** An executable extension must use a new,
   non-overlapping format/version. Installing any v1 definition never
   discovers or loads code. Do not put third-party QML/JS in the primary
   QML engine, import path, environment, shared process or plugin search path.
2. **Separate disposable runtime process.** Only host-owned reviewed runtime
   code is launched; start with a small deterministic extension interface or
   constrained interpreter with no ambient OS bindings. The broker is the
   sole route to any host reading. Prefer a restricted runtime plus real OS
   sandbox, not merely one or the other.
3. **Per-platform confinement gate.** Evaluate Linux namespaces and seccomp
   with a minimal approved read-only runtime bundle, empty private working
   directory and no user filesystem mounts or network; do not assume namespace
   availability. On Windows evaluate AppContainer/low-privilege restricted
   helper plus Job Object resource limits; a Job Object or ordinary restricted
   token alone is not file confinement. On macOS evaluate a dedicated signed
   helper with App Sandbox and narrowly scoped entitlements; do not rely on
   deprecated ad-hoc sandbox APIs or assume development ZIPs supply isolation.
   Validate exact packaging and OS support; if enforcement cannot be proven,
   do not launch extensions on that platform. Never silently run unsandboxed.
4. **Typed broker contract.** Begin with the same scalar local aggregates as
   widget v1, delivered only when independently enabled/visible. Use private
   inherited IPC rather than a public listening port; authenticate child
   instance, bound frame length, nesting, message rate and in-flight requests;
   reject unknown schema, methods and versions. Use explicit request IDs,
   instance/generation and monotonic expiry. Never send backend objects,
   paths, credentials, native handles, or callbacks. Render a host-owned
   validated card description only (no HTML, URLs, QML, executable fonts or
   external image loads). No file, shell, network, provider, clipboard or
   desktop-write methods by default. A future method needs separate review.
5. **Manifest and consent.** A new extension manifest can declare only broker
   capability IDs, compatible protocol version, package ID/version and
   immutable content digests. An explicit preflight derives a requested/allowed
   intersection in the host (unknown capability is failure; not silently
   granted). The user reviews actual data and side effects, not a free-text
   permission claim. Keep consent scoped to extension identity/version and
   requested capability set; revoked permissions or changed bytes require
   a new explicit review. No auto-grant, inherited privileges or self-update.
6. **Lifecycle and containment.** Start lazily only while the selected
   surface is visible and allowed. Use cancellation generations, close IPC on
   privacy/focus/safe state or unload, terminate an unresponsive helper with
   bounded timeout, clear replies and private projections. Cap memory, CPU,
   subprocess count, output, storage and restart rate. No startup/persistence
   permission; use atomic install/rollback of verified inert bytes and preserve
   previous known-good data. All crash/failure paths degrade to unavailable.
7. **Publication and signatures.** Require a reviewed catalog policy, signer
   trust roots/key rotation/revocation and a canonical signed manifest binding
   exact payload digests/version/protocol/permissions. Verify every payload,
   package path and signature before installation, reject links/traversal/
   special files, ambiguous JSON and inconsistent IDs; no network until
   explicit approved fetch. Verify anti-downgrade and atomic updates. Reject
   unknown/revoked signers, unsupported algorithms and unauthenticated
   updates. A local developer build may be a separate clearly labeled
   test mode containing synthetic data only; it cannot weaken release policy.
   Maintainer must choose signer/publisher, update and recovery policy after
   review; none is selected here.

## Acceptance gates (per supported platform)

- Independent review of sandbox implementation, threat model and packaging.
- Synthetic adversarial extension attempts: read home/secrets/clipboard,
  write personal files, connect network, spawn processes, access GUI/OS
  control, inspect other extensions, evade resource limits and resurrect after
  revoke. Tests assert OS enforcement and unchanged canary files/setting
  bytes; avoid real personal accounts/data. Repeat on a real OS/device under
  ordinary user permissions; compilation or a mock alone is insufficient.
- Adversarial IPC: malformed/duplicate/oversized records, unknown methods,
  spoofed instance, flood, partial frame, stale response, close/reopen,
  privacy transition, missed timeout and crashed runtime. Confirm no late
  render/action, resource leaks, main-panel crash or silent permission grant.
- Packaging/update: bad hash/signature, signer revocation, tampered payload,
  downgrade, archive escapes, install interruption, rollback, unsupported OS,
  uninstall and relative paths. Do not claim isolation or signing before
  independent real-platform validation.
- Explicit product decision on executable ecosystem, API shape, publisher,
  trust policy and security maintenance burden. Until those decisions and
  tests, keep extension support declarative only.

See [widget pack contract](WIDGET_PACKS.md) and [theme pack contract](THEME_PACKS.md)
for the actual supported format. This proposal does not choose a project
license, external executable-code policy or release channel.
