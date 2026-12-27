# Community theme packs

Prizma supports declarative community **theme packs**, not arbitrary executable QML/JS extensions. A theme file can change appearance but cannot read data, run commands, alter keybindings, move windows, or use the network. This format is intentionally small and portable across the KDE/Linux, Windows and macOS hosts.

## Use a pack

1. Open Prizma Settings → Appearance → **Community themes**.
2. Expand **Local example catalog** to browse the bundled Boreal, Copper Dusk and Violet Night examples, or choose a local `.prizmatheme` / `.json` file, or paste raw JSON / `Prizma/2 <JSON>`. Selecting a catalog tile only fills the same import preview and scrolls to the comparison; it never installs or wears a theme.
3. Review the name, author, license and color previews. Select **Add**. Installation does not change your current appearance.
4. Pick the newly installed theme in the gallery or search `theme <name>` in the launcher. The previous appearance is still available via Undo.
5. Copy a pack code or export the JSON file from its row. Removing a worn pack goes back to Classic; it does not change your dock shape or any permissions. A preset based on an absent pack is hidden until the pack is installed again.

## Make a pack

To create a pack without editing JSON, select a supported theme, adjust its colors and appearance, then choose **Create a pack from current look**. Enter your own author, ID, description and license; preview the data before adding. Invalid contrast or unsupported appearance values stop the draft.

Start from [Boreal](../examples/themes/boreal.prizmatheme), [Copper Dusk](../examples/themes/copper-dusk.prizmatheme) or [Violet Night](../examples/themes/violet-night.prizmatheme). Copper Dusk and Violet Night are original local palette/shape variations of the existing illustrative Boreal sample. Their existing example attribution and license metadata are preserved as sample metadata, not a declaration of the project's own license or a grant over third-party content. No external pack or asset was fetched; publishing and project licensing remain separate maintainer decisions. Set your author and the actual SPDX license identifier for your contribution. Choose a unique `community.<slug>` ID and don't change that ID when adjusting the colors. Update all tokens instead of injecting CSS/QML. The format is `{"format":"prizma-theme","version":1,"author":"…","license":"…","theme":{…}}`.

| Token | Valid values |
| --- | --- |
| `id`, `name`, `about` | `community.` namespace, short plain-text name and description |
| `ground`, `bright`, `quiet`, `soft`, `faint` | `#RRGGBB` |
| `card`, `raised`, `chip`, `pressed`, `edge` | `#RRGGBB` or Qt-style `#AARRGGBB` |
| `levels` | `bar`, `ring` |
| `cards` | `solid`, `glass`, `line`, `cut`, `neon` |
| `tabs`, `start`, `figures` | `dot`/`fill`/`words`, `warm`/`own`, `bold`/`light` |
| `switcherLight`, `preset`, `outer`, `inner` | boolean; -1 to 3; 0–32; 0–24 |
| `icons.tab` | `line`, `color` |
| `settings` | only `pace` (25–250) and `dockOpacity` (60–100) |
| `glass` | complete bounded appearance values; blur/transparency are kept restrained |

The static catalog manifest (`prizma-theme-catalog`, version 1) is bundled with the application, bounded to six entries, checked by the existing theme validator and compared exactly against the repository's local example files by `tests/theme_catalog.test.js`. It has no download URLs, code, or remote refresh, and remains available independently of the remote metadata pilot below. Catalog browsing and candidate comparison are unavailable during safe/private/presentation modes.

All fields in the sample are required. Unknown fields and duplicate JSON member names (including escape-equivalent names at every depth) are rejected, as are invalid colors, namespaces, unsafe or unreadable palettes. Names are bounded, the file is capped at 8 KiB, and at most 12 packs can be installed. Invalid/ambiguous persisted entries are ignored individually without hiding valid siblings; reading the store does not rewrite it. The candidate-only access summary identifies appearance-only access, without code, personal data or external requests. Adding/removing packs is blocked in safe/private/presentation modes. Theme file import/export dialogs are per-open local reviews, revoked when leaving appearance, entering a blocked mode, changing the file service, or (for export) changing the exact installed store. A delayed acceptance cannot borrow a newer review. Export chooses the currently validated pack by exact ID, never a path inside a manifest; the local destination remains the user’s separate file chooser selection. Safe mode ignores every community pack. There is no automatic download or update of third-party packs.

## Validate before contributing

The [JSON schema](prizma-theme.schema.json) can be associated with `*.prizmatheme` files in your editor for completion and token validation. Do not add a `$schema` field to a pack itself. The runtime additionally verifies color contrast, file size and duplicate identifiers; the CLI uses that exact validator, with no network or dependencies.

```sh
node scripts/validate-theme-pack.js examples/themes/boreal.prizmatheme
node scripts/validate-theme-pack.js --all
```

Use a new ID for a different theme. The repository-wide example validator rejects duplicates in the submitted batch.

## First pack workflow

Use **Create a pack from current look** and explicitly enter your own
metadata, or copy a bundled example into a scratch directory and edit that
copy in a text editor. Give it a new `community.<slug>` ID, name, author,
description and the actual license for data you have rights to contribute;
do not leave the example author/license as your own. Keep the original
example and personal settings unchanged. Validate the **new file**, for
example:

```sh
node scripts/validate-theme-pack.js /path/to/my-theme.prizmatheme
```

The path is a placeholder for your own local file. This command reads only
the chosen pack and the repository validator; it doesn't import or install
the theme. Validate it together with the bundled examples to detect ID
collisions:

```sh
node scripts/validate-theme-pack.js examples/themes/*.prizmatheme /path/to/my-theme.prizmatheme
```

