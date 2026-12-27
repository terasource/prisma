# Open-source release decision brief — P3-01

**No license selected. No permission to publish or redistribute builds.**
This is a technical decision aid based on revision `bd654e2`, the existing
[dependency](DEPENDENCY_PROVENANCE.md) and [asset](ASSET_PROVENANCE.md)
inventories, and the primary license texts linked below. It is not legal advice,
a compatibility opinion, or clearance to release. The maintainer must confirm
rights and resolve distribution obligations for the actual artifact, not just
the source tree.

## Which rights are being decided?

- **Prizma-authored work, subject to ownership verification:** C++/QML/JS
  implementation, Python helpers, integration code, tests, and documentation
  are candidates for a project-wide default license. Confirm origin of each
  copied/adapted snippet, contribution rights, and whether any third-party
  example code (including Qt examples) has its own terms. The Git author
  field alone does not establish authority to license a file.
- **Third-party code and dependencies:** retain their original copyright,
  SPDX expressions, notices and applicable terms. Selecting a project license
  does not relicense Qt, KDE protocol declarations, HIDAPI, m1ddc or other
  components. Record scope separately instead of flattening all licenses to
  the project choice.
- **Images, marks, documentation and packs:** confirm separate rights and
  terms. Ownership of an icon's SVG file or the fact that it can be drawn
  on-screen does not imply permission to distribute the underlying mark.
  Theme/widget metadata or a permissive source license does not authorize
  third-party images.

At this revision there is no root project LICENSE; the Arch recipe still uses
`LicenseRef-custom` and the English README and contribution guide explicitly
leave licensing unresolved. The existing KDE protocol notice directory is
narrowly scoped and does not constitute a Prizma project license.

## Project-authored code: choices for the maintainer

