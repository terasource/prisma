# Prizma: referans paritesi ve platform sözleşmesi

27 Aralık 2026 · Başlangıç revizyonu `c37a943`.

## Güncel kontrol noktası (13:50)

Aşağıdaki eski tablolar tarihsel izlenebilirlik içindir; tek sıralı güncel iş
listesi [TODO.md](../TODO.md). Referanslardan davranış alınır, kaynak/marka/
varlık kopyalanmaz. Gerçek Windows/macOS platform eşitliği iddia edilmez.

| Referans | Uygulanan güvenli ürün dilimi | Ayrı kalan |
|---|---|---|
| Maxinspo / tasarım sistemleri | Ortak görünüm tokenları, cam/halka/çizgi, tema karşılaştırması, kompakt navigasyon, 18 yerleşik tema, hareket temposu ve suppression, actual Qt kontrast/taşma testleri | Fiziksel native ekran ve gerçek GPU performans bütçesi |
| Smooth | Dock durum/pin/taşma, pencere seçici kesin kimlik, ekran başı boyut/ikon boşluğu, mevcut KDE hotplug/tam ekran | Tam native tray/Win32/macOS desteği ve per-output kenar/sıra |
| Refract | Yerel oturum ve derleme inceleme, medya exact MPRIS seçimi, not araması/etiket, görev checklist, ICS kaynak/istisna, birim dönüştürücü, pano/raf, ekran editörü ve bildirim geçmişi | Gerçek AI oturumları, posta inbox OAuth ve telefon izinleri; gerçek native donanım |
| Neaty Desk | Ayrı sürüklenebilir masa grubu penceresi, seçili klasör tarama/grup önerisi, oturumluk yeni dosya watcher, Today sol/sağ/kartlar, local AI tema/Today review, otomatik süreli hava/yağmur/kar, dosya önizleme ve çoklu URI kopya, bağlam önerileri | Gerçek OS desktop katmanı, daha geniş MCP review tipleri, gerçek share entegrasyonu, şifreli kasa (yalnız tehdit modeli) |
| Ekosistem | Yerel statik tema kataloğu, 5 veri tabanlı widget türü, mini gezgin/süreç listesi, kaynak/manifest testleri, geçici Linux paket, İngilizce README ve örnek ekranlar | İzinli yayın, lisans/provenance kararı, hosted CI ve Windows/macOS fiziksel testleri |

Son tamamlanan birleşik kontrol: 210/212 Qt arayüz (iki özel fixture),
150/150 JS, 34/34 KDE, 12/12 native, 15 dosyalı geçici Linux paket.
Sonraki birleşim: 156/156 JS, 35/35 KDE, 13/13 native ve hedefli Qt
testleri geçti; kanonik tüm test/özel KWin devam ediyor. Geçmişte oyun
sırasında ağır işler ertelenmişti; Alp 12:27'de doğrulama için izin verdi.
Performans/Rust çalışması ürün hedefinden sonra kalır.

## Tasarım kaynakları ve kararlar

