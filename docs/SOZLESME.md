# Prizma sözleşmesi

Projede verilen kararlar, temaların kuralları ve bugüne kadar yapılanlar. Bir karar değişecekse önce burası değişir, sonra kod. Son güncelleme: 26 Aralık 2026.

## 1. Prizma nedir

KDE Plasma (Wayland) ve Windows için üstte bir ada, altta bir bar. macOS için yalnız üst ada. Qt 6 / QML arayüz, C++ sistem katmanı.

- **Ada:** üst ortadaki çentik ve ondan açılan sayfalar.
- **Alt bar:** uygulamalar, pencereler ve göstergeler.
- **Başlat kartı:** alt bardaki Prizma simgesinden açılan kart.

Windows ve macOS’ta tek Prizma örneği çalışır. Oturum açılırken başlatma isteğe bağlıdır. Mikrofon düğmesi yalnızca varsayılan giriş aygıtı sessize almayı destekliyorsa görünür.

Windows ve macOS denetimleri desteklenen kablosuz aygıtları açıp kapatır. Ses karıştırıcısı denetlenebilir uygulamaları gösterir. Bildirim geçmişi Prizma olaylarını bellekte tutar. Sistem izni gereken işlevler yalnızca kullanıcı seçtiğinde izin ister.

Adadaki mikrofon düğmesi sessize alındığında yerinde kalır. Ses sisteminden okunan durum uygulama adlarıyla birlikte gösterilir ve ikinci tıklama beklemeden kabul edilir. Açma ve kapatma mesajları 650 ms sürer. Windows ve macOS’ta adadaki düğme desteklenen varsayılan mikrofonu sistem genelinde yönetir. Mikrofon mesajı sırasında şarkı ilerleme çubuğu gizlenir.

Linux’ta isteğe bağlı OBS eklentisi, Prizma’nın başarıyla değiştirdiği mikrofon akışını OBS içindeki aynı adlı mikrofon kaynağıyla eşler. OBS’de önceden kapatılmış bağımsız kanallar açılmaz.

Adadaki kronometre düğmesi Odak sayfasını açar. Kronometre ve geri sayım ayrı tutulur. Panelin kapanması süreyi durdurmaz.

Linux ve Windows’ta Ayarlar → Genel içindeki “Son ekranı hatırla” başlangıçta kapalıdır. Açıldığında uygulamanın son penceresinin kapandığı ekranı hatırlar. Yeniden açılan ilk pencereyi ekran hâlâ bağlıysa oraya taşır. Açık pencereler, iletişim kutuları ve ek pencereler yerinde kalır.

Windows ve macOS pil kartı güç kaynağını ve sistemin sunduğu kalan süreyi gösterir. Düşük pil uyarıları bildirim geçmişine eklenir.

G733 (046d:0ab5) alıcısında 08 00 yalnızca basış olayını bildirir. Prizma bağlantıda ve basıştan sonra HIDIOCGINPUT ile 08 raporunu okur. 08 10 açık, 08 11 kapalı anlamına gelir. Okuma başarısızsa durum tersine çevrilmez. USB okuma izni gerekir.

Varsayılan mikrofonun sistem veya kulaklık üzerinden değişen sessiz durumu adada 650 ms gösterilir. Durum üst satırda, mikrofonu kullanan uygulamalar alt satırda görünür. Sağdaki uygulama denetimleri kullanılabilir kalır. G733 kapalıyken simge bildirimden sonra da çizgili kalır. İlk okuma ve aygıt değişikliği mesaj üretmez.

Ses çıkışının seviyesi veya sessiz durumu değiştiğinde ada simge, seviye çubuğu ve yüzde gösterir. İlk okuma bildirim oluşturmaz.

### Ekran denetimleri

Windows’ta dahili ekranlar için WMI, harici monitörler için DDC/CI kullanılır. macOS’ta desteklenen ekranlarda DisplayServices, Apple Silicon’da uyumlu harici monitörlerde m1ddc kullanılır. Donanım parlaklığı ve yazılımsal karartma ayrı seçimlerdir. Karartma ekranın arka ışığını değiştirmez. Bir aygıt yazmayı reddederse kullanıcıya bildirilir ve değer yeniden okunur.

