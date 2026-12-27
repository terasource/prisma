# Desktop Today rail

Integrate as an **optional** compact read-only column in the board. The component is a ScrollView, designed around a 264 px width; assign its allocated height/width from the board and it will scroll instead of overflowing. The actual board now hosts the optional rail; the initial component-only slice remains documented below.

```qml
DesktopTodayPane {
    panel: primaryPanel
    privacyMode: boardPrivate
    onShortcutRequested: mode => {
        // The board owner validates eligibility/current privacy again,
        // then opens one existing Prizma page if the user clicked its shortcut.
        if (!boardPrivate && !primaryPanel.safeMode && !primaryPanel.presentationMode)
            primaryPanel.toggle(mode, true)
    }
}
```

The component consumes the existing panel's `clock`, optional `timeText(date)`, `overview.weather/weatherStatus`, `planner.tasks` and `plannerEvents` (or `planner.events`), `timerRunning/focusSessionStarted/timerFinished/timerText/timerMinutes/remainingSeconds`, `session.media`, `cpuPercent/memoryPercent/batteryPercent/charging` (with metrics fallback), and optional `accent`. It does not request any refresh, run timers, load media artwork/URLs, launch anything, connect to a provider, read account data or write preferences. Missing sources are omitted; absent time is an em dash, not fabricated. Weather displays a last-known label as the source does not expose an observation timestamp.

Agenda shows today's all-day and upcoming timed events, keeping recently started entries for ten minutes, sorted and bounded to three. It excludes planner reminders (handled by the existing reminder surface). The explicit Day / Week selection defaults to the existing Day agenda. Week covers today and the following six local calendar days (including elapsed appointments today), one earliest appointment preview and additional count per date, including empty days. All-day spans use an exclusive end date; exact timed intervals that cross midnight appear on both occupied days with a “Continues” label on later days, while durationless points remain points. The view uses the existing local day boundary helper rather than fixed 24-hour increments; no inferred duration, fetch, new timer, navigation on toggle, or persisted preference. The Calendar shortcut still opens the existing page. Hiding the rail or agenda, card settings, privacy/safe/presentation, or unavailable planner clears the projection and resets to Day. Open tasks are explicitly labeled as open rather than due today, and limited to two; the remaining count is visible. No event URLs, task paths, IDs, cover artwork, or private provider metadata survive display projection. Text is plain and bounded.

Setting `privacyMode`, the existing panel's safe/presentation mode, or its tool presentation mode hides weather/location, task/event content and counts, focus state, media title/artist, and CPU/RAM activity. Only clock/date and available battery remain. No shortcut is emitted in those modes. This protects this rail only; the board host must independently apply the same privacy policy to its other content.

The only explicit shortcut signals are `calendar`, `dashboard`, `focus`, `activity`, `metrics`, `battery`, and `overview`. No navigation occurs automatically or inside the component. No global launch, playback, or desktop manipulation is provided. The optional direct countdown control below emits an explicit validated local intent; it does not own or mutate a timer.

Verification: `node --test tests/today_data.test.js` exercises projections, sorting, limits, data validity and shortcut allowlist. `python3 tests/desktop_today_pane_test.py` uses an offscreen synthetic QML fixture, checks actual pointer-click navigation signal, privacy/safe/presentation transitions, missing data, and no QML warnings. Both are included in `scripts/verify-local.sh`. The board integration is also exercised by focused actual QML fixtures in `tests/panel_ui.py`.

### Board bağlantısı

Normal masa grupları penceresinde **Bugün** düğmesi kapalı → sağ → sol → kapalı seçimini yapar. Ayar yalnız cihazdaki `runtime/organizer` içinde saklanır. Sütun yalnız görünür ve izinli board'da yüklenir; küçük pencere tek sütunlu gruplar veya genişletme önerisiyle uyarlanır. Today kısayolu tıklandığında sadece mevcut Prizma sayfası açılır; yeni veri isteği yok. Özel veya sunum modunda board zaten kapanır. Gerçek işletim sistemi masaüstü katmanı değil, bağımsız normal Prizma penceresidir.

Kart ayarlarında saat ilk sırada sabit kalır. Yalnız altı bilinen isteğe bağlı kartın görünürlüğü ve sırası ayrı ayrı saklanır (`runtime/organizer/todayCards`, `runtime/organizer/todayOrder`). Etkin kartların ↑/↓ düğmeleri en yakın etkin komşuyla yer değiştirir; gizli kartların yuvaları korunur. Düğmeler Tab ile odaklanabilir ve Space ile çalıştırılabilir; taşınan kartın odağı korunur. Bozuk ayarlar otomatik silinmez; açık **Kartları sıfırla** işlemi iki ayarı sıfırlar. Görünür olmayan veri kaynağı zaten boşsa kart çizilmez. Özel/sunum modları düzenlemeyi kapatır. NativeTry örneğinde ayarlar yalnız bellek içindedir; dışa aktarma, sağlayıcı isteği veya yeni poll yapılmaz.

### Explicit countdown control

The focus card can optionally show Start (selected duration), Pause, or Resume. `DesktopTodayPane` projects existing countdown state and emits only the currently valid action; it never starts a timer itself. The real board owner rechecks the current visible rail, enabled focus card, expected countdown action, privacy/safe/non-mirror/non-preview state and existing `toggleTimer()` before applying. Countdown completion can explicitly restart the selected duration; expired pending ticks, invalid/inconsistent state, stopwatch mode and private/safe/demo modes hide or reject the action. No automatic start/reset, duration adjustment, new timer or provider call is added. Pausing/resuming preserves the existing project/remaining time through Main's countdown API. NativeTry hides the real action.

