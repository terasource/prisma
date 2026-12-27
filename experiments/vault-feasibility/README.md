# Synthetic vault API feasibility — not a feature

**Do not use this harness to store data.** It has no file arguments, parser,
serialization format, user password, OS keystore, UI, settings, or vault
directory. It operates solely on generated dummy bytes in memory and runs
outside the application's build and installation targets. All keys are
ephemeral; the two fixed specimen strings are not password recommendations.

## Reproduce

On a development machine with an already installed C++17 compiler, pkg-config
and libsodium development package, run:

```sh
bash experiments/vault-feasibility/run.sh
```

The script compiles only this standalone test into a new temporary directory
and removes it on exit. It takes no arguments. It neither installs nor
downloads a dependency. Tested on Linux with pkg-config and runtime libsodium
1.0.22. Windows and macOS compilation remain untested. The KDF trial costs
(2 passes, 64 MiB, explicitly Argon2id 1.3) are bounded demonstration values,
**not** selected deployment parameters. The payloads are deliberately small.

The test creates a random content key, encrypts a generated fixture, wraps
the key under an Argon2id-derived passphrase key with XChaCha20-Poly1305 AEAD,
then destroys the original key before recovering it and authenticating the
pre-existing ciphertext. It rejects a wrong passphrase, modified wrapped key,
salt, nonce and associated-data label. A secretstream probe verifies empty,
one-byte, exact-boundary, irregular and >2 MiB data, samples different stream
headers, rejects the wrong content key, modified associated-data label,
header/ciphertext damage, missing/truncated final record, reorder, replay,
trailing data after FINAL and oversized chunks. It never exposes decrypted
bytes: the test compares the staged bytes to generated expected data after a
valid final record. The sampled-header test is a smoke check, not a
mathematical uniqueness test. No real file recovery is claimed.

## Candidate selection

Use a maintained high-level cryptographic library rather than inventing
primitives. Libsodium exposes both the authenticated XChaCha20-Poly1305
secretstream interface (including final tags and associated data) and the
Argon2id password-based key derivation interface. It has historical independent
review, including the [2017 assessment of 1.0.12/1.0.13](https://www.privateinternetaccess.com/blog/wp-content/uploads/2017/08/libsodium.pdf).
That limited historical report **does not** establish that 1.0.22, secretstream,
or the proposed Prizma integration has been independently audited. Before
shipment, review the exact maintained dependency version/source, advisory and
patch policy, license/packaging, upstream vectors and the Prizma integration itself.

Alternatives: an existing interoperable encrypted-file product/format may
reduce format-review work but must meet recovery, authenticated metadata,
stream-finalization and licensing needs; an OS-keystore-only design improves
convenience but couples access to the provider/device and may break portable
recovery. Neither was selected or integrated here.

## Recovery and key custody options

- **Passphrase recovery:** a random vault root key, independently authenticated
  wrapping under an explicit versioned password KDF, and separate backup of
  ciphertext plus its required recovery metadata. Offline password guesses
  remain possible; choose high-entropy passphrases, tune and bound the KDF,
  and make clear that forgetting the only recovery secret can permanently
  lose access.
- **OS key custody:** optional convenience only after the user chooses; do not
  silently replace recovery. Windows DPAPI typically binds access to the same
  user and computer (the machine-wide flag broadens access and is unsuitable
  here); a roaming profile is a specific exception, not a portability guarantee.
  Apple keychain accessibility and backup migration policy vary by attributes;
  device-only accessibility does not migrate to a different device. Linux's
  Secret Service specification provides session-bound storage APIs; service
  availability, collection locking, provider accessibility and prompt behavior
  require actual integration testing. Search attributes are not secret data.
- **Recommended proposal for later decision:** preserve an independently tested
  recovery envelope even if device convenience is enabled, and make the
  reduced protection of convenience explicit. Verify recovery into a new
  disposable profile with only the declared backup and recovery secret.
  Device convenience must never silently unlock a locked/suppressed vault.
  Lost-provider and forgotten-password policy must be agreed before any UI
  or storage commit. The harness checks only in-memory password recovery;
  rewrap, provider migration and real backup are not verified.

## Container and transactional acceptance contract (proposal, not a format)

No serialized format is defined by the experiment. A future format needs an
explicit versioned, canonical, independently reviewed encoding, preferably an
existing suitable audited format where feasible. Reject unknown versions,
unknown algorithms and unsupported parameter ranges before allocation or KDF;
use exact byte ordering, bounded length fields, integer-overflow checks, and
explicit final-record/EOF rules. A reader must never use changing library
defaults as an on-disk version. Bind the exact format version, object identity,
key-purpose and required metadata to authenticated associated data, with
separate domains for data and wrapping. Password KDF salt, algorithm ID and
limits belong to the authenticated envelope; salts and nonces must be fresh
using library APIs, not application-supplied counters. The stream must verify
every record, exactly one authenticated terminal record, and no trailing data,
before reporting success. Authenticated metadata alone does not prevent replay
of an older complete valid vault; define rollback/freshness expectations.

Before implementation, define an isolated key lifecycle and cancellable
worker with bounded memory, a generation token revoked on lock/sleep/session
lock/privacy/safe/presentation transitions, a dedicated vault directory, and
no data or secret access through organizer/MCP/clipboard/search/logs. Memory
zeroing is best effort, not a guarantee against swap, crashes or malicious OS.
Verify regular-file identity and no-follow paths from open descriptors/handles,
avoid touching existing outputs, use protected temporary storage on the same
filesystem and durable atomic commit; test symlinks/reparse points, concurrent
writers, TOCTOU, disk-full, permission failures, interrupted writes, locking
mid-operation, metadata tamper, and rollback. Do not delete or move source
files. No plaintext temporary export or decrypted fallback without explicit
destination confirmation; no publication of partial decoded data on any
authentication failure. Probe real >2 GiB streaming without unbounded memory
and validate production KDF parameters on every supported platform.

Gate remains **closed**: independently review the format/key lifecycle,
packaging and user-chosen recovery policy; add deterministic upstream vectors,
fuzzing, crash/fault and physical device tests; validate backup and actual
fresh-profile restoration before calling the feature portable or exposing it.

## Primary documentation

- [Libsodium secretstream](https://doc.libsodium.org/secret-key_cryptography/secretstream)
- [Password hashing and derivation API](https://doc.libsodium.org/password_hashing/default_phf)
- [XChaCha20-Poly1305 AEAD](https://doc.libsodium.org/doc/secret-key_cryptography/aead/chacha20-poly1305/xchacha20-poly1305_construction)
- [Microsoft DPAPI](https://learn.microsoft.com/windows/win32/api/dpapi/nf-dpapi-cryptprotectdata)
- [Apple keychain accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility)
- [Freedesktop Secret Service](https://specifications.freedesktop.org/secret-service/latest/ch01.html)
