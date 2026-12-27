# Release asset and dependency inventory (provisional)

This inventory is a local release-preparation checkpoint, not a license grant
or legal clearance. The maintainer has not selected a project license. The
Arch recipe's `LicenseRef-custom` is a placeholder. Do not publish binaries
or treat references from other products as permission to reuse their assets.

## Tracked media as of the 27 December checkpoint (including current visual gallery refresh)

| Group | Count | Repository evidence | Before public release |
| --- | ---: | --- | --- |
| `docs/media/*.png` | 15 | Isolated Qt fixtures described in README.en; four new captures reproduced from the [current visual gallery](VISUAL_GALLERY.md); fictional data, not real accounts | Verify each image contains only fictional data and the maintainer authorizes documentation distribution. Do not add real desktop screenshots. |
| `ui/assets/brands/*.svg` | 5 | Netflix, SoundCloud, Twitch, YouTube and YouTube Music service marks; SVG files contain no license/provenance header | Establish the origin and permitted use of each mark or replace with a generic provider icon. A project license does not grant brand/logo rights. |
| `ui/assets/glass-sample*.png` | 2 | Initial repository assets; used in glass specimens | Find the original image and rights or replace with an original abstract fixture; blurred derivative is not independent clearance. |
| `ui/assets/live-*.jpg` | 4 | Live wallpaper gallery thumbnails, introduced with moving wallpaper feature | Confirm rendered from original shaders/authorized source; regenerate from local shaders if provenance is unclear. |
| `integration/wallpaper/contents/shaders/*.frag.qsb` | 4 | Matching four readable `.frag` sources are tracked; CMake documents qsb generation | Verify shader source provenance and rebuild bytecode from tracked source with pinned toolchain. Record the source license once chosen. |

The list is derived from tracked paths, not user pictures or the home directory.
New assets need the same check. No packaged font file was found in this tracked
media list. Arch lists `inter-font` as a system dependency; it is not evidence
that font files are bundled.

## Dependency categories for distribution review

- Qt 6 components (including optional PDF), KDE Plasma/Frameworks, LayerShellQt,
  Wayland, glib, LZ4, audio libraries: distinguish dependencies installed by
  package manager from runtime libraries bundled with portable Windows/macOS
  outputs; preserve vendor license notices and review the chosen Qt deployment.
- The macOS Apple Silicon helper m1ddc is downloaded only in its configured build
  path with pinned hash; existing CMake bundles its license. Recheck provenance
  and bundled notices before publishing an artifact.
- Optional CLI integrations (Node, screenshot/OCR, recording, dictation, QR,
  device tools) are listed in the Arch recipe; they are external dependencies,
  not automatically redistributed by Prizma. Audit the actual package manifest
  before claiming a distribution license.
- Theme/widget data packs have per-pack metadata; illustrative examples are not
  a license for the application or externally submitted assets. Do not ingest
  unknown remote packs without review.

## Practical release gate

1. Maintainer confirms ownership/provenance of original source and each asset.
2. Select a project license and record third-party notices/deployment conditions
   separately. Replace unresolved graphics and regenerate derived fixtures if
   rights cannot be established.
3. Produce per-platform artifact inventory, review bundled dependencies and
   notices, confirm the build's reproducibility and inspect it for secrets.
4. Obtain explicit maintainer approval before tagging, opening visibility or
   publishing. Passing a local package test is not this approval.

## Local source-hygiene checkpoint

An initial filename-only scan of the tracked HEAD found no conventional private
key/credential filenames, no common plain-text private-key/token markers in
the inspected non-test/non-doc source, and no maintainer-home path hardcoded
in the inspected application/packaging directories. This is not a complete
secret scan or history audit: a dedicated scanner and review of Git history,
contributors' identity exposure, generated binaries and uncommon formats is
still required. No secret value was printed or copied. Local environment and
credential files have explicit ignore patterns for future work.