Kart ayarlarında ayrıca 6 noktalı tutamaçla etkin bir kartı başka etkin karta sürükle-bırak. Bırakma hedefi vurgulanır; yazım yalnız geçerli bırakmada bir kez gerçekleşir, diğer etkin kartlar arada kayar ve gizli kart yuvaları değişmez. Escape, dışarı/gizli karta bırakma, eski sıralama/görünürlük ayarı, pencere boyutu, özel mod veya ayar ekranının kapanması sürüklemeyi iptal eder. Saat taşınmaz; Tab ve ↑/↓ düğmeleri hâlâ kullanılabilir. NativeTry aynı işlemi yalnız bellek içi örnek ayarlar üzerinde yapar.

### Normal / kompakt yoğunluk

Kart ayarlarının **Kart yoğunluğu** bölümünden Normal veya Kompakt seç. Kompakt görünüm saat/tarihi ilk sırada ve aynı boyutta bırakır, diğer kartların iç boşluklarını azaltır; gündem/görev listesi ilk satırı ve doğru kalan sayısını, hava sıcaklığı/yer/durum ve son bilinen etiketi, odak süresi ve mevcut kontrolü, medya ile sistem yüzdelerini gösterir. Detaylar için aynı mevcut sayfa kısayolları ve Normal görünüm mevcut. Yeni ölçüm, polling, hesap erişimi veya sayaç yoktur.

Yoğunluk ayrı bir yerel `runtime/organizer/todayDensity` tercihidir (`""` = eski Normal, `"compact"` = Kompakt). Normal seçimi yalnızca yoğunluğu sıfırlar; **Kartları sıfırla** görünürlük ve sırayı sıfırlar, yoğunluğu değiştirmez. Geçersiz değer Normal olarak görüntülenir fakat açık Normal seçimi olmadan yazılmaz. Board, bir yoğunluk isteğinde mevcut görünür düzenleme yüzeyini, izin/gizlilik durumunu ve önceki ham tercih değerini yeniden doğrular. Özel/sunum/güvenli modda yoğunluk düzenlenmez ve hassas kart özetleri temizlenir. NativeTry ayarı yalnız bellek içinde saklar ve deneme sıfırlamasıyla temizler.

### Bugünkü etkin ekran süresi

Sistem kartı, yalnız mevcut yerel süre kaydı etkin ve **Ekran süresi** dock okuması açıkça eklenmişse bugünkü etkin süre toplamını (ör. `2 sa 5 dk`) gösterir. Yeni kayıt veya ayar açmaz; varsayılan durumda bu okuma görünmez. Normal ve Kompakt görünümde aynı etiket ve değer vardır. Son tarihli gün toplamı ile logger'ın mevcut saniyesi eşleşmeli, gün yerel saate göre bugün olmalı ve süre günün geçen kısmını aşmamalıdır; gece yarısında eski değer, logger'ın sıradaki normal güncellemesinden önce de gizlenir. Yalnız tarih/saniye özeti alınır, program/proje adları ve geçmiş günler tutulmaz; saat değişimlerinde yalnız önbellekteki özet doğrulanır, haftalık toplamlar yeniden hesaplanmaz. Bugün kartı yeni `refresh()`, polling, foreground sorgusu veya ağ bağlantısı başlatmaz. Süre kaydı/okuma kapatılırsa, Sistem kartı gizlenirse veya özel/sunum/güvenli mod, aynalanmış/native/örnek yüzey geçerliyse etiket ve değer temizlenir.

### Hızlı ayar kısayolları

Görünür **Sistem** kartının altındaki Hızlı, Ses ve Pil düğmeleri yalnız mevcut Prizma Controls, Mixer ve Battery sayfalarını açar. Kart yalnızca bu düğmeler için oluşturulmaz. Controls kısayolu mevcut gerçek ses, radyo/mikrofon, parlaklık veya güç profili yeteneği ve ilgili çağrılabilir backend ile görünür; Mixer ayrıca mevcut gerçek ses denetimi ve studio/native hub mixer API'sini gerektirir. Pil mevcut geçerli batarya yüzdesi gerektirir ve Sistem başlığındaki ok zaten Pil sayfasına gidiyorsa tekrarlanmaz. Normal görünüm kısa etiket ve simge, Kompakt görünüm erişilebilir açıklamalı simge kullanır. Yeni sistem okuması, cihaz sorgusu, ayar değişikliği, hardware kontrolü veya polling yoktur; yalnız açıkça açılan mevcut sayfanın kendi normal davranışı geçerlidir. Board sahipliği, görünür kart, aynı canlı capability, gizlilik/safe/presentation ve primary non-demo bağlamı tıklamada yeniden kontrol edilir; kart kapalıyken, düzenleme sırasında ve örnek/aynalanmış yüzeylerde bu yeni bağlantılar yoktur.


### Synthetic visual examples

<p align="center">
  <img src="media/today-seven-day-agenda.png" alt="Today rail with fictional next-seven-day events" width="220" />
  <img src="media/today-compact-network.png" alt="Compact Today rail with fictional download/upload rates" width="220" />
</p>

Actual Qt offscreen fixture renders cropped to the relevant cards. The network example uses a valid, fresh synthetic byte-rate snapshot and explicit network-reading opt-in; it is not a live network test or a native platform availability claim. The week example contains only fictional appointments. [Reproduction and provenance](VISUAL_GALLERY.md).
