# Yerel ajan kontrolü — v1 güvenlik sözleşmesi (taslak)

İlk kaynak dilimi **çevrimdışı komut doğrulaması**, ikinci dilim izole fixture IPC/MCP taşıması ve üçüncü dilim normal KDE oturumunda sınırlı opt-in tema ve Bugün yerleşimi incelemesidir. Ajan tarafında komut icrası veya etkin uygulama yetkisi yoktur. Neaty Desk videosundaki doğal dil → düzen fikrine Prizma'nın mevcut izinli servisleri üzerinden yaklaşır; herhangi bir sağlayıcıya istek göndermez.

## İleti

En çok 16 KiB UTF-8 taşıma, tek JSON nesnesi, `{version:1,id,method,params}`. Ek alan, bilinmeyen sürüm/metot/eylem, bozuk veya büyük kayıt reddedilir. CLI örneği (yalnız validasyon):

```sh
printf '%s' '{"version":1,"id":"demo","method":"preview","params":{"action":"theme.select","arguments":{"themeId":"aurora"}}}' | node scripts/validate-agent-command.js -
```

| Metot | Parametre | Davranış sözleşmesi |
|---|---|---|
| `capabilities` | `{}` | Onay gerektirmeyen yerel yetenek özeti; kişisel veri yok |
| `preview` | `{action,arguments}` | Destekli ve izinli eyleme ait fark, hiçbir yazma yok |
| `apply` | `{token}` | Yalnız geçerli işlem-onayı ve tek kullanımlık token ile; token tek başına onay değildir |
| `undo` | `{token}` | Ayrı işlem geçmişi/geri alma; destekli güvenli değişikliklerle sınırlı |

Eylem sözleşmeleri: `theme.select(themeId)`, `group.create(name)`, `group.rule(selectionId,groupId,extension)`, `today.place(side)`, `file-rule.prepare(extension)`, `dock-clock.prepare(side)`, `today.anchor(side,outputId)`, `workspace.restore(profileId)`. Bunlar **sözdizimi allowlist'i**; destekli görünmeyen bir eylem çalıştırılamaz. `selectionId` Prizma'nın kullanıcı tarafından açıkça seçilen yerel referanslarından çıkan kısa ömürlü opak kimliktir, dosya yolu değildir. `outputId` dışarı verilen seri numara değildir. Gerçek hesap/işlem oturumu, shell/komut satırı, dosya yolu ve metin içinden başka komut seçilmez. Ham dış MCP verisi `approved` alanı veremez.

## Uygulama sınırı

1. Çekirdek salt okunur yetenek ve preview sorgulanabilir; `AgentCommandPolicy.js` sadece şema/önizleme koşulunu denetler.
2. Fixture C++ adaptörü OS kullanıcısı ile sınırlandırılmış Unix lokal socket veya Windows named pipe, grup/ACL denetimi, varsayılan kapalı. MCP stdio adaptörü ile CLI aynı çekirdek sözleşmeyi kullanır; dış ağ dinleyicisi yok. Boyut sınırı decode'dan önce uygulanır, bozuk frame ve kuyruk sınırı.
3. Preview mevcut layout/theme revision ve capability durumunu sabitler. Platformun güvenli rastgele kaynağı ile oluşturulan token, en çok 60 saniye, aynı yerel istemci/oturum ve revision, tek kullanım. Zaman monotonik, replay/sleep/hotplug'da geçersiz. İşlem başlamadan kullanıcı yerel arayüzde açıkça onaylar. Kayıt ve yerel onay dış payload'dan kabul edilmez; apply token atomik biçimde tüketilir.
4. İstemci veya uygulama kapandığında açık onaylar temizlenir. İşlem hata verirse kısmi değişiklikleri geri almayı dene ve fail-closed durum bildir. Özel/sunum moduna geçiş güvenilir yetkiyi iptal eder. Teşhisler kişisel başlık, dosya yolu, ajan oturumu veya token içermez.
5. Fixture: `tests/agent_command_policy.test.js` bilinmeyen metot, ek alan/shell, ham path ve sahte approval reddi; stale/expiry/used/yerel onay yokluğu. CLI sadece doğrulayıcıdır. Sonraki gerçek testler: iki farklı istemci, aynı token replay, bağlantı kopması, yanlış OS kullanıcısı, permission değişimi, gerçek panel kapalıyken fail-closed. ACL/IPC/MCP protokol testi olmadan entegrasyon açılmaz.

## Uygulanan ikinci dilim: yerel taşıma prototipi