Windows ve macOS’ta Prizma’nın sıcak renk filtresi tüm ekranlarda çalışır. Sistem renk ayarını değiştirmez ve çıkışta kapanır. Uyanık modu ekranın boşta kapanmasını geçici olarak engeller.

Alt bar otomatik gizlendiğinde masaüstünde de kapalı kalır. Fare alt kenara gelince görünür, ayrılınca geri çekilir. İstenirse yalnızca pencerelerle çakıştığında gizlenir. Linux’ta fare ayrıldıktan sonra 900 ms bekler. Bu sürede fare geri dönerse kapanmaz.

- Ada ve alt bardaki parlaklık ayarı aynı ekran listesini kullanır. Birden çok ekran varsa “Tüm ekranlar” denetlenen ekranların ortalamasını gösterir. Kaydırınca her ekrana seçilen yüzde uygulanır. Tek ekran seçilirse diğerlerinin parlaklığı değişmez.
- Sürükleme sırasında arayüz donanım yanıtını beklemez. Linux’ta sürgü parmağı veya fareyi anında takip eder. Parlaklık komutu sürükleme bittiğinde her hedefe bir kez gönderilir. Tekerlek hareketleri birleştirilir.
- KDE’de gece ışığı doğrudan KWin üzerinden açılır. Prizma’da açılıp kapatıldığında önceki zamanlama modu geri yüklenir.

## 2. Tema sözleşmesi

### Tek liste

Tema ile tasarım ayrı şeyler değildir. Hepsi `ui/Themes.js` içindedir, Ayarlar → Görünüm'de tek listede durur.

| Tema | Zemin | Kartlar | Sekme | Köşe (dış/iç) | Alt barın rengi | Hareket |
|---|---|---|---|---|---|---|
| **Klasik** | saf siyah | gri, dolu | nokta | parçanın kendi köşesi | siyah | normal |
| **Buzlu cam** | koyu lacivert, %30 geçirgen | geçirgen, ince parlak kenar | beyaz dolgu | 22 / 14 | bulanık cam | biraz yavaş |
| **Vitray** | koyu mor | sayfaya ve karta göre renkli | sarı dolgu | 12 / 6 | renkli kutular | normal |
| **Tayf** | siyah | yok, ince çizgi | yazı | 6 / 3 | üst kenarında renk tayfı | biraz hızlı |
| **Kesme** | gece mavisi | köşesi kesik | açık dolgu | düz, kesik | gece mavisi | hızlı |
| **Neon** | koyu mor | kenarı ışıklı | camgöbeği dolgu | 16 / 10 | ışıklı kenar | biraz hızlı |
| **Akşam** | kahve | açık kahve | kehribar dolgu | 24 / 16 | kahve | yavaş |
| **Sade** | koyu gri | gri, dolu | nokta | 8 / 5 | koyu gri | çok hızlı |
| **Mor Ufuk** | erik | mor cam | dolgu | 24 / 16 | erik | akıcı |
| **Kutup** | lacivert | buz mavisi cam | nokta | 18 / 11 | lacivert | hızlı |
| **Köz** | grafit | sıcak gri | dolgu | 16 / 9 | grafit | normal |
| **Nane** | petrol | koyu yeşil | yazı | 11 / 7 | petrol | hızlı |
| **Hale** | antrasit | grafit, kehribar halkalar | yazı | 20 / 12 | grafit | hızlı |
| **Monokrom** | siyaha yakın | ince çizgi, yüksek kontrast | dolgu | 12 / 6 | siyah | hızlı |
| **Aurora** | koyu petrol | düşük ışımalı cam, halkalar | nokta | 28 / 16 | petrol cam | sakin |
| **Kâğıt** | sıcak fildişi | mat kâğıt, bakır | yazı | 13 / 7 | açık mat | akıcı |
| **Piksel** | koyu yeşil | mat, keskin kenarlı, retro yeşil vurgu | dolgu | 4 / 2 | opak koyu yeşil | hızlı |
| **Akışkan cam** | koyu grafit | saydam, çift kenar ve yumuşak ışık çizgisi | buz mavisi dolgu | 26 / 15 | cam malzeme | akıcı |

