# Desktop organizer (first in-Prizma pane)

Open the grid button in the File shelf header to see Desktop groups. Create,
rename and remove your own groups and add an application from the installed
catalogue, or a local file/folder from the explicit system picker. Open one
reference intentionally, or remove it without touching the original. Removing
a group confirms that only references are removed. No shell command, automatic
file scan, desktop icon change, file copy or file move is performed by this
module.

This is a reference organiser **inside Prizma**, not a native desktop layer or
replacement for the Windows/macOS/KDE desktop. It depends on the host's existing
app and local-file open APIs. An application ID must match a current trusted
catalogue/favourite before launch. File references reject remote or UNC URLs,
path traversal, encoded separators, known launcher/script suffixes and
ambiguous Windows path syntax; opening an accepted file or folder delegates to
the existing explicit local-file backend. It does not inspect file contents.

The v1 data model stores at most 12 groups, 24 items per group, 120 total items,
48-character group names, 80-character display labels, 2,048-character refs,
and 131,072 UTF-16 code units of serialized JSON. Group IDs are monotonically
allocated, duplicate names (case-insensitive) and duplicate group references
are refused, and corruption/unknown versions are not silently repaired or
overwritten. The application picker offers at most 80 of the first 2,048
trusted catalogue rows, with search.

Reference metadata is machine-local under the Qt settings category
runtime/organizer (Prizma's backup excludes runtime/), not exported as a theme
or profile. Presentation mode, private clipboard mode and safe mode hide the
panel data and prevent mutation/opening. Entering a blocked mode closes any
open file/folder picker and clears transient selections; existing saved
references are retained. The normal OS file picker may display paths to the
user as part of explicitly choosing a reference.

Verification on this slice: pure JavaScript model tests cover safe persistence,
catalogue identity, canonical references, duplicates and limits. The
mocked Qt UI fixture is prepared in panel_ui.py but must be run later, when a
GUI test/compile is allowed. Physical desktop integration is not implemented.

## Seçilen başvuruları akıllı ayırma

Dosya seçici, klasör seçici veya açıkça seçilen favorilerden `DesktopGrouping.js` önerisi oluşturulur. Belirli belge uzantıları İş/Work, klasör Projeler/Projects, güvenilir katalog uygulamaları Uygulamalar/Apps. Eşleşmeyen, tekrar eden veya zaten gruplu başvurular otomatik dahil edilmez. Grup adı mevcut durumda eşleşiyorsa kullanılır; değilse kullanıcı seçili öneriyi uygularsa oluşturulur. Hiçbir dosya taşınmaz, dizin taranmaz, uygulama açılmaz. Önizleme mevcut kayıt ve katalogla yeniden doğrulanır; değişmiş düzen veya kapasite hatasında hiçbir kısmi değişiklik yapılmaz. Kullanıcı işaretini kaldırabilir; işlem sonrası tek seferlik geri al yalnız aynı kayıt revizyonunda geçerli. Özel/sunum modunda plan/undo temizlenir. Yerel model JS testleri ve seçici fixture'ları mevcut; gerçek QML ve native desktop katmanı doğrulaması bekliyor.

## Separate desktop group board

The organizer pane's board button explicitly opens an ordinary, non-modal
Prizma window, not a desktop overlay. One board per application is used even
when requested from another panel rail. The board shows cards for the current
groups; clicking a reference uses exactly the same revalidated catalog/local
file route as the organizer. Nothing is opened automatically.

Drag a group heading to position its card, or focus it and use arrow keys
(Shift+arrow moves farther). The size button cycles Compact, Medium and Large;
collapse hides only the card's contents. The view button switches each expanded group between its labeled reference list and a compact icon grid (2–3 columns for current card sizes, with scrolling). Both keep the exact same explicit open route, full label accessible by keyboard and hover, and generic file/folder glyphs or app initials without path/thumbnail reads. A per-card reset returns it to the
responsive grid and list view; Reset layout clears geometry and view choices, never reference groups or valid hidden-group preferences. The minus button hides a group without deleting it or moving files. The Hidden groups menu restores one or all even when no card is visible, preserving geometry and view.
The board is scrollable on small screens. Positions are clamped to the
available canvas and stored as normalized fractions; a resize or different
display cannot put a card out of reach. Manually arranged cards may overlap;
select a heading to bring it forward, or reset the arrangement.

Layout v1 contains only up to 12 group IDs, normalized positions, size presets
collapse flags, optional exact `view`: `list` or `grid`, and optional `hidden:true` (8 KiB maximum). Legacy entries without the hidden flag remain visible. Legacy entries without `view` remain valid and show the list; they are not rewritten by opening the board. It is stored separately at
runtime/organizer/boardLayout and excluded from Prizma backups and
theme/profile exports. Unreadable layout metadata displays defaults without
overwriting the saved layout; the explicit Reset layout action can replace it.
The board closes as soon as safe/private/presentation mode blocks the
organizer and does not parse group data while closed or blocked.

This is a normal app window, not automatic desktop placement, icon
management, always-on-bottom behavior, or a replacement desktop surface.

### Direct board reference drag (review first)

Drag a reference tile (list or icon grid) onto another visible group. The topmost card under the pointer is the only candidate; source, full and duplicate groups are not eligible. The target is highlighted, but release only opens a local review with the existing display label, source and destination names. Apply revalidates the original raw store and the exact `Organizer.previewMove`/`applyMove` plan, then writes the two changed group arrays atomically once; the reference retains its kind, label and exact identifier. Cancel, Escape, outside/invalid drop, source changes, privacy or hiding discard the draft. A dragged tile never triggers its click/open action. Keyboard users retain the organizer pane's explicit Move review; ordinary click/Space still opens one reference. The sample NativeTry board does not mutate read-only sample groups. No disk movement, scan, drag MIME/clipboard export, thumbnails, OS icon changes or app launches occur during a reference transfer.


### Synthetic visual example

![Normal Prizma board with a sample reference grid and separate list card](media/board-reference-grid.png)

Upper region of the actual offscreen fixture board: fictional file/folder labels and a generic application initial. The minus controls hide cards, not references. No real file, application launch, or native desktop overlay is shown. [Reproduction and provenance](VISUAL_GALLERY.md).