`src/agent/local_command_server.*` ve `scripts/local-agent-mcp.js` yalnızca **fixture** denetleyicisi için hazırdır. Gerçek Prizma paneline bağlanmadı; kurulum, arka plan servisi, otomatik başlangıç, kayıtlı varsayılan socket veya TCP yok. C++ nesnesi yalnız `start(explicitSocketName)` çağrılırsa dinler. Unix soketi için mutlak, aynı kullanıcıya ait ve grup/diğer erişimine kapalı dizin gerekir; kilit dosyası eşzamanlı uyumlu başlangıçları sıralar. Mevcut socket bilinçli olarak silinmez/değiştirilmez. `QLocalServer::UserAccessOption` aynı OS kullanıcısıyla sınırlama ister; Linux fixture izinleri doğrulanır, farklı UID/macOS/Windows ACL doğrulaması henüz yapılmamıştır. Aynı OS kullanıcısına ait başka süreçler bu sınırda güvenilmeyen istemcilerdir; hiçbir yürütme yetkisi elde etmezler.

- Tek bağlantıda bir UTF-8 JSON satırı, LF dahil değil tam 16 KiB sınır, en çok dört canlı istemci, 1.5 saniye bağlantı son tarihi; bozuk UTF-8/JSON, yinelenen anahtarlar, ek alanlar ve aynı frame içindeki birden fazla ileti reddedilir. İlk geçerli satıra yanıt verilip bağlantı kapanır; sonradan gönderilen ikinci bir satır işlenmez. `stop()` bağlantıları kapatır. Şema C++ tarafında yeniden denetlenir.
- Capability yanıtı `mode: fixture-only`, `methods: [capabilities, preview]`, `apply: false`, `undo: false`. Preview yalnız güvenilir fixture denetleyicisinin kabul ettiği allowlist eylemlerine `preview-only`, `executable: false` döner. Argüman, kullanıcı ID'si, path, token, hata ayrıntısı veya ham veri yansıtılmaz. `apply` ve `undo` her zaman desteklenmiyor; onay veya token oluşturulmaz.
- MCP stdio köprüsü açık socket yolu ister: `node scripts/local-agent-mcp.js --socket /path/to/explicit/fixture.sock`. Bu komut **dinleyici başlatmaz**. MCP `initialize`, `notifications/initialized`, `tools/list`, `tools/call` (`capabilities`, `preview`) protokolünü destekler; tek bekleyen istek, 2 saniye istemci son tarihi ve 16 KiB giriş/yanıt sınırı vardır. TCP/URL adresi kabul etmez. Yanıtı tekrar kesin allowlist ile doğrular, beklenmeyen alanları reddeder. Fixture yoksa `local_unavailable` döner.

Genel masaüstü kontrolü, ajan tarafında uygulama ve revision/token yaşam döngüsü taslakta kalır. UI'ye bağlanmadan önce ayrı ACL testleri, per-platform doğrulama, permission değişimi, kapalı/sunum/özel mod iptali ve user-approved preview → apply/undo sözleşmesi gerekir. Bu dilim herhangi bir gerçek masaüstü, uygulama, dosya, terminal veya tema eylemi çalıştırmaz.

## Sınırlı gerçek panel önizlemesi (üçüncü dilim)

Normal KDE/Linux Wayland oturumunda **Ayarlar → Genel → Yerel ajan önizlemesi (MCP)** anahtarını kullanıcı açıkça açabilir. Varsayılan kapalı, sadece o oturum için; QSettings'e izin kaydedilmez, yeniden açılışta yeniden sorulur. Güvenli mod, PNG/performance önizlemesi, native live-probe veya native macOS/Windows preview bu bağlantıyı sunmaz. Özel pano/sunum modu ve uygulama kapanışı dinleyiciyi durdurur, bekleyen ajan önizlemesini iptal eder. Özel moddan dönüş bağlantıyı yeniden açmaz.

Bağlantı yalnız aynı kullanıcıya ait özel runtime dizininde üretilmiş benzersiz socket'e gider. KDE/Linux paketinde `prizma-local-mcp` çalıştırılabilir betiği panel ile aynı kurulum `bin/` dizinine gelir. Node.js 18+ gerekir (desteklenen LTS sürümünü kullan); Arch paketinde `nodejs` isteğe bağlı bağımlılıktır. Panel Node.js'i veya npm paketlerini kendisi kurmaz ya da çalıştırmaz. Ayarlar yalnız Node çalıştırılabilir dosyasını ve kendi yanındaki kurulu yardımcıyı bulduğunda tam yollarla kabuk için tırnaklanmış bir komut gösterir. Bu dosya varlığı kontrolüdür, Node sürümü veya canlı bağlantı doğrulaması değildir.

Kurulu yardımcı için dinleyici açmadan runtime kontrolü: `prizma-local-mcp --check-runtime`. Çalıştırılabilir yardımcı veya Node yoksa ayarlar nedeni belirtir; bağlantı yalnız kullanıcı açarsa benzersiz socket yolunu kopyalayabilir. Geliştirici ağacında kurulu yardımcı varmış gibi gösterilmez; kopyalanan yolu `node scripts/local-agent-mcp.js --socket '<socket>'` komutuna elle verebilirsin. MCP istemci yapılandırması için programı `node` ve argümanları `["/absolute/path/to/prizma-local-mcp", "--socket", "<socket>"]` olarak ayrı gir; gösterilen komut kabuk içindir. Native Windows/macOS paketleri bu yardımcıyı veya canlı bağlantıyı sunmaz. Aynı kullanıcı süreçleri capability ve preview talep edebilir, hiçbir işlemi icra edemez. Socket yolu her yeni opt-in'de değişir.