**Varsayılan Klasik değişmez.** Piksel, yalnız açık tema seçimiyle kullanılan piksel esintili bir renk ve biçim presetidir; özgün sprite, özel piksel fontu veya yeni çizim sistemi içermez. Kullanıcının yazı tipi, erişilebilirlik, hareket azaltma ve dock biçimi tercihleri korunur.

Akışkan cam, doğrulanmış KDE blur yolu olduğunda arka planı geçirir; bulanıklık isteği karşılanmasa dahi kontrast için opaklık sınırlandırılır. Diğer masaüstlerinde, düşük efekt/hareket modlarında opak yüzeye döner. Işık kenarları ve katmanlar statik QML çizimleridir; gerçek optik kırılma veya GPU özel efekti iddia edilmez. Düzen profillerini değiştirmez.

### Bir tema neyi belirler

Hepsini belirlemek zorundadır, eksik bırakamaz:

1. Zemin, kart ve düğme renkleri
2. Vurgu rengi ve üç yazı tonu (`quiet`, `soft`, `faint`)
3. Kart biçimi (`solid`, `glass`, `pane`, `line`, `cut`, `neon`) ve kenarı
4. Sekme biçimi (`dot`, `fill`, `words`)
5. Dış ve iç köşe
6. Cam: geçirgenlik, bulanıklık, gölge, ışıma, kenar
7. Alt barın yalnız rengi ve camı (`dockOpacity`)
8. Başlat kartının renkleri, animasyon hızı, büyük rakamların kalınlığı
9. Ada sekmelerinin ikon stili (ayarlardan kapatılabilir)
10. Alt+Tab penceresinin renkleri ve köşeleri (`Look.switcher`)
11. Seviye göstergesi (`levels`: `bar` veya `ring`); halka aynı klavye ve fare denetimini kullanır.

### Bir tema neye dokunamaz

**Alt barın biçimi:** boyut, köşe, ikon aralığı, alt boşluk, büyüme, ayırıcı çizgiler, yer, ikon boyutu ve ikon stili. Bunlar Ayarlar → Alt bar'dan ayarlanır ve tema değişince aynen kalır. Zemin doluluğu da öyle: temanın değeri ancak kullanıcı kendi değerini seçmediyse geçerlidir.

Ayrıca yazı tipi ve boyutu, sekme sırası, gizlenenler, saat biçimi, sayfa boyutu, kısayollar, kayıt ayarları. Bunlar kullanıcınındır.

### Kim kazanır

**Kullanıcının değişikliği → tema → olağan değer.** Vurgu için ayrıca yerel, isteğe bağlı “Duvar kâğıdını izle” tercihi vardır: açık olduğunda ve özel vurgu yoksa renk ana ekranın mevcut KDE duvar kâğıdı paletinden türetilir. Tema kartları ve zemin korunur; renk normal kart/zemine karşı en az 3:1 olacak şekilde ayarlanır, dolgu üzerindeki yazı için okunabilir siyah/beyaz renk seçilir. Palet okunamazsa (henüz Windows/macOS portları dâhil) tema kendi rengini kullanır. Bu seçim tema paylaşımına veya topluluk eklentilerine dâhil edilmez.

- Tema seçilince temaya ait değişiklikler (`Themes.owned`) sıfırlanır, kalanı durur.
- "Önceki görünüme dön" her şeyi geri getirir, ada ikonları dahil.
- Takılı temaya yeniden tıklamak, üstüne yapılan değişiklikleri siler.
- Kullanıcının kaydettiği tema, bir temanın üstüne yapılmış değişikliklerdir (`base`, `look`, `values`, `icons`).

### Kurallar