Review the comparison using a disposable or synthetic profile before
installing; the validator doesn't judge appearance quality or grant
redistribution rights. A reviewed proposal to add a bundled example must
update both `examples/themes/` and the static `ui/ThemeCatalog.js` manifest
exactly (maximum six catalog entries). Do not add a file to the bundled
catalog directory without that review. Then rerun `--all` and
`tests/theme_catalog.test.js`. A local standalone theme can be imported
without catalog inclusion. Use the [PR template](../.github/PULL_REQUEST_TEMPLATE.md)
for the proposed example and evidence.

## Contributing

- Submit data-only packs via PR alongside light/dark wallpaper screenshots of Settings, Home, Controls and the launcher (when available), with normal and reduced motion. No private notification text, tokens, account IDs, files, executable scripts, or copyrighted assets.
- Use `node --test tests/themes.test.js tests/theme_packs.test.js tests/theme_catalog.test.js` and the isolated QML tests; if the PR adds a behavior or shape rather than a palette, contribute it to the shared component system first.
- The maintainers review readability, compact layout, icon contrast and unsupported capabilities. New QML behavior is reviewed and shipped as part of Prizma itself. A future widget extension API needs its own permissions, lifecycle and performance design; theme files do not grant that access.

### Yerel kişisel görünüm geçmişi

Topluluk paketinden farklı olan eski kişisel görünüm kayıtları okunurken en fazla 128 KiB JSON ve son 12 benzersiz ad değerlendirilir. Bilinen ve aralık içindeki cam/tema ayarları korunur; eski kısmi kayıtlar geçerlidir. Eksik topluluk temasına başvuran görünüm, paket geri gelene kadar görünmez fakat okuma ham kayıtları değiştirmez. Sadece kullanıcının yeni kayıt/kaldırma eylemi normalleştirilmiş listeyi kaydeder. Renk, animasyon hızı, cam ve yerel ikon paketi kimliği dışında veri uygulanmaz.

Geçerli import kodu bulunduğunda galeri ile aynı statik `ThemePreview` yapısı iki sütunda görüntülenir: aktif temel tema ve yeni paket. Halka/çubuk, sekme, kart yapısı, cut ve cam karşılaştırılır; kişisel ayarların birebir görselini iddia etmez. Önizleme dosyayı kurmaz veya aktif görünümü değiştirmez. Geçersiz/boş kodda örnekler yüklenmez.

## Optional remote catalog (index and digest-bound review)

An official catalog host and publishing/review process have **not** been chosen.
The `PRIZMA_THEME_CATALOG_INDEX` build-time CMake variable defaults to empty;
source and unconfigured package builds therefore display “Remote source not
configured yet.” No endpoint, telemetry, automatic refresh, user accounts,
or asset downloads are supplied. The bundled gallery is always the fallback.

A future maintainer-approved configuration can point at one HTTPS index
(no credentials, explicit port, query, fragment or redirect). Opening the
gallery does not contact it; pressing **Check index** makes a single anonymous
GET, with cookies, authentication reuse and caching disabled. The 8-second
absolute deadline, 64 KiB response cap, and 64-entry bound cannot be changed
by the server. Closing the gallery, leaving the appearance pane or entering
private/presentation/safe mode clears the ephemeral index and candidate and
cancels pending requests. Failures clear the affected preview without affecting
local examples. Index refresh cancels any in-flight manifest and replaces the
generation token; old IDs alone cannot authorize a fetch.

Version 1 index example (synthetic metadata, not a deployed service):

```json
{
  "format": "prizma-theme-index",
  "version": 1,
  "entries": [{
    "id": "community.boreal",
    "name": "Boreal",
    "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "manifest": "themes/boreal.prizmatheme"
  }]
}
```

Unknown fields, wrong versions, duplicate IDs or paths, invalid IDs/names,
non-lowercase-hex SHA-256 values and unsafe manifest paths reject the whole
index. IDs and names follow the local pack namespace and length constraints.
Manifest paths must be relative to the configured index directory and use
simple ASCII segments and the .prizmatheme extension; absolute paths, parent
traversal, escapes, fragments, queries and cross-origin URLs are rejected.
The index shows names and IDs in pages of six. Selecting **Fetch and preview**
sends one separate anonymous GET for the exact listed ID and current generation
only; the destination is the private, validated same-origin path, never a URL
supplied by a theme. This uses the same 8-second deadline and redirect/cookie/
authentication/cache controls with an 8 KiB response limit. SHA-256 must match
the indexed digest over the exact received bytes before any decoding or JSON
parse. The UTF-8 JSON must identify the exact listed ID and name. The shared
strict ThemePacks validator then validates the declarative data and contrast
before showing the normal current-vs-candidate comparison. Code, assets,
external references and unknown fields are not supported. Adding a pack is a
separate explicit action; applying its appearance remains separate again.
Discarding a candidate, closing the gallery, privacy, or refreshing the index
invalidates the review; late results are ignored. Existing local examples,
manual import and removal remain intact. A digest binding bytes to an index is
not a signature, endorsement or identity proof. A real reviewed source,
publication/review policy and remote rollout are still deferred.

The CTest `remote-theme-catalog` exercises the actual index and exact-byte retrieval client via an injected
synthetic Qt transport; the Qt UI suite exercises strict validator integration,
explicit add and stale/privacy cancellation. No real external URL is used in tests.

Executable extensions are a separate, undecided design; see [plugin isolation](PLUGIN_ISOLATION.md). No executable loader or new permissions are introduced.
