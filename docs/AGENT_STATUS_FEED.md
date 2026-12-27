# Local multi-agent status feed

In **Sessions**, choose a local JSON file with the folder button. Removing it disables the feed and clears its rows immediately. Only the selected file location is saved. The file is refreshed every five seconds, and invalid, unavailable or expired data is hidden. No producer is installed, and no agent, provider or network session is contacted. Each explicit file picker has a one-use selection identity. Entering private clipboard, presentation or safe mode, leaving Sessions/history, or replacing the feed controller revokes and closes that selection. Later accepted callbacks from the old dialog cannot select a source, even after a new picker opens.

Example (set each `updatedAt` to the current Unix epoch time in milliseconds):

```json
{"version":1,"agents":[
  {"id":"worker-a","label":"Build review","state":"running","updatedAt":1800000000000},
  {"id":"worker-b","label":"Architecture","state":"question","updatedAt":1800000000000},
  {"id":"worker-c","label":"Tests","state":"finished","updatedAt":1800000000000}
]}
```

States: `running`, `question`, `approval`, `finished`, `failed`. Use stable distinct IDs (ASCII letters, digits, dot, underscore, dash, 1–64 characters) and short plain display labels (48 characters). Don't include private IDs, credentials, messages, commands, URLs or personal/project paths in labels. Only status, label, a hashed internal identity, measurement time, and the explicit optional observation fields below reach the interface; unrelated payload fields are ignored. Use an atomic write to replace the file. Up to 32 agents, 64 KiB, regular local `.json` only; five-minute freshness, no symlinks or remote paths. Invalid data removes all feed rows; expired individual agents are removed. Empty snapshots clear the status list.

The feed appears in sessions and the existing attention island, respects focus/presentation filtering, and does not create persistent notification history. `question` and `approval` are **status only**, not interactive approval requests: this feed never approves work, runs instructions, opens URLs, or launches sessions. Arbitrary feed IDs cannot establish a reliable exact provider session identity, so generic rows have no route action. Existing native provider hooks and exact-session handling continue separately.

Etkinlik yaşam döngüsü: geçerli kayıtlı kaynak yokken 5 saniyelik dosya sorgu zamanlayıcısı çalışmaz. Dosya seçilince ilk okuma anında yapılır ve zamanlayıcı başlar; kaynak kaldırıldığında zamanlayıcı durur ve eski satırlar temizlenir. Diğer gerçek AI hook olaylarının takibi bundan bağımsız kalır. İzole session-route probe'a başlangıç/seçme/kaldırma regresyonu eklendi; son birleşik C++ ve probe çalıştırması oyun sonrasına ertelendi.

## Optional observation metadata (compatible with version 1)

```json
{"version":1,"agents":[
  {"id":"worker-a","label":"Worker A","state":"running","updatedAt":1800000000000,
   "startedAt":1799999940000,"provider":"codex",
   "workspace":{"id":"producer-workspace-a","label":"Game"},"task":"Review animation"}
]}
```

- `provider`: optional exact `codex`, `claude`, `gemini`, or `other`. This is a producer-supplied grouping label, not a verified native account/session. Generic rows keep their separate Agent identity and can never execute/route/approve.
- `workspace`: optional object with distinct stable producer `id` (1–64 ASCII letters/digits/dot/underscore/dash) and short display `label` (48 chars). Only a hashed group key and label reach the UI. Two different IDs with the same label remain separate choices (numbered display labels); conflicting labels for the same ID in one snapshot omit that ambiguous scope. This does not map to a real Prizma project path.
- `task`: optional short display title, up to 96 characters, not a prompt, command, URL, private path, email, credential or log text. Optional labels reject controls, format characters and path/URL/email/assignment separators. Unknown or invalid optional fields are discarded without invalidating a legacy status row.
- `startedAt`: optional observed start time (Unix milliseconds), at most seven days before the explicit `updatedAt`, never later. The displayed elapsed is exactly the difference between observations; it does not count up speculatively while the agent may have stopped. The last signal age is shown separately; the existing five-minute expiry still removes stale agents. Missing/invalid timestamps show no elapsed rather than a guess.

Session status filters (all, active, attention, finished) preserve the native sessions and focus policy; explicit agent provider/workspace filters select only matching feed rows and never imply an account/path match. Clear filters by selecting all. Private clipboard/presentation mode stops optional feed polling and clears its rows; leaving it resumes the already explicitly chosen file, not arbitrary sources. Safe/live-probe sessions do not poll the feed. Native provider events and exact session routing remain separate. No task content, commands, credentials, raw workspace IDs, or persistent generic notification history are stored or acted on.