- [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/) — işletim sistemine doğal uyum, güvenli alan, klavye ve erişilebilirlik; masaüstünde dokunma hedefi ile fare hedefini ayır. Yazıda mevcut `Look.family` ve `Look.type()` kullanılır; küçük metinlerde aşırı ince ağırlık yok.
- [Fluent 2 Layout](https://fluent2.microsoft.design/layout) — 4 mantıksal piksel temel; birlikte çalışan öğelerde 4/8, bölüm içlerinde 12/16, bölüm aralarında 16/24. İkon optik hizası dışında yeni 5/7/9 gibi keyfi boşluklar ekleme.
- [Ant Design Grid](https://ant.design/components/grid/) — sütun oranları: geniş panolarda 24 parçaya bölünebilen 12/12, 8/8/8, 6/18; küçük adada iki eşit sütun veya tek sütun. Sayfaları mekanik olarak 24 sabit sütuna bölme.
- [Material 3](https://m3.material.io/) — pencere genişliği ve gerçek içerik ihtiyacına göre liste/kart/iki sütun; dar alanda taşma değil kaydırma. Birincil eylem sabit kalır.
- [Atlassian spacing](https://atlassian.design/foundations/spacing/) — 8/16/24 boşluk ritmi; Fluent'in 4 tabanının katı olarak aynı ölçeği kullanır.
- [IBM Carbon spacing](https://www.carbondesignsystem.com/building-blocks/foundations/spacing/overview) — semantik boşluk tokenları, tekrar eden kartların eşit hizası. `Look.unit`, `gap`, `inset`, `controlHeight`, `bodySize`, `captionSize`, `headingSize` mevcut ortak kaynaktır. Yeni bileşenlerde bu tokenlar kullanılır.
- [X referansı](https://x.com/maxinspo/status/2136754550472056863): 18 saniyelik örnek, cam navigasyon/güvenli alan (0 s), uyarlanabilir medya kartı (3 s), 4 piksel ikon ızgarası (6 s), dalga (9 s), medya listesinde boşluk seçimi (11–13 s). Her temada tutarlı hiyerarşi; farklı tasarım sistemlerinin bileşenlerini gelişigüzel karıştırma.
- Refract, kullanıcının `ssstwitter.com_1798354044937.mp4` dosyası, 105.5 saniye, 2560×1440. 5 saniye aralıklı kareler ve ses çözümlemesi: konuşma tespit edilmedi. Yeniden sıralanan bar, görünüm ve renk (0–20 s), oturum dönüşü (25–35 s), posta ve kodlar (40–45 s), telefon bildirimleri ve çağrılar (~50–55 s), müzik temaları (60–65 s), notlar (~70 s), hesap makinesi (75 s), bildirim ve takvim (80 s), pencere döşeme (~90 s).
- [Smooth](https://github.com/fursonek/smooth), 0.6 README, GPL-3.0. Özellik davranışları referans alınır; kaynak kodu, markası ve varlıkları kopyalanmaz. Prizma'nın C++/Qt mimarisi korunur.

## Ortak uygulama kuralları

- Semantik renkler ve geometri `Look.qml`, tam temalar `Themes.js`, davranış mevcut C++ servisleri. Başka bir platformun API'sini arayüzden çağırma. Tema asla kalıcı pencere yerleşimini, kısayolları, kullanıcı verisini değiştirmez.
- Varsayılan açık gereksiz ağ istekleri yok. Posta, telefon, bildirim kodları, AI kaynakları ayrı ve isteğe bağlı; sunum/özel modda hassas içerik gizli. Bir entegrasyon yoksa sahte veri gösterilmez.
- Windows ve KDE bar + ada; macOS ortak ada ve izinli yerel entegrasyonlar. macOS sistem Dock, Mission Control ve global kısayollar varsayılan olarak korunur. Daha geniş Linux compositor desteği ayrı arka uç gerektirir.
- Her özellik: önce ortak arayüz ve veri sözleşmesi, sonra platform uygulaması, sonra izolasyon ve gerçek donanım testleri. Uygun değilse sistem ayarına yönlendirme veya kullanılamıyor açıklaması. Kurulu kabuk ve oturum otomasyonu test sırasında değiştirilmez.

## Parite tablosu

K = kaynakta mevcut; P = kısmi/eksik; A = açık. K gerçek platform testinin tamamlandığı anlamına gelmez. Native portlarda özellik eşitliği ayrı doğrulanmalıdır.

| Özellik | Durum ve kalan iş |
|---|---|
| Serbest dock adası sırası, ikon sürükleme, merkezleme | P: 13 durum okuması artık Shift-sürükle/klavye/menü ile sıralanır, görünmezler sırasını korur; tüm ada grupları ve ekran başına düzen ayrı kalır |
| Üst/alt bar, tüm veya ana ekran, görünür pencereler filtresi | P: mevcut dock politikalarını platform bazında doğrula |
| Kenara gelince açılma, akıllı gizlenme, tam ekran | K/P: temel var; işaretçi merkezinden çift yönlü açılış ve native regresyon |
| Hover magnify, tıklama yaylanması, açılış hop, sakin ve üç hız | P: mevcut hareket ve azaltma ayarı var; açılan pencere gelince animasyon durması, sistem azaltılmış hareket, sade etkiler |
| Cam, açık/koyu, duvar kâğıdı vurgu, tema kodu | P: 18 tema, yerel topluluk paketi/oluşturucu, okunabilir uyarlanabilir KDE ana ekran vurgusu; elle seçilen renk öncelikli, native kaynak yoksa tema rengi; ekran bazlı native kaynaklar bekliyor |
| Refract Glow / dairesel ses ve parlaklık | K: Hale (ortak QML), yatay sürgü, yüzde ve kullanılamıyor; fiziksel Windows/macOS doğrulaması bekleniyor |
| Medya kapak temaları, gerçek dalga, seek ve hover player | P: kaynakta var; eşleşen medya oturumu, farklı sağlayıcılarda doğrulama |
| Dinamik ada: müzik, zamanlayıcı, etkinlik, bildirim, ses, mikrofon/kamera, kod | P: mevcut olay türleri var; kamera kullanım algılama ve öncelik/izinler tüm platformlarda doğrulanacak |
| Home: medya, odak, stash, görev, bildirim, takvim ve doğal tarih | K/P: dashboard, doğal giriş, 10 dakikalık özel mod duyarlı dosya rafı; bildirim merkezinde Türkçe arama ve kaynak/onay/yeni filtreleri; ICS ve native sürükle-bırak doğrulaması |
| Pano araması, tür filtreleri, pin, Win+V ve kısayollar | P: geçmiş/özel mod var; tüm türler, klavye ve OS devirleri, güvenli gizli pano davranışı |
| Ekran görüntüsü animasyonu, drag-out, küçük önizleme, editör | P: mevcut ekran görüntüsü/editör ve sürükleme; native editör ve screenshot yakalama gizlilik izinleri |
| Start/arama: uygulama, Steam, ayar, dosya, hesap, timer, yt/gh/web | P: birçok mevcut; sistem ayarı indeksleme, kısayolu OS'ye döndürme, sağ menü izinleri ve kaldırma doğrulaması |
| Alt+Tab: canlı önizleme, yazıyla filtre, sayı ile seçim, Delete | P: mevcut KDE/Windows bileşenleri; native canlı görüntüler, izinler, Esc iptali; macOS sistem geçişi kalır |
| Pencere önizlemesini drag-to-place, başka monitör, Esc | P: kaynakta temel var; kayıtlı yerleşim önizleme, geri alma, gerçek çoklu monitör |
| Oturum dönüşü ve otomatik döşeme | P: profil kayıt/geri alma ve snap zones; isteğe bağlı açılış önerisi, pencere eşleşmesi, uygulama yeniden açma, kullanıcı verilerini kaydetmeme |
| AI limit halkaları, tüm hesaplar, reset, hız öngörüsü, T3/Claude/Codex/özel JSON/HTTPS | P: T3 sağlayıcı başına son veri; isteğe bağlı yerel JSON çoklu hesap ve tam pencere listesi, süre/freshness, kaldırma; HTTPS, gerçek sağlayıcı hesap kimliği ve tempo bekliyor |
| Ajan bitiş/soru/izin ve ilgili oturuma dön | P: yerel olaylar ve rotalar; T3 çoklu oturumların kesin kimlikle eşlenmesi, gerçek sağlayıcı testleri |
| Quick settings: Wi-Fi, Bluetooth, ses aygıtı, per-app mixer, parlaklık, güç, renk seçimi, night light, tray | P: mevcut backend ve kartlar; aygıt/platform yeteneği, hatada geri okuma, native tray eylemleri |
| GitHub etkinliği, ekran süresi, disk/CPU/RAM/ağ ve duvar kâğıdı adaları | P: veri panelleri var; bağımsız ekle/sırala/kapat, arka plan sorgusunu durdur |
| Bildirim alanı pin/taşma, göster masaüstü | P: tray mevcut; pin/grup taşma ve göster/geri getir platform davranışı |
| Birleşik posta, telefon mesajı yanıtı/çağrı | P: yerel telefon ve bildirim yüzeyi; sağlayıcı bağlantısı, şifre yerine güvenli yetkilendirme, cihaz izni, canlı test |
| Not defterleri, checklist, hatırlatma, hesap makinesi | P: not/hatırlatma/hesap mevcut; defter kategorileri, ortak arama, erişilebilir klavye |
| Erişilebilirlik ve yerelleştirme | P: Türkçe/İngilizce, ölçek ve azaltılmış hareket; klavye testi tüm yüzeylerde, ekran okuyucu, diğer diller |
| --try, her kısayolu geri verme, crash guard, --restore, uninstall | P: önizleme ve kurtarma var; Windows kabuk/tuş restorasyonu gerçek crash ve kaldırma testi, ayrı platform izinleri |
| Güncelleme bildirimi, açık onay, geri dönüş | P: sistem güncellemeleri mevcut; Prizma sürüm imzası, otomatik kurmama, hatada son sürüme dönüş |
| Yayın performansı ve açık kaynak | A: platform CI, boşta CPU/RAM ve açılış ölçümü, güvenli yayın/kurulum, lisans ve varlık envanteri; kullanımdan önce gönüllü beta |

## Sıralı uygulama

1. [x] Hale halka göstergesi, mevcut `LevelInput` erişilebilir slider ve aygıt yazma politikası korunur. Temayı ayarlardan seç, kaynak görünüm testi, fare ayarı, devre dışı aygıt ve cam temaya geri geçiş; eski dock şekli değişmemeli.
2. [x] Topluluk tema paketi v1: dosya/kod, önizleme, galeri, oluşturucu, geri alma, kaldırma ve örnek; [katkı sözleşmesi](THEME_PACKS.md).
3. [x] Tema galerisi 4px tabanı/8px ritmi, 2–4 sütun, kontrast ve isteğe bağlı duvar kâğıdı vurgusu. Medya kartları, gerçek native kaynaklar ve diğer ekranlar ayrı dilimde.
4. [x] 13 dock durum okumasını sürükleme/klavye/menü ile sıralama ve kalıcı kayıt; tüm ada grupları ile görünürlük temelli sorgu politikası açık.
5. [x] Yerel AI feed, çoklu hesap, tüm limit pencereleri ve geçersiz/eski değerlerin kaldırılması. Opt-in HTTPS ve gerçek sağlayıcı kimliği ayrı.
6. [x] Geçici stash (24 referans, 10 dakika, oturum pin, gizlilik, sürükle-bırak). Oturum dönüşü, güvenli döşeme, hızlı arama, bildirim alanı ve sistem kontrolleri ayrı.
7. [ ] Native servis eşitliği (Windows, macOS, KDE) ve gerçek izin/hardware doğrulaması; kısayol/kurulum/kurtarma.
8. [ ] Lisans seçimi, bağımlılık envanteri, CI, imzalı sürüm ve beta ölçümleri. Smooth'dan kaynak alınacaksa GPL yükümlülükleri ayrıca değerlendirilmeli; bu aşamada alınmadı.

## 27 Aralık uygulama kaydı

- `6131e7e`: Hale, halka seviyeleri; referans parite tablosu.
- `621f1ac`: güvenli topluluk tema paketi, dosya/kod, galeri ve arama.
- `9b98cd8`: önceki revizyonda da görülen ayarlar sekme düğmesi taşması düzeltildi.
- `12cfe39`: mevcut görünümden tema paketi üretme, ayrı önizleme/onay.
- `fa8402d`: duvar kâğıdı vurgusu, okunabilir renkler, uyarlanabilir galeri.
- `7d778e5`: yerel çoklu hesap AI limit verisi; [sözleşme](AI_LIMIT_FEED.md).
- `d40abcd`: kalıcı dock durum sırası; Shift-sürükle, Shift+ok ve menü.
- `9687db4`: geçici dosya rafı; [davranış](TEMPORARY_STASH.md).

İlk iki commit için Linux 16 CTest ve Linux Qt native-preview iki test geçti; gerçek Windows/macOS donanımı doğrulanmadı. Tek eski arayüz testi eski `c37a943` ve güncel kaynakta yeniden üretildi, `9b98cd8` sonrası odaklı senaryo geçti. Sonraki birleşik testler ayrı kaydedilir.

## 27 Aralık — ikinci entegrasyon turu

Aşağıdaki dilimler yerel ana dala ayrı commit olarak alındı. Her birinin geliştirme klonundaki kontrolü ayrı; birleşik son sürümün doğrulaması henüz bitmedi.

| Alan | Eklenenler | Kalan doğrulama / kapsam |
|---|---|---|
| Görünüm | Yapısal tema kartları, yerel çubuk/halka seçimi, cam ışığı ve kontrast, kompakt gezinme | Native duvar kâğıdı kaynağı ve donanım testi |
| Dock | Uygulama/durum tarafı, ekran filtresi, sabit tray ve taşma, ekran süresi, disk alanı, masaüstü togglesı | Native tray eşitliği, ekran başına özel ada sırası |
| Oturum | Geometriye özel başlangıç önerisi, seçili KDE pencerelerini önizleyerek döşeme ve geri alma | Windows döşeme yalnız okuma önizlemesi; canlı native test |
| AI | Yerel JSON/isteğe bağlı HTTPS limit kaynağı, muhafazakâr T3 tahmini, ajan durum dosyası | Gerçek hesap kimliği ve kesin oturum rotası; generic ajan yalnız durum |
| Günlük | Pano türleri/klavye/pin, güvenli ekran yakalama ve editör, ICS tekrarları, bildirim araması, posta etkinliği, sistem ayarları araması | Posta gelen kutusu değil; OAuth, telefon ve cihaz izinleri ayrı; gerçek OS davranışı |
| Hareket | Hız seçenekleri, düşük efekt ve OS azaltılmış hareket | Fiziksel monitör, oyun sırasında ölçüm |
| Yayın | CLI tema doğrulama, platform CI tanımları, native `--try`, sade kurtarma, izinli sürüm bilgisi sorgusu, startup/RSS benchmark aracı | Gerçek Windows/macOS, imza/paketleme, lisans seçimi, beta ve yayın |

**Doğrulama kaydı:** `b24a17d` kaynak anlık görüntüsünde 62 JS, 155 başarılı arayüz senaryosu ve bir atlama, üç ek görünüm/proje/token kontrolü. `aabfe41` Linux derlemesinde 21/21 CTest. Native birleşiminde iki başarısız deneme kontrolü `305390e` ile düzeltildi, hedefli ikisi yeniden geçti. `abf90e3` itibarıyla 70 JS ve 10 hedefli arayüz senaryosu geçti. Disk, ayarlar araması, ajan durumu, posta, kompakt navigasyon ve performans aracı ayrı klonlarda doğrulandı; birleşik son derleme/regresyon **bekliyor**. Native Qt Linux önizleme sonuçları Windows veya macOS donanım testi değildir.

**Düşük yük kuralı (Alp 11:44):** Minecraft oynarken paralel derleme, performans ölçümü ve ağır UI testleri yok. Yalnızca hafif kaynak incelemesi, düzeltme ve Git işlemleri. Oyun sonrasında mevcut build ağacında tek düşük öncelikli incremental derleme (`nice -n 19 ionice -c 3 cmake --build ... --parallel 1`) ve toplu test. Kendi uygulamasını kapatma veya kurulu panelini yeniden başlatma.

## Neaty Desk — 27 Aralık, 30 sn yeni X referansı

- [X video](https://x.com/vebaban_/status/2136914043512246526), görsel kareler: 00:00 dağınık masaüstü; 00:04 "Sort my desktop…" MCP komutu; 00:07–11 Work/Apps/Projects panelleri ve ikonların yerleşimi; 00:13–16 "Add my day on the right" saat, hava, takvim, görevler, sistem ölçümü; 00:17–20 "Make it feel warmer" tema/duvar kâğıdı geçişi; 00:22–23 "Keep new PDFs in Work" kuralı; 00:28 Neaty Desk. Görsel olarak incelendi, ses hakkında iddia yok.
- [Resmî ürün sayfası](https://neatydesk.com/): kurallı ikon yerleştirme, hava/görev/Pomodoro/takvim/hatırlatma/sistem ölçümleri/ekran süresi/medya/pil/denetimler; zaman ve hava uyarlı duvar kâğıdı, katalog/kendi video; geçici raf/önizleme, çalışma alanı, şifreli kasa; yerel AI MCP/CLI ve pil/odak otomasyonu. Bu site Windows 11 (23H2+) ürününü tanıtıyor; kaynak veya görseller alınmadı, ödeme/başvuru yapılmadı.
- Prizma'da mevcut ada, dock, widget, stash, workspace, canlı duvar kâğıdı, kurallar motoru ve temalar yeniden kullanılır. Eksik asıl fark: ayrı masaüstü grup yüzeyi, yeni dosyaları güvenli referanslara ayırma ve izinli programatik düzenleme. Plan `TODO.md` P2-18–26 ve P3-11. Gerçek Desktop dosyaları programatik olarak taşınmaz; explicit plan/onay/undo gerek. Kasa ayrı denetlenmiş şifreleme tasarımı; video benzerliği güvenlik iddiası değildir.