- **Temalar gerçekten farklı olmalı.** İki tema sekiz özelliğin en az beşinde ayrılır.
- **Yazı her temada okunur.** Ana yazı karta göre en az 7:1, ikincil yazı 4:1. Buzlu camda en kötü durum olan beyaz pencere üstünde ana yazı 4:1, ikincil 3:1.
- **Alt barın ölçüsü temaya bağlanmaz.** `BottomDock.qml` içinde barın kendisi `Look.corner()` ya da `Look.outer()` kullanmaz; menüleri kullanır.
- **Sayfalar tema adı sormaz.** Renk, köşe ve süre `ui/Look.qml` üzerinden gelir: `Look.card`, `Look.quiet`, `Look.corner()`, `Look.round()`, `Look.outer()`, `Look.heavy`, `Look.time()`.
- **Masaüstünde duran yüzey** `Look.outer()`, içindeki parça `Look.corner()` kullanır. Köşe hiçbir durumda değişmez.
- **Bulanıklık yoksa cam da yok.** "Hafif görünüm" açıkken ya da bulanıklık kapalıyken buzlu cam neredeyse opak olur.
- Durum renkleri (kırmızı hata, yeşil pil, müzik kapağı) temaya uymaz, anlamını korur.

Bunların çoğunu `tests/themes.test.js` denetler: eksik alan, okunmayan yazı, birbirine benzeyen tema ya da sayfaya elle yazılmış ana griler testi düşürür.

### Yeni tema eklemek

1. `ui/Themes.js` içindeki bir temayı kopyala, `id` ve bütün alanları değiştir.
2. Adını ve açıklamasını `ui/Language.js` içine İngilizcesiyle ekle.
3. Yukarıdaki tabloya satır ekle.
4. `node --test tests/themes.test.js` çalıştır, sonra bütün sayfalara gözle bak.

## 3. Verilen kararlar

| Karar | Neden |
|---|---|
| Kendine özgü görünüm | İlk görünüm Oriel'e çok yakındı. İlham kaynakları README'de yazılı |
| Açık kaynak ve bağış, satış yok | Daha çok kişiye ulaşmak |
| Destek hatırlatması günde en çok bir kez, kapatılabilir | Rahatsız etmemek |
| Linux ve Windows’ta ada ve alt bar, macOS’ta yalnız ada | Arayüz ortak, işletim sistemi bağlantıları ayrı |
| Alt bar çalışma alanını daraltmaz | Büyütülen pencere barın arkasına uzanır. Otomatik gizleme ayrı bir tercihtir |
| Metin alanlarının düzenleme menüsü temayı izler | Seçim ve komutlar panelin diğer menüleriyle tutarlı kalır |
| Kullanıcı verisi bilgisayarda kalır | Yalnız çeviri, hava, kur, şarkı sözü gibi istenen işler ağa çıkar |
| Parola gerektiren iş sistemin kendi penceresiyle sorulur | Prizma parola görmez, saklamaz |
| Silme öncesi ne gideceği gösterilir | Yalnız listelenen silinir |
| Tema alt barın biçimine karışmaz | Barı herkes kendine göre kurar, tema denerken bozulmamalı |
| Ölçülemeyen değer gösterilmez | Tahmini sayı yanıltır |
| Başkasının işi kaynak gösterilerek kullanılır | Lisansına uyulur |

## 4. Bugüne kadar yapılanlar

Ayrıntılar [FEATURES.md](../FEATURES.md) içinde.

- **Ada:** müzik ve sözler, bugün, notlar, takvim ve hatırlatıcı, pano geçmişi, dosya rafı, bildirimler, hızlı ayarlar, sistem ve sıcaklıklar, telefon, görüşme.
- **Alt bar:** sabitleme, klasörler, pencere önizleme, göstergeler, tepsi, kendiliğinden gizlenme, başlat kartı.
- **Arama:** uygulama, dosya, pencere, hesap, kur; uygulama kaldırma ve gizleme.
- **Yakalama:** görüntü ve düzenleyici, video, GIF, son saniyeler, yazı okuma, karekod, renk seçici.
- **Yapay zekâ oturumları:** Claude, Codex ve Gemini durumu, izin istekleri, limitler.
- **Pencereler:** Alt+Tab, yerleşim kutuları, çalışma profilleri, proje sayfası.
- **Diğer:** konuşarak yazma, çeviri, emoji, oyun modu, süre sınırları, disk temizliği, güncellemeler, canlı duvar kâğıtları, ikon paketleri.
- **Görünüm:** 14 tema, kullanıcının kendi temaları, Türkçe ve İngilizce.

## 5. Temaların henüz ulaşmadığı yerler

