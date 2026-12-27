# Local multi-agent status feed

In **Sessions**, choose a local JSON file with the folder button. Removing it disables the feed and clears its rows immediately. Only the selected file location is saved. The file is refreshed every five seconds, and invalid, unavailable or expired data is hidden. No producer is installed, and no agent, provider or network session is contacted.

Example (set each `updatedAt` to the current Unix epoch time in milliseconds):

```json
{"version":1,"agents":[
  {"id":"worker-a","label":"Build review","state":"running","updatedAt":1800000000000},
  {"id":"worker-b","label":"Architecture","state":"question","updatedAt":1800000000000},
  {"id":"worker-c","label":"Tests","state":"finished","updatedAt":1800000000000}
]}
```

States: `running`, `question`, `approval`, `finished`, `failed`. Use stable distinct IDs (ASCII letters, digits, dot, underscore, dash, 1–64 characters) and short plain display labels (48 characters). Don't include private IDs, credentials, messages, commands, URLs or personal/project paths in labels. Only status, label, a hashed internal identity and measurement time reach the interface; extra payload fields are ignored. Use an atomic write to replace the file. Up to 32 agents, 64 KiB, regular local `.json` only; five-minute freshness, no symlinks or remote paths. Invalid data removes all feed rows; expired individual agents are removed. Empty snapshots clear the status list.

The feed appears in sessions and the existing attention island, respects focus/presentation filtering, and does not create persistent notification history. `question` and `approval` are **status only**, not interactive approval requests: this feed never approves work, runs instructions, opens URLs, or launches sessions. Arbitrary feed IDs cannot establish a reliable exact provider session identity, so generic rows have no route action. Existing native provider hooks and exact-session handling continue separately.

Etkinlik yaşam döngüsü: geçerli kayıtlı kaynak yokken 5 saniyelik dosya sorgu zamanlayıcısı çalışmaz. Dosya seçilince ilk okuma anında yapılır ve zamanlayıcı başlar; kaynak kaldırıldığında zamanlayıcı durur ve eski satırlar temizlenir. Diğer gerçek AI hook olaylarının takibi bundan bağımsız kalır. İzole session-route probe'a başlangıç/seçme/kaldırma regresyonu eklendi; son birleşik C++ ve probe çalıştırması oyun sonrasına ertelendi.