Gerçek MCP bağlantısında capability `mode: local-preview`, `actions: [theme.select,today.place,file-rule.prepare,dock-clock.prepare]`, `apply: false`, `undo: false` bildirir. Mevcut yerleşik tema kimliği `theme.select`, genel Bugün kolonunun konumu `today.place({side:"left"|"right"|"off"})` şeklinde istenebilir. Ekran kimliği alanı yoktur: ayrı ve rezervde tutulan `today.anchor(side,outputId)` desteklenmez. Bugün zaten istenen konumdaysa talep reddedilir. Panel başka bir sayfada, oyunda, onay beklerken veya özel/sunum modundayken talep reddedilir; önizleme gerçekten hazırlanmadıkça başarılı yanıt yoktur. `review-prepared` sonucu yalnız inceleme ekranının hazır olduğunu belirtir, ayar değişmedi. Ajanın bir onay token'ı, Apply/Undo aracı, dosya/yürütme/OS komutu veya dock uygulama yetkisi yok. Kullanıcı mevcut tema veya Bugün konumu ile öneriyi yan yana görür, yerel düğmeden **Uygula** veya **Vazgeç** seçer; değişen appearance snapshot'ı veya 60 saniye boyunca onaylanmayan ajan önerisi geçersizdir. Tema veya Bugün ayarı eski değere geri dönse bile bekleyen dış inceleme yeniden etkinleşmez; yeni talep gerekir. Uygulanan değişikliğin geri alınması yalnız yerel UI ile mümkündür. Oyun veya bekleyen onay başladığında dış inceleme iptal edilir; Bugün isteği panoyu açmaz ve grup, kart veya dosya ayarlarına dokunmaz.

Bu aşama yalnız Linux fixture kontrolü ve stdio köprü testleriyle doğrulanmıştır; gerçek oturum testi, farklı UID/macOS/Windows ACL ve dış apply/undo yetkilendirmesi kapsam dışıdır. Native platformlarda bilinçli olarak kapalıdır. C++ fixture akışı `fixture-only` olarak ayrı kalır; canlı yanıt şeması `local-preview` + `review-prepared` ile ayrıştırılır. Önizleme hazırlamak, yerel kullanıcı onayı almak değildir.


### Yeni dosya kuralı için yerel hazırlık

`file-rule.prepare({"extension":"pdf"})` yalnızca tek küçük harfli ASCII uzantıyı (1–12 harf/rakam) alır; yol, hedef grup, dosya kimliği/içeriği veya komut alanı kabul etmez. İzinli panel açık, boşta, izleme kapalı ve en az bir yerel grup varsa Yeni dosya önerileri sayfası açılır; geçersiz veya yürütülebilir uzantı yerel doğrulamadan geçmez. Kullanıcı uzantıyı görür, klasörü ve hedef grubu **kendisi** seçer, ardından İzlemeyi başlat düğmesine basar. Bu hazırlık klasör taraması veya izlemeyi başlatmaz, dosya taşımaz, grup oluşturmaz, hiçbir dosya verisini MCP'ye döndürmez. Yerel Start sonrasında mevcut oturumluk izleyici normal şekilde çalışır; öneriler yine tek tek yerel onay ister. Vazgeç, sayfadan çıkış, gizlilik/sunum/oyun/onay, bağlantının kapanması veya 60 saniyelik bekleme süresinin dolması taslağı siler. Ajan Start, Apply veya Undo çağıramaz; rezervdeki `group.rule` sözleşmesi hâlâ desteklenmez.


`dock-clock.prepare({"side":"left"|"right"})` yalnızca genel dock saati sırası için aynı yerel önce/sonra incelemesini açar. Saatin uygulama grubunun diğer tarafına taşınması dışındaki sıra değişmez. Zaten istenen taraftaysa, saat gizliyse veya ekran görünümü ayarı okunamıyorsa istek reddedilir. Ekran kimliği, özel çıkış sırası, dosya yolu veya başka bir parametre kabul edilmez; ekranlara özel mevcut sıralar değiştirilmez veya dışarı döndürülmez. Yalnız görünür incelemenin yerel onayı başarılı `review-prepared` yanıtı üretir; Apply/Undo dışarıdan kullanılamaz, token verilmez. Kullanıcı yerel Uygula/Vazgeç düğmesini seçer. 60 saniye içinde onaylanmayan taslak, gizlilik/sunum/oyun/onay veya bağlantının kapanmasıyla iptal edilir. Kaydedilmiş genel sıra veya çıkışa özel ayar değiştiğinde taslak geçersiz kalır; eski ayarı geri getirmek onu yeniden etkinleştirmez.