- Alt+Tab temaya uyar ama Buzlu cam'da bulanık değildir. Onu KWin çizer, oraya yalnız renk ve ölçü gönderiyoruz.
- Sağ tık menüleri ve ipuçları temanın rengini alır ama bulanık değildir.
- Hava durumu kartı kendi gökyüzü renklerini kullanır.
- Canlı duvar kâğıtları ve kilit ekranı temaya bağlı değildir.

## 6. Bekleyen kararlar

- Lisans (öneri: GPL-3.0). Seçilene kadar proje hukuken açık kaynak sayılmaz.
- Bağış adresi. Gelince `ui/Main.qml` içindeki `donateUrl` doldurulur.
- Notion bağlantısı.

Linux'ta öndeki oyun pencere modunda da Prizma kısayollarını serbest bırakır. Tam ekran çıkışları ayrı izlenir. KWin pencere ekleme ve kaldırma olayları görev çubuğu listesini yeniler.

Windows ve macOS G733 (046d:0ab5) alıcısını HIDAPI üzerinden paylaşımlı açar. İlk okuma sessizdir. Yalnız doğrulanmış durum değişimi bildirilir. Alıcı ayrıldığında donanım göstergesi temizlenir. Sistem mikrofonunun sessiz ayarı değiştirilmez.

## Ada düzeni ve hızlı komutlar

Alt barın iki adaya ayrılması tema değişiminden bağımsız bir tercihtir. Durum alanı gizliyken boş ada bırakılmaz. İki adanın arasını bulanıklaştırmamak için bu düzende tek parça arka plan bulanıklığı kapatılır.

Başlat aramasında `tema` ve `theme` hazır ve kişisel temaları filtreler. `gh` ve `yt` sorguları sadece kullanıcı sonucu etkinleştirince varsayılan tarayıcıda açılır. Sunum modunda bu komutlar sunulmaz. Pencereler görünümünde Alt+1…9 filtrelenmiş sıraya göre çalışır. Delete yalnız kartlar odaktayken bir kez kapatma isteği gönderir.

| Tema | Zemin | Kartlar | Sekme | Köşe (dış/iç) | Alt barın rengi | Hareket |
| --- | --- | --- | --- | --- | --- | --- |
| **İnci** | açık leylak | açık cam | dolgu | 19 / 10 | beyaz cam | akıcı |
| **Gece** | gece moru | koyu cam | dolgu | 21 / 10 | mor cam | akıcı |

Ana sayfa medya, odak süresi, son kopyalar, görevler, bildirimler ve takvim için ortak bir görünüm sunar. Sunumda erişilemez. Takvim hızlı girişinde çözümlenen tarih ve saat kaydetmeden önce gösterilir.

Üst kenar seçildiğinde dock çentik için 48 birim boşluk bırakır ve menüleri aşağı açar. Ada düzeninde yer olduğunda saat ayrı bir yüzeydedir. Orta tıklama yeni pencere ister veya kullanıcı seçmişse o simgenin grubuna kapatma isteği yollar.

Tema paylaşımı Prizma/1 koduyla yalnızca görünüm değerlerini taşır. Bildirimlerin ada üzerinde gösterilmesi varsayılan olarak kapalıdır. Doğrulama kodu bildirimlerinde kodu kopyalamak için kullanıcının tıklaması gerekir.

Steam araması yalnız yerel manifestlerden doğrulanmış sayısal oyun kimliklerini kullanır. Önizlemeden sürüklenen pencere kullanılabilir ekran alanında tutulur. GitHub etkinliği isteğe bağlıdır ve yalnızca herkese açık kayıtları okur. Posta görünümü sistem bildirimlerini filtreler, bir posta hesabı açmaz.

### Bozuk yerel görünüm ayarları

Ortak görünüm override kaydı (`custom`) okunurken 128 KiB üst sınır, yalnız `Look.usual` tanımlı kendi alanları, tür ve uzunluk denetimi, sayısal sınırlar, renk ve enum doğrulaması uygulanır. Bilinmeyen veya yanlış türde alanlar görünümü değiştirmez. Eski `tayf`, `vitray`, `kesme` tasarım tanımları migrasyon için korunur. Ham QSettings verisi yalnız okumayla yeniden yazılmaz; kullanıcının açık ayar değişikliği güvenli değerleri kaydeder.