| Option (SPDX) | What the standard text permits/requires | Decision criterion |
| --- | --- | --- |
| [MIT](https://spdx.org/licenses/MIT.html) | Broad use, modification, sublicensing and redistribution, including commercial use, while retaining copyright and permission notices. No general obligation in the MIT text to publish downstream modifications; no Apache-style express standalone patent grant. | Is the priority low-friction reuse, integrations, and permitting closed downstream modifications of original Prizma code? |
| [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) | Permissive redistribution, express contributor patent license with a patent-litigation termination provision, retention of applicable notices, change notices, and handling NOTICE attributions if present. No general source-disclosure duty for a derivative under that text. | Is permissive adoption important, with explicit patent terms and somewhat more notice administration? |
| [GPL-3.0-only](https://spdx.org/licenses/GPL-3.0-only.html) or [GPL-3.0-or-later](https://spdx.org/licenses/GPL-3.0-or-later.html) | Copyleft for conveyed covered works, including source availability, notice, and applicable corresponding-source/installation-information duties under the text. Private use and modification are distinct from conveying a work. The version choice determines whether recipients may select a later GPL revision. | Is preserving downstream recipients' source and modification freedoms more important than enabling proprietary redistribution of derivatives? Decide explicitly between only and or-later. |

These describe **license terms for code the maintainer is entitled to license**.
They do not establish that any of the above is compatible with every Prizma
configuration. All three permit commercial use subject to their conditions;
do not choose an open-source license expecting it to prohibit commercial use,
forking, or charging for copies. If a future separately distributed reusable
library is contemplated, the GNU [LGPLv3 text](https://spdx.org/licenses/LGPL-3.0-only.html)
has specific linking permissions and requirements for libraries and combined
works; that does not make it a necessary default for this desktop application.

Before choosing, answer:

1. Should modified downstream copies be allowed to remain proprietary, or
   should covered distributed derivatives preserve source rights?
2. Are explicit patent provisions important, and is notice management
   acceptable?
3. Is the intended distribution source-only first, Linux package, portable
   Windows ZIP, macOS bundle/DMG, or later a store? Each has its own audit
   scope. A commercial Qt license would be a separate contractual decision,
   not a shortcut implied by the choice of project license.
4. Which contributor submission terms and attribution scheme can the
   maintainer sustain? Establish rights to contributions before altering
   their licensing. Review consequences of later dual licensing separately.

## Dependency release matrix

| Artifact / source component | Evidence already present | Still required before redistribution |
| --- | --- | --- |
| **Qt Linux / native** | Actual CMake targets use Qt Quick, Controls, Concurrent, Network, Multimedia; Linux adds DBus, WebSockets, WaylandClient and Sql, Windows/macOS add Svg/Widgets. Hosted native workflow currently pins Qt 6.9.3, invokes `windeployqt` / `macdeployqt`, defaults QtPdf OFF. | Inventory exact linked and deployed DLLs/frameworks, QML modules, platform/image/multimedia plugins and third-party codecs/SDK redistributables, versions, applicable per-component licenses and corresponding source/notice obligations. Compare the Qt SDK's version-specific SBOM with **actual artifact** bytes and source revisions; static vs shared linking and users' ability to use modified libraries must be reviewed. |
| **KDE / Linux libraries** | System dependencies and linked libraries summarized in existing inventory; KDE `fake-input.xml` and `kde-output-order-v1.xml` match pinned KDE v1.10.0 declarations structurally, retain original SPDX/copyright notices (LGPL-2.1-or-later and MIT-CMU respectively). Exact two upstream texts + separate attribution staged by Linux package. | Determine obligations for actual library/ABI/source variants, generated bindings and KDE plugins/integrations. Verify artifact notices and applicable license/source terms. Do not apply package-wide license field to individual files automatically; distinguish packages installed by the user from files redistributed by Prizma. |
| **HIDAPI native** | Statically linked pinned 0.15.0 source via verified archive hash. Upstream offers alternative license terms (GPLv3, BSD-style, original HIDAPI); exact four license files copied by native build. | Record applicable chosen upstream alternative, verify actual file/notice bytes against pinned source in final ZIP/app, confirm obligations of static linkage and combined work. Merely including all alternatives does not settle the choice. |
| **m1ddc native helper** | Apple Silicon helper pinned source and archive hash, CMake copies MIT notice; hosted bundle checks applicable helper presence. | Verify final helper binary, source version, bundled notice bytes, applicable license, architecture and whether helper distribution is desired. No assumption of signing/notarization. |
| **Optional integrations** | Host APIs / command lookups and optional packages are listed separately. Examples: Kate, browser bridge, Blender, Godot, OBS, recording/OCR/dictation, QtPdf. Default native packaging does not enable QtPdf. | Audit if each integration code is included, linked, executed externally or redistributed. For optional QtPdf/PDFium, OBS linkage, FFmpeg/codecs, whisper models, OCR data and future vault/plug-in dependencies, inspect the enabled configuration's licenses, notices and (where relevant) model/data rights. A system-installed external tool is not automatically bundled. |

Important Qt distinction: the [version-specific Qt 6.9 licensing page](https://doc.qt.io/archives/qt-6.9/licensing.html)
lists modules with open-source GPLv3 rather than LGPLv3 options, including Qt
Wayland **Compositor**, Qt Quick 3D and Qt 5 Compatibility Graphical Effects.
The direct CMake and QML import inspection at this revision did not identify
these specific GPL-only APIs; Qt Wayland **Client** is not the compositor
module. This is not a complete list of deploy-time plugins or bundled sources,
nor a compatibility conclusion. Check each selected Qt release and actual
artifact against the full list.

For an LGPL-covered deployment path, review the exact LGPL version,
including section 4 of [LGPLv3](https://spdx.org/licenses/LGPL-3.0-only.html)
on combined works: applicable notices and license copies, permitted library
modification/reverse engineering for related debugging, suitable replacement
or relinking mechanisms, and source/installation material where required.
The [Qt official LGPL/GPL obligations guide](https://www.qt.io/development/open-source-lgpl-obligations)
also highlights practical distribution requirements. Dynamic linking alone,
a link to a vendor webpage alone, a passing CI job, or carrying only a
project LICENSE is not evidence that all conditions have been met. Review
the actual delivery channel; app-store terms, signing and update behavior
can affect the permitted use of modified components. Do not presume any
commercial Qt entitlement exists.

## Exact media and provenance gates

Existing tracked groups at the inspected revision:

- `ui/assets/brands/{netflix,soundcloud,twitch,youtube,youtubemusic}.svg`:
  all five have unresolved mark origin/use permission. Establish rights or
  replace with original generic symbols before distribution.
- `ui/assets/glass-sample.png` and `glass-sample-blur.png`: determine source
  image and redistribution rights (a blurred derivative is not proof of new
  rights), or replace with original authorized fixture.
- `ui/assets/live-{aurora,silk,stars,waves}.jpg`: verify each is rendered from
  an authorized original source, or regenerate from verified shaders.
- `integration/wallpaper/contents/shaders/{aurora,silk,stars,waves}.frag` and
  four matching `.frag.qsb` files: confirm shader authoring/provenance and
  toolchain; regenerate bytecode from reviewed source and record attribution.
- 15 `docs/media/*.png` synthetic screenshot specimens: verify every captured
  fixture is fictional and permitted to distribute, including visible logos
  and dependencies. No real desktop screenshot should replace those specimens.
- No tracked font binaries in the inventory; the Arch dependency `inter-font`
  is installed separately. If a future package embeds font files, check the
  actual font version, applicable license and notices independently.
- New example themes/widgets/plug-ins or user submissions: inspect each
  incoming asset/source and permission. The application's chosen license
  does not automatically extend to community content.

See [asset inventory](ASSET_PROVENANCE.md) for the evidence and counts. This
brief does not grant permission to retain any unresolved asset in a public
release or make an ownership claim about the remaining source.

## Release order / approval gates

1. **Ownership and source gate.** Confirm project and contributor rights;
   review reference-inspired/copied material; resolve or replace all assets
   above; inspect **Git history** and artifacts locally with a suitable secret
   scanner, without exposing credentials. Filename checks are insufficient.
2. **License decision.** Maintainer chooses precise project SPDX identifier(s),
   named rights holders, component/documentation/asset exceptions, contributor
   terms and attribution scope; verify with qualified review if necessary.
   Only after approval add the project license text, per-file exceptions,
   appropriate SPDX headers and update package metadata/README. Existing
   third-party notices stay intact.
3. **Dependency delivery gate.** Produce an actual platform SBOM and archive
   source/build/notice/provenance materials needed by the selected route;
   map each distributed component to immutable version/hash, license,
   applicable notice and source fulfillment. If unsure, omit the optional
   component or defer that artifact. Qt's
   [third-party notices](https://doc.qt.io/qt-6/licenses-used-in-qt.html) and
   [SBOM documentation](https://doc.qt.io/qt-6/sbom.html) explain the upstream
   inventories; retrieve matching SDK-version metadata, not blindly the newest
   website list. No artifact SBOM generated by this document.
4. **Verification gate.** Clean disposable install/upgrade/recovery/removal
   tests and physical device checks, verify the built package matches its
   manifest, validate users' applicable source/library replacement route,
   document limitations and support/disclosure channels. Hashes prove content
   equality, not publisher identity. No signing/notarization or account
   credentials should be used without explicit later authorization.
5. **Publication gate.** Only after the above and separate maintainer approval
   decide source/public repository visibility, tag, release artifacts,
   signing/notarization, store/distribution and update channels. A staged or
   hosted CI preview is build evidence, not public release clearance.

The detailed [release checklist](RELEASE_CHECKLIST.md) still applies. This file
is intentionally documentation-only; no root LICENSE or package-license field
was changed.
