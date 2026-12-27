# Local encrypted vault — design gate, not an implemented feature

Prizma's reference organizer and temporary file stash are not encryption. A vault
must be a separate, explicitly enabled subsystem. This is the design boundary
for roadmap P3-11; no cryptographic container, user key or stored secret exists
as a result of this document.

## Security claim and non-goals

The first version should protect authenticated file contents at rest when locked,
including a copied vault directory or a stolen storage device. It cannot protect an
unlocked process against malware, a privileged OS user, an already compromised
account or a captured screen. File count, total ciphertext size, timestamps and
access patterns may remain visible; document these limitations. No remote sync,
shared key distribution, password manager, clipboard secret history or browser
credential integration in v1. No implication that a vault makes original files or
their backups disappear.

## Design decisions required before implementation

- Select a maintained, externally reviewed authenticated-encryption library and a
  documented versioned container format. Do not implement cryptography from scratch.
  Key derivation, nonce uniqueness, authenticity and large-file chunking require
  separate review, deterministic test vectors and tamper tests.
- Decide between an OS-keystore-wrapped key and a user recovery passphrase. A
  user-keystore-only design may be unrecoverable on another machine, and a forgotten
  passphrase cannot be reset without an independent recovery key. Do not promise
  password recovery until the actual mechanism is selected and tested.
- Keep the encrypted file path and key lifecycle separate from organizer references,
  portable themes, profile exports, backups, settings search, agent MCP and usage logs.
  No vault content or key in previews, telemetry, crash logs or screenshots by default.
- Vault lock on explicit action, timeout, sleep and session lock, plus safe/presentation
  suppression. Clear UI references and transient plaintext buffers on lock; acknowledge
  OS paging and allocator limitations. Authorization must be checked again at use,
  not just when opening a menu.
- No convenience fallback opens the source file when decrypt/authentication fails.
  Fail closed with a generic error and preserve ciphertext. No temporary plaintext
  export unless the user explicitly selects a destination and understands the copy.

## First release workflow

1. User chooses one local regular file and sees a plain-language copy preview,
   including source remains, estimated size and recovery requirements.
2. Explicit confirm creates a new authenticated encrypted copy in the selected
   private vault directory, using an atomic staged write; collisions never overwrite
   an existing item. Source file remains untouched.
3. Verify the encrypted copy, reopen in a controlled fixture, and display success
   only after authentication and durable commit. No source deletion or automatic move.
4. Unlock/list only after verified key availability. Export a decrypted copy only
   by explicit user choice. Forget/relock must not imply source destruction.
5. Back up ciphertext and documented recovery material separately. Recovery must
   be verified on an isolated new profile before advertising portability.

## Verification bar

Synthetic files only until a separate user opt-in. Tests must cover zero-byte,
large and irregular files; independent tamper/truncation/wrong-key and duplicate
nonce cases; interrupted writes, disk-full/concurrent access, incorrect password,
lock during pending work, stale handles, path/symlink/reparse protection, recovery
after restart and on another profile, corrupted metadata and backup restoration.
Audit the dependency and format; require independent code/security review before
a feature flag enables user data. Native OS keystore integrations must each be
verified on real hardware, not mocked into platform parity.

## Stop condition

Keep this feature hidden until a complete implementation with a reviewed threat
model, recovery workflow, packaging and tested security claims exists. No custom
crypto, fake vault view or encrypted-file assertion based only on appearance.
