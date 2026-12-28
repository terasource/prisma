# Prizma geliştirme kaydı

Kurulumsuz önizleme ve test komutları için [başlangıç kılavuzu](README.md).

Bu tablo 30 maddelik kapsamı takip eder. **Kodda**: uygulandı, fakat gerçek KDE/Wayland oturumu doğrulaması ayrıca gerekir. **Kısmi**: çalışan bir parça var, kalan kapsam yazılı. **Açık**: henüz tamamlanmadı.

| # | Özellik | Durum | Kapsam / kalan |
|---|---|---|---|
| 1 | Devam et | Kodda | Son dosya, son açık görev ve isteğe bağlı canlı sekme kontrolü. Yalnızca tek ve açıkça bağlı profilin URL’leri eşleşir; ilgisiz, gizli ve belirsiz sekmeler gösterilmez. |
| 2 | Profil değişimini geri al | Kodda | Oturum içinde önceki canlı pencerelerin geometrisini geri getirir; yeni açılan pencereleri kapatmaz. |
| 3 | Açmadan önce önizle | Kodda | Profil menüsünde ayrı, değişiklik yapmayan KWin önizlemesi. |
| 4 | Seçerek geri yükle | Kodda | Tarayıcı önizlemesinden yalnız işaretlenen sekmeler açılır; pencere düzeni uygulanmaz. |
| 5 | Proje modları | Kodda | Bir projeye birden fazla adlandırılmış mod, profil ve ekran başına widget yerleşimi. |
| 6 | Tek ekrana uyarla | Kodda | İsteğe bağlı otomatik kural yalnızca açık ve kesin eşleşen pencereleri mevcut sanal masaüstlerine yerleştirir; yeterli masaüstü yoksa dokunmaz. |
| 7 | Proje rafı | Kodda | Proje yollarına göre ayrılan dosyalar, linkler, kısa notlar, yalnızca kopyalanabilen komutlar. |
| 8 | Profil geçmişi | Kodda | Son sekiz değişiklik, tarih ve yeniden uygulama. |
| 9 | Pencere arama | Kodda | Birden çok terim, alan filtreleri, tırnaklar ve klavye seçimi. |
| 10 | Bağlamsal sabitlemeler | Kodda | Sağ tıkla projeye özel ek sabitleme, genel sabitlemeler korunur. |
| 11 | Dock taşması | Kodda | Aktif pencere ve sabitlenenler öncelikli; geri kalanlar taşma menüsünde. |
| 12 | Hızlı taşıma | Kodda | Sağ tık / Shift+F10 ile monitör, sanal masaüstü ve ekran yarısı. |
| 13 | Tam ekranda gizle | Kodda | İsteğe bağlı her ekranda ayrı dock; yalnızca tam ekran pencerenin bulunduğu ekranın dock’u ve rezerve alanı gizlenir. Canlı Wayland doğrulaması gerekli. |
| 14 | Geçici pencere grubu | Kodda | Görünür masaüstlerindeki seçilmiş en fazla sekiz pencereyi topluca öne alır. |
| 15 | Görünüm deneme alanı | Kodda | Yan yana köşe, şeffaflık, gölge ve kenar denemesi; cam bulanıklığı ve widget boşluğu da ayrı ayar. Bulanıklık örneği KWin çıktısının canlı önizlemesi değildir. |
| 16 | Dikkat isteyen işler | Kodda | AI, yerel derleme/test ve OBS durumlarını Bugün kartında toplar. Tamamlanan AI işleri varsayılan olarak masaüstü bildirimi çıkarmaz. |
| 17 | Kaynağa dön | Kodda | AI durumundan mevcut oturum yönlendirmesi kullanılır; gerçek sağlayıcıyla duman testi gerekli. |
| 18 | Proje bazlı token özeti | Kodda | Yerel Codex/Claude kullanımı çalışma dizini ve oturuma göre; eşleşmeyenler ayrı. |
| 19 | Derleme/test kartı | Kodda | Son derleme ve son test ayrı kartlar, süreler ve günlüklerle gösterilir. |
| 20 | Sessiz odak | Kodda | Sayaç başlatıldığı projeyi gösterir; seçilen AI olayları dışında AI bildirimleri bastırılabilir. |
| 21 | Pano özel modu | Kodda | Geçmiş toplamayı durdurur, Prizma geçmişini temizler, süre sınırı sunar. Sistem panosunu silmez. |
| 22 | Sunum modu | Kodda | Prizma’da hassas görünümleri kapatır ve seçili isteğe bağlı panel widget’larını bırakır. Prizma dışındaki uygulamaları gizlemez. |
| 23 | Komut paleti | Kodda | Pencere, profil, odak ve ses komutları. |
| 24 | Entegrasyon teşhisi | Kodda | KWin ve OBS bağlantı durumu, tarayıcı manifesti ve yerel dinleyici, Kate D-Bus eklenti kontrolü. Yerel dinleyicinin varlığı tarayıcının yanıt verdiğini kanıtlamaz. |
| 25 | Geri yükleme raporu | Kodda | Pencere bazlı sonuçlar; yerleştirilemeyen ve kimliği kesin olan canlı pencereyi tek başına tekrar dener. |
| 26 | Hafif mod ve ölçüm | Kodda | Hafif görünüm ve isteğe bağlı işlemci/kare aralığı günlüğü; gerçek KDE karşılaştırma sonuçları kaydedilmedi. |
| 27 | Güvenli açılış | Kodda | Tamamlanmamış başlangıçtan sonra sade moda geçer; `--normal-mode` normal görünümü yeniden dener. |
| 28 | Kurallar | Kodda | Ayrı kural modülü; ikinci ekran takıldığında bağlı profili önerir, tek ekrana dönüldüğünde isteğe bağlı uyarlama yapar. Genel kural düzenleyicisi yok. |
| 29 | Modüler widget arayüzü | Kodda | Sayaç, AI adası ve kenar widget’ları ortak yüzeyi; kenar widget’ları ortak yerleşim sözleşmesini kullanır. Harici eklenti yüklenmez. |
| 30 | Profil dışa aktarma | Kodda | Geometri, uygulama kimliği ve izin verilen sayısal görünüm ayarları aktarılır; başlık, dosya yolu, site yok. |

## Deneme

Dock penceresi dışına açılan taşma ve sağ tık menüleri için Qt 6.8+ gerekir.

- Güncel değişiklikleri ayrı bir dizinde derle: `cmake -S . -B /tmp/prizma-build -G Ninja` ve `cmake --build /tmp/prizma-build`.
- Otomatik testler: `ctest --test-dir /tmp/prizma-build --output-on-failure` ve `node --test tests/*.test.js`.
- Test sonucunu karta düşürmek için: `python3 integration/prizma_build_status.py test -- ctest --test-dir /tmp/prizma-build`.
- Kurtarma: normal Prizma sürecini kapattıktan sonra `prizma-preview --safe-mode` ile başlat. Başlangıç ilk 15 saniye içinde tamamlanamazsa sonraki yerel açılışta sade mod kullanılır; `--normal-mode` ile normal açılış yeniden denenir. Bu geçici bayrak kayıtlı görünüm tercihlerini değiştirmez.
- Performans: `prizma-preview --perf-log` beş saniyede bir işlem CPU yüzdesini ve panel kare aralığını yazar. Normal ve hafif görünümü aynı ekran/yenileme hızında, önce 30 saniye boşta, sonra 30 saniye aynı hover dizisiyle kıyasla. Kare aralığı GPU çizim süresi değildir ve panel boşta kare üretmeyebilir.


## Canlı KDE/Wayland doğrulaması

Otomatik testler gerçek oturumda monitör takıp çıkarmaz veya tarayıcı sekmesi açmaz. Paket kurmadan önce sırayla kontrol et:

1. Aynı projeye iki mod bağla; pencereleri düzenle, profil değiştir ve geri al. Sonra her modun widget yerleşiminin ayrı kaldığını kontrol et.
2. İki monitörde bir düzen kaydet; elde yeterli sanal masaüstü varken uyarlamayı açıp dış ekranı çıkar. Yeni uygulama açılmamalı. Sonra dış ekranı yeniden tak; öneri çıkmalı, düzen kendiliğinden uygulanmamalı.
3. Bir ekranda tam ekran pencere aç/kapat; dock ve rezerve edilen ekran boşluğu birlikte kaybolup dönmeli. Taşıma ve gruplamayı gerçek pencerelerde dene.
4. Tarayıcılı projeyi profile bağla ve Bugün kartında sekmeleri isteğe bağlı kontrol et. Sonra Sunum moduna gir; kartın, pencere başlıklarının ve pano önizlemelerinin kaybolduğunu doğrula.
5. Odak sırasında onay ve tamamlanma tercihlerini ayrı ayrı değiştir; bildirim geçmişinin tutulduğunu kontrol et.

## Bu sürümde doğrulananlar

- Derleme başarılı. 8 CTest, 22 JavaScript, 32 QML arayüz ve 5 tarayıcı köprüsü / prompt kancası testi geçti.
- Sekiz normal panel ve bir güvenli mod ekran görüntüsü üretildi; performans örneği terminale yazıldı.
- Ayrı KWin/Wayland oturumunda iki sanal çıkışta iki dock açıldı. Bir çıkıştaki tam ekran deneme penceresi yalnızca o çıkışın dock’unu ve ayrılan alanını gizledi; pencere kapanınca aynı çıkışın dock’u geri geldi.
- Prizma kullanıcının çalışan oturumuna kurulmadı ve mevcut oturumu yeniden başlatılmadı. Fiziksel monitör çıkarma ve gerçek tarayıcı/Kate/OBS ile uçtan uca doğrulama bu kontrollerin dışında.

## İkinci tur: sertleştirme ve tekrar edilebilir testler

- **#1 / #24:** İsteğe bağlı sekme kontrolü her tarayıcının yanıtını ayrı gösterir, sonucu 60 saniye sonra geçersiz sayar ve eksik sonuçtan Tanı ekranına geçiş verir. Açık adres ve pencere başlığı kullanıcı arayüzüne yazılmaz. Canlı tarayıcıya dokunmadan sahte yerel soketle test edilir.
- **#7 / #21 / #22:** Proje rafı veri biçimi doğrulanır; tıklanabilen linkler kimlik bilgisi içermeyen HTTP(S) ile sınırlıdır, komutlar yalnızca kopyalanır. Süresi dolmuş pano girdileri zamanlayıcı gecikse bile gizlenir. Sunum sırasında raf ve pano arayüzüyle birlikte hassas işlemler de engellenir.
- **#11 / #13:** Taşma menüsü klavyeyle açılır ve erişilebilir adlar taşır. `tests/kwin_dock_smoke.py` ayrı iki çıkışlı KWin’de yalnızca hedef dock’un ayrılan alanını bırakıp kapanış sonrası geri aldığını sınar.
- **#16 / #18 / #20:** Bildirim politikası geçmişi önce kaydeder; sessiz odak ve kartta toplama olayları silmez. Aşırı uzun AI günlük satırları parçalanarak yanlış kayıt olarak işlenmez.
- **#25:** Rapor, bulunamayan veya ekranı eksik pencere için yazma yapmadan yeniden önizleme sunar. Tek pencere denemesinde kesin kimlik koşulu korunur.
- **#27:** `tests/kwin_recovery_smoke.py` kesilmiş başlangıç, otomatik güvenli mod ve sağlıklı normal yeniden başlatmanın işaretçiyi silmesini ayrı KWin oturumunda sınar.
- **#28:** Görünüm altında **Ekran kuralları** sayfası var. Yeni ekran için belirli bir profil seçilebilir; seçili profil silinirse rastgele profile düşmez. Öneriye tıklamak önizlemeyi açar, düzeni uygulamaz.
- **#30:** JSON içe aktarımı şema doğrulaması, salt okunur önizleme ve ayrı kaydetme adımı kullanır. Kayıt mevcut profili değiştirmez ve uygulama başlatmaz. İçe aktarılan görünüm sadece önce **Dene**, ardından **Uygula** ile kalıcı olur.
- **Arayüz:** Yeni proje, pano, odak, tanı ve profil ekranlarındaki İngilizce metinler tamamlandı; yeni etiketler için regresyon testi var.
- **Doğrulama:** `bash scripts/verify-local.sh [build-directory]` derleme, test, görüntü ve geçici paket hazırlığını çalıştırır. `PRIZMA_VERIFY_KWIN=1` eklenince yalıtılmış dock, başlangıç kurtarma ve native profil testleri de çalışır. Native profil testi iki sanal ekranda taşıma, salt okunur önizleme, uygulama ve geri alma adımlarını doğrular.

## Üçüncü tur: farklı ekranlar ve proje sınırları

- **#6 / #30:** Taşınabilir bir profildeki kayıtlı monitörleri canlı çıkışlarla elle eşleştirme eklendi. Önce önizlenir; onaydan sonra yalnızca önizlemede eşleşmiş, hâlâ açık pencereler taşınır. Uygulama başlatılmaz ve tarayıcı oturumu açılmaz. Hedef monitör değişmişse önceki plan geçersizdir.
- **#5:** Aynı ekrandaki Kodla ve Debug modlarının widget yerleşimlerini ayrı tuttuğu klavye üzerinden test edildi.
- **#19:** Derleme ve test sonuçları proje dizinine göre ayrılır; aynı isimde iki ayrı projenin sonuçları karışmaz. Proje açıkken başka bir projenin genel sonucuna düşülmez. Git projesinde kök otomatik bulunur; Git olmayan projede alt dizinden çalıştırırken `prizma-build-status --project-root /proje/dizini test -- …` kullan.
- **#16 / #24:** OBS paneli kimlik doğrulama hatasını, desteklenmeyen sürümü, zaman aşımını ve bağlantının kapanmasını ayırır. Çıkış durumu bilinmeden ve istek beklerken kayıt/yayın düğmeleri tekrar komut göndermez. Testler sahte yerel sunucu kullanır; gerçek OBS’ye bağlanmaz.
- **Paket:** Doğrulama betiği uygulama, tarayıcı köprüsü, prompt kancası ve panel eklentisini yalnızca geçici bir dizine kurup dosyalarını kontrol eder.

### Sonraki çalışma sırası

1. İçe aktarılan farklı ekran düzeninde ölçek/konum farkları ve uyarlamanın sürmesi için ek sınır durumları. Yerel sanal KWin smoke komutunu kullan; bekleyen bir test işi varsa yeniden başlatmadan önce sonucunu kontrol et.
2. Farklı gerçek tarayıcı sürümleri, özgün OBS kurulumu ve fiziksel monitör tak/çıkar hâlâ gerçek kullanıcı oturumunda doğrulanmadı. Gece boyunca sahte yerel sağlayıcıları ve sanal KWin’i kullan; gerçek oturumu, kişisel tarayıcı verisini veya yayın ayarlarını değiştirme.
3. İstenirse bir sonraki bağımsız kullanılabilirlik dilimi: sekme ve build durumu için klavye/erişilebilir ad testleri ya da ekran bazında geniş–dar düzen davranışı. Özellik sayısını artırmak yerine mevcut 30 akışın hatalarını ve eksik doğrulamalarını kapat.

### Son doğrulama (15 Aralık, 01:22 Türkiye saati)

`PRIZMA_VERIFY_KWIN=1 bash scripts/verify-local.sh` paketi tamamlandı: 11 CTest, 25 JavaScript, 35 arayüz ve 6 Python testi geçti; geçici paket dosyaları kontrol edildi. Üç yalıtılmış KWin senaryosu geçti: ekran başına dock, yarıda kesilen açılışın kurtarılması ve native pencere düzeni. Native düzen testi, iki sanal ekrandan biri gerçekten kapatıldıktan sonra aynı iki pencerenin yeni pencere açılmadan kalan ekranda ayrı sanal masaüstlerine yerleştiğini de doğruladı. Gerçek kullanıcı oturumu ve fiziksel monitörler değiştirilmedi.

## Dördüncü tur: kesirli ölçek ve kapatılan ekran

- **#3 / #30:** Monitör eşleştirme önizlemesi artık hedef ekranın kimliğini, konumunu, boyutunu, ölçeğini ve eşleşen pencerenin kullanılabilir alanını doğrular. Bunlar onaydan önce değişirse eski plan uygulanmaz, yanıltıcı rapor temizlenir ve yeniden önizleme istenir.
- **#6 / #25:** Farklı ölçekli iki sanal ekranla yapılan test, ikinci masaüstüne alınan pencerenin yeni boyutu alamadığını ortaya çıkardı. Önce yeni boyut gönderilir, sonra pencere masaüstüne taşınır. Kalan ekran %125 ölçeğe ayarlıyken iki pencerenin kimliği, boyutu ve farklı masaüstleri doğrulandı.
- **#30:** Kesirli Wayland koordinatları yüzünden JSON dışa aktarımı artık reddedilmez; geometriler taşınabilir dosyada en yakın mantıksal piksele yuvarlanır. Yerel profil ve içe aktarmadaki katı doğrulama değişmez.
- **Sıradaki dilim:** Bugün kartında sekme kontrolü ve derleme/test sonucunun dar panelde, klavye ve erişilebilir adlarla kullanımı. Gerçek tarayıcı ve fiziksel monitör testi hâlâ yapılmadı.
- **Doğrulama (15 Aralık, 02:08 Türkiye saati):** `PRIZMA_VERIFY_KWIN=1 bash scripts/verify-local.sh` başarıyla tamamlandı. 11 CTest, 26 JavaScript, 35 arayüz ve 6 Python testi ile üç yalıtılmış KWin senaryosu geçti. Yalnızca geçici paket dizinine kurulum yapıldı.

## Beşinci tur: Bugün kartı, dar panel ve klavye

- **#1 / #24:** Sekme kontrolü klavye odağını kaybetmez; kontrol sürerken ikinci istek gönderilmez. Kısmi sonuçta Tab ile Tarayıcı tanısına, Enter ile Tanı ekranına geçilir. Dar panelde düğmeler alt alta gelir ve odaklanan eylem görünür alana kayar. Ekran okuyucusu kontrol durumunu ve sonucu düğme açıklamasından okuyabilir.
- **#16 / #19:** Test ve derleme kartı sonuçla birlikte çıkış kodunu erişilebilir açıklamasında bildirir ve Enter ile logu açar. Log açılamazsa Bugün içinde görünür uyarı verir; başarılı denemede uyarı kalkar.
- **Doğrulama (15 Aralık, 02:58 Türkiye saati):** 312 piksel genişliğinde ekran görüntüsü incelendi. Üç yeni arayüz testi dar yerleşimi, gerçek klavye olaylarını, erişilebilir metni, log hatasını ve eski proje sonucunun temizlenmesini sınar. Tam pakette 11 CTest, 26 JavaScript, 38 arayüz, 6 Python ve üç yalıtılmış KWin senaryosu geçti.
- **Sıradaki dilim:** Tarayıcı uzantısının yerel köprü üzerinden eski/eksik/yanıt vermeyen sağlayıcılarla davranışını tamamen sahte verilerle uçtan uca sınamak. Canlı tarayıcı, gerçek OBS ve fiziksel ekranları değiştirme.

## Altıncı tur: tarayıcı uzantısı ve yerel köprü

- **#1 / #24:** Uzantı, geçerli HTTP(S) sekmelerini yerel köprüye göndermeden önce ayırır. Gizli pencereler, yerel dosyalar, tarayıcı ayarları ve kimlik bilgisi içeren URL’ler aktarılmaz. Yeni adres yüklenirken eski sayfanın başlığı yeni adrese eklenmez.
- **Doğrulama:** İki entegrasyon testi gerçek uzantı kodunu ve gerçek yerel köprü sürecini, sentetik Chrome/Firefox API’leriyle birlikte çalıştırır. Açıkça istek gelmeden sekme okunmadığını, yanıt gelmezse işlemin sınırlandırıldığını, geç yanıtın bir sonraki isteğe karışmadığını ve hata sonrasında yeni sonucun alınabildiğini doğrular.
- **Doğrulama (15 Aralık, 04:15 Türkiye saati):** 11 CTest, 28 JavaScript, 38 arayüz, 6 Python ve üç yalıtılmış KWin senaryosu geçti. Geçici paketteki iki uzantı kopyası güncel kaynakla aynı. Gerçek tarayıcı profili ve kurulu uzantı değiştirilmedi.
- **Sıradaki dilim:** Normal ve hafif görünüm için aynı yalıtılmış senaryoda tekrar edilebilir performans ölçümünü iyileştir. Boşta ve standart gezdirme koşullarını ayır; kare yoksa bunu gecikme ölçümü gibi sunma.

## Yedinci tur: tekrar edilebilir performans ölçümü

- **#26:** `python3 scripts/compare-panel-performance.py /ayrı/derleme/prizma-preview` normal ve hafif görünümü aynı yazılımsal Qt ortamında ölçer. Her çalışmada 1,25 saniye ısınmadan sonra 5 saniye boşta ve 5 saniye sabit imleç hareketi uygulanır. Sadece test penceresindeki gerçek QML düğmesine olay gönderilir; masaüstü imleci hareket etmez.
- **#26:** `--perf-log` kareler arası örnek sayısını da bildirir. Hiç kare yoksa ya da art arda iki kare ölçülmediyse aralık için `n/a` yazılır; karşılaştırmanın JSON çıktısında değer `null` olur. Süre GPU çizim süresi veya masaüstü gecikmesi değildir.
- **Örnek (15 Aralık, 05:07 Türkiye saati):** Boşta iki görünüm de kare üretmedi. Standart imleç hareketinde ikisi de 313 kare üretti; p95 aralık 16,71 ms / 16,67 ms ve işlem CPU’su %3,97 / %3,20 (normal / hafif). Bu tek yalıtılmış ölçümden gerçek KDE’de bir hızlanma sonucu çıkarılmaz.
- **Doğrulama:** `PRIZMA_VERIFY_PERF=1 PRIZMA_VERIFY_KWIN=1 bash scripts/verify-local.sh` başarıyla tamamlandı: 11 CTest, 28 JavaScript, 38 arayüz ve 6 Python testi, üç yalıtılmış KWin senaryosu ve iki görünümlü performans ölçümü. Ölçüm sonucu geçici doğrulama dizininde `performance.json` olarak saklanır.
- **Sıradaki dilim:** Dock taşma ve sağ tık menülerinde klavyeyle açma, Escape sonrası odak ve dar panelde pencere arama regresyonlarını tamamla.

## Sekizinci tur: dock ve pencere menülerinde klavye odağı

- **#9 / #12 / #14:** Dar pencere aramasında Shift+F10 eylemleri açar; oklar seçim yapar, Enter işlemi tetikler. Escape arama filtresini temizlemeden sonucu ve odağı geri getirir. Sayısal Enter da pencere seçimini çalıştırır.
- **#10 / #11 / #13:** Dock, Wayland’de odak isteği olmadan klavyeyi almaz. Odaklandığında taşma düğmesi Enter ile açılır, oklarla geçilir; Shift+F10 veya Menü tuşu projeye sabitleme menüsünü açar. Escape taşma düğmesine döner. Tam ekran dock’u gizlerken açık menüler de kapanır.
- **Doğrulama (15 Aralık, 06:01 Türkiye saati):** İki yeni Qt klavye testi dar pencere araması (312 px), taşma menüsü (230 px), seçim, açma ve geri odağı sınadı. Yalıtılmış KWin ayrıca dock’un isteğe bağlı klavye odağı bildirdiğini ve iki ekranda tam ekran davranışının korunduğunu doğruladı. Toplam 11 CTest, 28 JavaScript, 40 arayüz, 6 Python, üç KWin senaryosu ve performans karşılaştırması geçti. Gerçek masaüstü değişmedi.
- **Sıradaki dilim:** Görünüm deneme alanında bulanıklığın neyi değiştirdiğini örnek bir arka plan üstünde, canlı paneli veya kişisel duvar kâğıdını değiştirmeden görünür kıl.

## Dokuzuncu tur: görünüm deneme alanı

- **#15:** Mevcut ve deneme görünümü aynı sentetik desenin üzerinde yan yana. Bulanık/keskin örnek yazılımsal çizimde de görünür; kişisel duvar kâğıdı okunmaz, KWin’in gerçek bulanıklığı simüle edilir.
- **#15:** Deneme açıkken renk profili ve bulanıklık yalnızca deneme kartını değiştirir. **Vazgeç** kaydetmez, **Uygula** kalıcı yapar. Sade ayar seçilmiş deneme renk profilini bozmaz.
- **Doğrulama (15 Aralık, 07:07 Türkiye saati):** 400 piksel genişlikte örnek görüntü incelendi. Yeni testler blur seçiminin canlı panelden ayrı kaldığını ve profilin açık onayla saklandığını sınar. Tam pakette 11 CTest, 28 JavaScript, 42 arayüz, 6 Python, üç yalıtılmış KWin senaryosu ve iki görünümlü performans ölçümü geçti.
- **Sıradaki dilim:** AI tamamlanma kartından doğru oturuma dönüşü, aynı adlı iki iş ve kapanmış oturum gibi senaryolarla sahte sağlayıcı üzerinden doğrula; canlı AI oturumlarına dokunma. Son planlı çalışmada çalıştırma ve kalan gerçek donanım/doğrulama adımlarını toparla.

## Onuncu tur: tamamlanan AI işinden oturuma dönüş

- **#16 / #17:** Bugün’deki AI kartı proje adını ve oturum kimliğinin son sekiz hanesini gösterir. Aynı adlı iki iş ayırt edilir; tıklama/Enter tam oturum kimliğini kullanır. Hedef açılamazsa Bugün açık kalır ve hata gösterilir.
- **#17:** Doğru canlı Konsole sekmesi seçildiyse, KWin ön plana alma isteğini kabul etmese bile ikinci bir terminalde yeniden başlatılmaz. Başlığı aynı olan iki Konsole penceresi güvenle ayırt edilemiyorsa pencere değiştirilmez.
- **Doğrulama (15 Aralık, 07:58 Türkiye saati):** Sahte sağlayıcıyla aynı adlı iki iş ve açılamayan oturum; KWin betiğiyle aynı başlıklı pencereler sınandı. Tam pakette 11 CTest, 28 JavaScript, 43 arayüz, 6 Python testi, üç yalıtılmış KWin ve performans karşılaştırması geçti. Gerçek AI oturumları açılmadı.
- **Son planlı dilim:** Kurulum yapmadan önizleme ve regresyon koşullarını tek bir başlangıç kılavuzunda toparla. Fiziksel ekran, gerçek Chrome/Chromium/Firefox, Kate/OBS ve AI sağlayıcısı kontrollerini ayrı göster.

## Son teslim: 15 Aralık sabahı

30 maddenin ilk sürümü proje kaynaklarında. [README.md](README.md), ayrı derleme, kurulumsuz ekran görüntüsü, testler ve henüz gerçek ortamda doğrulanmayan entegrasyonlar için başlangıç noktası. `scripts/preview-local.sh` yeni bir ev/ayar dizini ve oturum veri yolu kullanır; çalışan paneli değiştirmez.

Temiz derlemede 11 CTest, 28 JavaScript, 43 Qt arayüz ve 6 Python testi (88 toplam), üç yalıtılmış KWin senaryosu ve iki görünümlü performans ölçümü geçti. Temiz derlemeden hem Bugün hem güvenli görünüm PNG’si üretildi. Çalışan Prizma, tarayıcı uzantısı, otomatik başlatma ayarı veya gerçek masaüstü değiştirilmedi. Fiziksel monitör ile canlı tarayıcı, Kate, OBS ve AI oturumu doğrulamaları ayrı kaldı.

## İkinci geliştirme turu: 15 Aralık, 10:04 sonrası

- **#7 Proje rafı:** İsim ve içerik/yol araması aktif projenin rafıyla sınırlı. Proje veya raf değiştiğinde sorgu temizlenir; sunum modunda arama gizlenir ve raf okunmaz.
- **#15 Görünüm denemesi:** Mevcut ve deneme kartında örnek widget’lar ayrı ayrı gerçek boşluk farkını gösterir. Deneme sürgüsü örneğin yanında durur; yalnızca Uygula ayarı kaydeder.
- **#25 Pencere raporu:** Tümü ve Sorunlar sayaçlı görünümlerle ayrılır. Filtre açıkken yeniden deneme özgün rapor satırını kullanır; yanlış pencereye uygulanmaz. Sorun kalmadığında ayrı durum gösterilir. Dar ekran görünümü kontrol edildi.
- **#28 Ekran kuralları:** Ekran değişikliklerinin durulması beklenir. Geçici sıfır ekran ve tak-çıkar dalgalanması düzeni değiştirmez. Bağlantı kesilirken aktif profil değişirse yeni profile uyarlama uygulanmaz. Silinmiş seçili profil için rastgele geri dönüş yapılmaz.
- **Sıradaki dilim:** Profil geçmişinde sürümleri salt okunur karşılaştırma (#8) ya da proje ve oturum odaklı kullanım görünümünü derinleştirme (#18).
- **Doğrulama:** 11 CTest, 29 JavaScript, 47 Qt arayüz, 6 Python testi; üç yalıtılmış KWin senaryosu, geçici paket ve performans karşılaştırması geçti. 360 piksel genişliğinde rapor görsel olarak da incelendi. Çalışan panel, fiziksel ekranlar ve gerçek tarayıcı oturumu değiştirilmedi.

## Devam çalışması: profil geçmişi ve kullanım

- **#8 Profil geçmişi:** Profil satırından doğrudan geçmişe açılabiliyor. Sürümlerin tarih, pencere ve monitör sayısı listeleniyor; önizleme güncel kayıtla seçili sürümü karşılaştırıyor. Önizleme pencereleri taşımıyor.
- **#8 Profil geçmişi:** Uygulama artık liste sırasıyla değil, seçilen kaydın içeriğinden üretilen sabit kimlikle yapılıyor. Araya yeni sürüm girse de seçilen eski kayıt uygulanıyor; silinmiş sürümün yerine başka sürüm açılmıyor.
- **#18 Yerel kullanım:** Proje adı veya oturum sağlayıcısı/kısa kimliğiyle arama yapılabiliyor. Eşleşen oturumlar açılıyor, gösterilen proje toplamı filtre yüzünden değişmiyor. API görünümüne geçince yerel arama metni temizleniyor.
- **Doğrulama:** 11 CTest, 29 JavaScript, 49 Qt arayüz ve 6 Python testi geçti. Üç yalıtılmış KWin senaryosu geçti; geçmiş testinde araya daha yeni sürüm eklendiğinde doğru pencere düzeni geri geldi, seçili kayıt silinince işlem reddedildi. Performans karşılaştırması ve geçici paket doğrulandı; çalışan Prizma'ya dokunulmadı.

## Sıralı geliştirme: önizleme güvenliği, geçmiş farkı, gerçek uygulamalar

1. **#3 / #8:** Normal profil ve geçmiş sürümü önizlemesi, uygulanmadan hemen önce yeniden karşılaştırılır. Eşleşen pencere kapanmış, aynı adlı başka pencere gelmiş, hedef ekran/ölçek veya çalışma alanı değişmişse eski plan hiçbir pencereyi açmadan ya da taşımadan reddedilir. Yeni önizleme ayrı bir kullanıcı adımıdır. Profil kaydı değişirse eski önizleme kullanılamaz.
2. **#8:** Kayıt farkları sekmesi, seçili eski kayıttan güncel kayda ekleme, çıkarma, monitör değişimi ve yerleşim değişimini listeler. Önce pencere kimliği, sonra tekil uygulama/başlık eşleşmesi kullanılır; belirsiz kalanlar ayrı gösterilir.
3. **#17 / #24:** Gerçek Chrome ve Firefox uzantıları yerel test sekmesini köprüye döndürdü. Kate eklentisi yalnızca deneme dosyasını listeledi. Prizma gerçek OBS’ye kimlik doğrulayıp kayıt/yayın kapalı durumunu okudu; çıktı başlatılmadı. Gerçek Konsole iki deneme sekmesi arasından doğru kimliktekini seçti. Bunlar geçici profiller ve dış bağlantısı olmayan ağda yapıldı; kurulu panel ve kişisel oturumlar değişmedi.
4. **Ayrı kalan:** Gerçek sağlayıcı hesabında AI oturumuna dönmek ve ayrı Chromium ikilisi henüz sınanmadı. Otomatik testlerin ve gerçek uygulama denemelerinin tekrarı için README güncellendi.
- **Son doğrulama:** 96 otomatik test ve 3 yalıtılmış KWin senaryosu geçti; normal/hafif performans koşusu da tamamlandı. Beş gerçek uygulama ayrı profillerde doğrulandı: Chrome, Firefox, Kate, OBS ve Konsole.

## Fiziksel monitör doğrulaması: 16 Aralık

- **#6 / #28 — donanım ve KDE:** İkincil DisplayPort çıkarılıp takıldı. Linux iki bağlantı olayını da gördü; KDE, HDMI’ı ana ekran olarak etkin tuttu ve DisplayPort’u geri geldiğinde ikinci ekran olarak yeniden etkinleştirdi. Dizüstü paneli başlangıçta devre dışıydı ve öyle kaldı. Kontrol salt okunurdu. Bu sonuç, çalışan Prizma’da otomatik düzen geri yükleme veya laptopa pencere dağıtma doğrulaması değildir; bunlar yalıtılmış KWin senaryolarıyla ayrı tutulur.

- **#17 — canlı Codex denemesi:** İlk deneme isteği Codex kullanım sınırına takıldı; tamamlanmış bir test yanıtı oluşmadığından Prizma kartından gerçek oturuma dönüş doğrulanmadı. İkinci istek gönderilmedi. Önceki Konsole sekme kimliği testi bu kontrolün yerine geçmez.


## Odak ve dikkat kartı: 16 Aralık

- **#20 Sessiz odak:** Derleme/test hataları ve OBS durumu, sayaç çalışırken Dikkat isteyenler kartında ayrı ayrı açılıp kapatılabilir. Varsayılan olarak ikisi de gizlenir; kayıtlı derleme/test sonucu ayrıca okunabilir. Odak durunca olağan görünüm geri gelir.
- **#16 Dikkat isteyenler:** AI olaylarında onaylar, sonra hatalar, sonra tamamlanan işler gelir. Aynı grupta en yeni olay önde; iki AI satırının sıralaması tamamlanma olaylarının onay ve hataları itmesini önler.
- **Doğrulama:** 98 otomatik test, üç yalıtılmış KWin test betiği ve geçici paket kurulumu geçti. Çalışan masaüstü ayarları değiştirilmedi.


## Ayrı çalışma sonuçları ve tarayıcı önizlemesi: 16 Aralık

- **#19 Derleme/test:** Her türün son sonucu ayrı tutulur; eski tek kayıt, kendi türü için okunmaya devam eder. Kayıtlar proje köküne göre ayrılır. Bir kart, diğer türün veya eski projenin günlüğünü açmaz.
- **#3 / #4 Tarayıcı önizlemesi:** Kullanıcı yalnız açmak istediği satırları seçer. Açık olduğu görülen adresler seçilemez; sorgu ve parça bilgisi görünümde gizli, adres karşılaştırmasında korunur. Uygulama öncesinde yeniden kontrol edilir; arada açılanlar ve doğrulanabilirken tarayıcı bağlantısı kaybolanlar atlanır. Belirsiz profil veya tarayıcı durumu belirsiz olarak gösterilir. Bu işlem pencere düzenini, sanal masaüstlerini veya kayıtlı diğer uygulamaları uygulamaz.
- **#13 Fiziksel tam ekran:** Geçici ve kurulumsuz panelin iki dock’u izlendi. DisplayPort’taki beş saniyelik deneme penceresi yalnız o ekranın dock’unu ve ayırdığı alanı kaldırdı. Tam ekran kapanınca aynı çıkışın dock’u geri geldi; HDMI’daki dock değişmedi.
- **#26 Wayland ölçümü:** Özel KWin oturumunda tek sanal 1100×750 çıkış ve Qt yazılım çizicisiyle, aynı beş saniyelik hareket her modda tekrarlandı. Boşta kare üretilmedi (CPU normal %0,04, hafif %0,05). İmleç hareketinde 301’er kare; medyan Qt kare aralığı normal 16,68 ms, hafif 16,67 ms. CPU normal %5,17, hafif %4,35. Bu tek koşu fiziksel ekran/GPU ölçümü veya genel hızlanma kanıtı değildir.
- **Doğrulama:** 99 otomatik test (11 CTest, 30 Node, 49 panel, 9 diğer Python testi) ve üç ayrı KWin test betiği geçti. Wayland ölçümü geçici süreç temizliği düzeltildikten sonra ayrı koşuda geçti.
- **Fiziksel tak-çıkar sınırı:** Geçici panel izlenirken yeni bir DisplayPort kablo olayı gözlenmedi ve deneme paneli kapatıldı. Fiziksel düzende Prizma önerisi (#28) ile otomatik tek ekran uyarlaması (#6) doğrulanmış sayılmaz. Önceki KDE donanım denemesi ve yalıtılmış KWin uyarlama testi ayrı kanıtlardır.
- **#13 Fiziksel ikinci tur:** USB-C → DisplayPort çıkarılınca DP-1 dock yüzeyi kaldırıldı; kablo takılınca yeni DP-1 yüzeyi açıldı ve kendi alanını yeniden ayırdı. HDMI-A-1 dock yüzeyi ikisinde de değişmedi. Deneme paneli kapatıldı; ekran ayarları değiştirilmedi.
- **#28 Wayland öneri kuralı:** Yeni `tests/kwin_rules_smoke.py` ayrı KWin ve D-Bus oturumunda gerçek Prizma’yı çalıştırıyor. İkinci çıkışı kapatıp açınca bağlı profil önerildi; çıkış yeniden kapanınca öneri silindi. Test standart KWin doğrulamasına eklendi. Fiziksel tak-çıkar turu dock’u doğruladı; öneri ve #6 otomatik yerleşim kanıtı yalıtılmış Wayland’dan geliyor.

## Panel ekranı ve hizalama: 25 Aralık

- **Ekran seçimi:** Panel, KDE'nin ana ekranında açılır (`kde_output_order_v1`). Görünüm → **Ekran** ile başka bir ekran seçilebilir; seçilen ekran çıkarılırsa panel ana ekrana geçer, takılınca geri döner.
- **Bulanıklık:** KWin'e verilen alan arayüz ölçeğiyle çarpılır; panelin solunda kalan hayalet lekeler giderildi.
- **Ayrılan alan:** Pencereler varsayılan olarak üst çubuğun arkasına uzanır. Görünüm → **Pencereler üst çubuğun altından başlasın** açılırsa çubuk kendine yer ayırır; **İnce ada** açıkken ayırmaz.
- **Doğrulama:** `tests/kwin_panel_output_smoke.py` ekran seçimini, tak-çıkarı, ayrılan alanı ve bulanıklık hizasını yalıtılmış KWin'de sınar.
- **Dock:** Öğeler sürüklenerek sıralanır (sabitlenenler kalıcı, pencereler oturum boyunca). Sağ tık menüsü sabitler, kaldırır veya pencereyi kapatır; taşma listesinde de çalışır.
- **Ada:** Açıkken başlığa tıklamak her sayfada kapatır. Gölge ve kenar artık `Canvas` yerine geometriye bağlı öğelerle çizilir; kapanınca iz kalmaz.
- **#17 Oturumu aç:** Oturum kaydındaki kaynak okunur. T3 Code oturumları `t3code://threads/…` ile kendi konuşmasına, Claude masaüstü oturumları uygulamaya, VS Code oturumları eklentiye gider; terminal yalnızca kalan durumlarda açılır.
- **Dock tıklamaları:** Dock klavye odağı istemez; böylece KWin'in “etkin olmayan pencereye tıklama” ayarı ilk tıklamayı yutamaz. Menüler ve taşma listesi klavyeyi kendi açılır pencereleriyle alır. `tests/kwin_dock_click_smoke.py` sağ tık, ipucu, kaydırılan tık ve odaktaki başka pencere durumlarını gerçek işaretçiyle sınar.

## Çentik: 25 Aralık

- Üst çubuk masaüstünde tam görünür. Bir pencere ekranın üst kenarına ulaşınca çekilir; geriye üst kenarın ortasında ince bir dudak kalır ve ada, işaretçi oraya değince çentik olarak iner. Tıklama veya kenarda beklemek sayfayı açar; bekleyerek açılan sayfa işaretçi uzaklaşınca kapanır, tıklanarak açılan, başka bir yere tıklanınca kapanır.
- Gizliyken onay bekleyen ya da biten iş ve dolan sayaç adayı beş saniye gösterir. Görünüm → **Pencere üstteyken çentiğe dönüş** ile kapatılır.
- `tests/kwin_notch_smoke.py` bu durumları gerçek işaretçi ve pencereyle sınar.

## Işık: 25 Aralık

- `Halo`, `PanelCard`, `GlowBar` ve `PanelSlider` bütün sayfaların ortak yüzeyleridir; renkleri pencerenin `accent`, `glowTone` ve `glow` değerlerinden gelir. Ada, gösterdiği oturumun renginde nefes alır.
- Görünüm → **Parlama** ışığın gücünü ayarlar; sıfır, hafif görünüm ve güvenli mod ışığı tümüyle kapatır. **Hareketi azalt** nefes almayı durdurur.
- Ortak denetimler `Panel*` bileşenleridir (düğme, metin kutusu, anahtar, menü, liste, kaydırıcı); boş listeler `EmptyState`, simge kutuları `IconBadge` kullanır. Yazı tipi uygulama genelinde Inter’dir.

## On yeni özellik: 25 Aralık

- **Dock:** Aynı uygulamanın pencereleri tek simgede toplanır; üzerine gelince canlı görüntüler, tekerlek ve tıklamayla sıradaki pencere. Kayıtlı profil varsa dock’ta proje düğmesi çıkar.
- **Ada göstergeleri:** Plasma’nın `osdService` sinyalleri adada gösterilir. Seçenek açıkken `plasmarc [OSD] Enabled=false` yazılır, Prizma kapanırken geri alınır. Ses çıkışı değişimi ve düşük pil de bildirilir.
- **İşler:** `busctl monitor` yalnız `JobView` ve `LauncherEntry` iletilerini izler. Komut satırındaki Blender, Godot ve ffmpeg işleri `/proc` üzerinden bulunur; Blender arayüzündeki render’lar isteğe bağlı başlangıç betiğiyle bildirilir. Godot düzenleyicisinin içinden yapılan dışa aktarma görülemez.
- **Plan limitleri:** T3 Code’un yerel önbelleğinden okunur (`~/.t3/caches`), hesap anahtarı kullanılmaz. Süresi geçmiş kayıt gösterilmez; %80 ve %95’te uyarılır.
- **Ses:** Mikrofonu kullanan uygulama yalnız kendi akışında susturulur. Adada tekerlek sesi, orta tık medyayı yönetir. Dalga animasyonu süstür, ölçüm değildir.
- **Kapak rengi:** Çalan şarkının kapağı yerel dosyadan ya da oynatıcının verdiği HTTPS adresinden okunur; seçenek kapalıyken indirilmez.
- **Diğer ekranlar:** Her ekranda aynı ayarları ve sayacı paylaşan bir üst çubuk açılır.
- Açılır pencerelerin yeri `PopupPlacement` ile ölçeklenir; Qt bunu `QT_SCALE_FACTOR` altında yapmaz.

## Müzik ve izinler: 25 Aralık

- Çalan şarkı, mikrofon kullanılırken bile adada görünür; bir AI oturumu varken kapağı küçük düğmede kalır, şarkı değişince adı kısa süre çıkar. Bilgi MPRIS üzerinden her oynatıcıdan gelir.
- **İzinler:** Claude Code’un `PermissionRequest` kancası soruyu `$XDG_RUNTIME_DIR/prizma-approvals` klasörüne yazar ve bekler; oturumun kendi penceresi aynı anda açıktır, ilk cevap geçerlidir. Prizma çalışmıyorsa kanca beklemez. Kesilmiş metne izin verilemez, gizli karakterler görünür yazılır, soru başına tek seferlik cevap verilir. `AskUserQuestion` ve `ExitPlanMode` oturumda cevaplanır.
- Ayarlar dört bölümdür: Işık ve renk, Ada, Dock, Genel.

## Pano, arama, oyun modu ve ikonlar: 25 Aralık

- **Pano:** Meta+Shift+V, Klipper’ın metin geçmişini açar; Prizma ayrı kopya saklamaz. Enter panoya koyar, önceki pencereye döner ve yapıştırma kısayolunu gönderir (uçbirimde Ctrl+Shift+V). Bunun için masaüstü dosyası KWin’den `org_kde_kwin_fake_input` iznini ister; izin yoksa metin yalnız panoda kalır.
- **Arama:** Hesap, birim, kur ve ev klasöründe dosya adı (`dosya rapor` yalnız dosyalarda arar, `fd` gerekir). İfadeler kod olarak çalıştırılmaz. Kur, yalnız bir para birimi yazılınca Avrupa Merkez Bankası’ndan alınır ve altı saat saklanır.
- **Oyun modu:** Öndeki tam ekran pencere oyunsa (Steam, Wine ya da `Game` kategorisi) kendiliğinden açılır; Plasma bildirimleri bekletilir, animasyonlar durur, izin soruları oyundan sonraya kalır ve çıkınca özet gösterilir. Ses göstergesi tam ekranın üstünde, tıklamaları engellemeden çıkar.
- **İkonlar:** Medya kaynağı oynatıcının masaüstü kaydından, tarayıcıda çalan sayfanın adresinden bulunur. İşler, mikrofon ve bildirimler de uygulamanın kendi ikonunu kullanır.
- Bir sayfa kapanınca klavye, hâlâ görünen önceki pencereye döner.

## Gün özeti, hatırlatma, temalar: 25 Aralık

- **Gün özeti:** Bugün → Gün özeti, öndeki pencerenin projesine ya da uygulamasına göre süreleri ve günün AI token sayısını gösterir. Beş dakika dokunulmayınca (`KIdleTime`), ekran kilitliyken ve uykuda sayılmaz. Yalnız proje/uygulama adı ve süre, `~/.local/share/Prizma/Prizma/day.json` içinde, bugün için tutulur; pencere başlığı yazılmaz. Sayfadaki anahtar kapatır. AI uygulamalarında (T3 Code, Claude, Codex) proje, son oturumun projesidir; bu bir tahmindir.
- **Etkinlik hatırlatma:** Etkinliğe isteğe bağlı toplantı bağlantısı eklenir (yalnız http/https). Ada beş dakika kala ve başlarken on beş saniye gösterir; tıklamak bağlantıyı ya da takvimi açar. Tam ekranda ve oyunda da görünür, orada tıklamaları engellemez. Sunum modunda bekler. Yalnız Prizma’nın kendi takvimi okunur.
- **Temalar:** Ayarlar → Işık ve renk. Beş hazır tema vardır; o anki görünüm adıyla kaydedilir (en çok on iki). Tema giyilince önceki görünüme tek tıkla dönülür.

## Şarkı kartı ve siyah: 25 Aralık

- Şarkı değişince ada altı saniye kapak, ad, sanatçı ve önceki/duraklat/sonraki düğmelerini gösterir; işaretçi üzerindeyken kapanmaz, duraklatınca da kalır. Karta tıklamak medya sayfasını açar. Başka bir sayfa açıkken yalnız şarkı adı yazılır. Kapak için **Kapak rengi** seçeneği açık olmalıdır (yerel kapaklar her durumda görünür).
- Paneller, ada, dock ve menüler saf siyahtır (#000000), renk yalnız kenar ışığından gelir. **Cam şeffaflığı** varsayılan değerde tam opaktır; yükseltilince arkası görünür.

## Yeni dock: 25 Aralık

- Görünüş için OpenTaskbar (MIT) incelendi; kod alınmadı. İkonlar kutusuz ve daha büyüktür (28), yalnız öndeki uygulama hafif bir zemin alır. Gruplar ince çizgilerle ayrılır.
- İşaretçinin altındaki ikon ve komşuları büyür; tıklama alanları yerinden oynamaz. Açılan uygulamanın ikonu iki kez zıplar. **Hareketi azalt** ve oyun modu ikisini de durdurur.
- Sağda müzik kapağı (tıklayınca duraklatır), saat ve tarih (takvimi açar) vardır. Büyüme ve sağ bölüm Ayarlar → Dock’tan ayrı ayrı kapatılır.
- Pencere, ışıma ve büyüme payı için tepsiden büyüktür; tıklamalar `inputArea` ile yalnız tepside tutulur, pencerelere ayrılan alan `reservedHeight` kadardır.
- **Dock ayrıntıları:** İkonlar `evenIcon` ile aynı boya getirilir (boş kenar kırpılır, keskin kareler yuvarlanır); ikonu olmayan uygulama baş harfiyle gösterilir. Sağda yer kaldıkça sırayla ses ve pil, AI plan limitleri (varsa), hava (şehir seçiliyse) ve şarkı adı çıkar. Öndeki pencere KWin’den anında alınır.
- **Dock boyutu:** Ayarlar → Dock, %60–130 (varsayılan %80); bütün ölçüler `px()` ile bu ayarı izler. Sağdaki bilgiler tek tek kapatılır. AI limiti tek servisi gösterir (varsayılan: en çok kalan; Ayarlar’dan seçilir) ve en dar penceresinde **kalan** yüzdeyi gösterir; pencerelerin ayrıntısı ipucundadır.
- **Şarkı kartı:** Altında geçen süre, toplam süre ve sarılabilir ilerleme çubuğu vardır; oynatıcı süre bildirmiyorsa kart kısa kalır.
- Küçük adadaki müzik çizgisi de sarılabilir. Spotify parça kimliğini nesne yolu yerine metin olarak verir; `mediaTrackPath` ikisini de okur.
- **Ses karıştırıcısı:** Dock’taki ses simgesi ya da Hızlı ayarlar’dan açılır. Ses çıkaran her uygulama tek satırdır (birden çok akışı birlikte ayarlanır), genel ses ve çıkış aygıtı da buradadır. Kaynak `pactl`’dir; diğer uygulamaların değişiklikleri yalnız sayfa açıkken anında izlenir.
- **Tam ekran:** Oyun yalnız odaktayken dock ve ada çekilir; başka pencereye, diğer ekrana ya da masaüstüne geçince dönerler. Video (tarayıcı, oynatıcı) ise üstü kapanana dek tam ekran sayılır. KWin odağı sıralamadan önce bildirdiği için her değişim 120 ms sonra yeniden okunur; masaüstünün gösterildiği KWin’in D-Bus sinyalinden öğrenilir. Dock ve üst çubuk KWin’e `dock` adıyla tanıtılır; yoksa “masaüstünü göster” onları da gizler ve dönüşleri masaüstünü kapatır. `tests/kwin_fullscreen_smoke.py` bu geçişleri art arda sınar.
- Siyah yüzeylerde içeriden renkli ışık yoktur; **Cam şeffaflığı** düşük değerlerde neredeyse opaktır, etkisi yükseldikçe artar.

## Pil, resimli pano, Android oyunları: 25 Aralık

- Dock’ta ses ve pil ayrı düğmelerdir. **Pil** sayfası UPower’dan kalan süreyi, tüketimi ve sağlığı okur (yalnız açıkken), güç modunu değiştirir ve donanım destekliyorsa şarjı sınırlar.
- **Pano** resimleri de gösterir. Klipper’ın `~/.local/share/klipper` geçmişi yalnız okunur; veri yolu listesindeki resim sayısı ile dosyalar uyuşmazsa resimler gösterilmez.
- **Oyun modu** tam ekran Waydroid uygulamalarını oyun sayar; sistem, sohbet ve video uygulamaları hariçtir.
- Şarkı kartı yalnız müzikte çıkar: müzik uygulamaları, müzik siteleri ve YouTube’da kendini şarkı olarak tanıtan videolar.

## Renk, yazı, notlar ve dock çizgisi: 25 Aralık

- **Renk seç** (Meta+Shift+C): KWin’in renk seçicisini açar, kodu panoya koyar.
- **Yazı kopyala** (Meta+Shift+T): Spectacle ile seçilen bölgeyi Tesseract okur; hepsi bu bilgisayarda olur, geçici resim özel klasörde tutulup hemen silinir. Türkçe ve İngilizce dil dosyaları `~/.local/share/Prizma/Prizma/tessdata` klasöründedir (tesseract-ocr/tessdata_fast); yoksa sistemdekiler kullanılır.
- **Notlar** (Meta+Shift+N, dock’taki simge, aramada `not …`): `notes.json` içinde yerel tutulur; okunamayan dosyanın üstüne yazılmaz, kenara alınır.
- **Dock boyutu** dock’taki ince çizgiyi basılı tutup yukarı aşağı çekerek de değişir; çift tık %80’e döner. Pencereler, çizgi bırakılınca bir kez yerleşir.

## Dock sayaçları, küçültme, hafta özeti: 25 Aralık

- **Sayaç:** Uygulama kendi okunmamış sayısını duyuruyorsa (`LauncherEntry`) o, duyurmuyorsa uygulama son öne geldiğinden beri gelen bildirimler sayılır. Yalnız açık uygulamalarda ve sunum dışında görünür. İlerleme bildiren işler ikonun altında çubuk olur.
- **Küçültme:** Tek penceresi olan öndeki uygulamanın ikonuna tıklamak onu küçültür; birden çok penceresi olan sıradakine geçer.
- **Hafta özeti:** `day.json` artık bugünle birlikte önceki altı günü de tutar; daha eskisi silinir.

## Kayıt, hatırlatıcı, paket: 25 Aralık

- **Ekran kaydı** (Meta+Shift+R): `gpu-screen-recorder` seçilen ekranı 60 kareyle kaydeder; ses ve mikrofon seçilebilir. Adadaki ve dock’taki kırmızı sayaca tıklamak durdurup kaydeder. Prizma kapanırsa dosya düzgün biçimde bitirilir.
- **Hatırlatıcı:** Aramaya `20 dk sonra …`, `yarın 9:30 …`, `cuma 18:00 …` yazılır (`Reminders.js`). Vakti gelince ada gösterir, ayrıca kapatılana dek duran bir bildirim gelir; bilgisayar kapalıyken kaçan, açılınca gösterilir.
- **Paket:** `scripts/make-package.sh` son kayıttan Arch/CachyOS paketi üretir (`packaging/arch/PKGBUILD`); işlemciye özel derleme bayrağını genel olanla değiştirir.
- **Bulanıklık** yalnız Cam şeffaflığı %15 ve üstündeyken istenir; siyah paneller zaten opaktır. Birkaç piksellik yüzeyler için hiç istenmez (KWin “offscreen framebuffer” hatası verirdi).

## Gizlenen dock, indirilenler, ikona bırakma: 25 Aralık

- **Gizlenme** (Ayarlar → Dock, varsayılan kapalı): Bir pencere dock’un yerine ulaşınca dock çekilir; işaretçi ya da sürüklenen dosya alt kenara gelince döner. Açıkken pencerelere bütün ekran kalır.
- **İndirilenler:** En yeni otuz dosya, geliş sırasıyla; yarım indirmeler gösterilmez. Klasör yalnız sayfa açıkken okunur. Çöpe atılan dosya masaüstünün çöpünden geri alınabilir.
- **İkona bırakma:** Dosyalar dock’taki uygulamanın ikonuna bırakılınca onunla açılır (en çok elli).
- **Sayfalar:** Bütün sayfalar ekranın ortasında, adanın içinden açılır; hangi düğmeyle açıldığı yerini değiştirmez. Sık kullanılan tema ikonları panelin kendi çizgisiyle çizilir (`PanelButton.drawn`).

## Pencere yerleştirme, uyarılar, yedek: 25 Aralık

- **Dock sağ tık menüsü:** Pencereyi sola/sağa yaslar, büyütür ya da başka ekrana taşır. Birden çok pencerede öndeki seçilir.
- **Uyarılar** (Ayarlar → Genel): Ev klasörünün diski, bellek ve işlemci sıcaklığı izlenir. Bellek uyarısı en çok kullanan programı söyler; her sorun bir kez, geçtikten sonra yinelenirse yeniden bildirilir.
- **Yedek:** Ayarlar, temalar, notlar, takvim ve pencere profilleri tek JSON dosyasıdır (Belgeler, yalnız kullanıcı okuyabilir). Süre kayıtları, AI geçmişi ve bu bilgisayara özel ekran seçimleri girmez. Yüklemeden önce şimdiki durum ayrıca yedeklenir.

## Çentik görünümü: 25 Aralık

- Kullanıcının verdiği ekran görüntüleri örnek alındı: tam siyah, iri köşeli ada; üstte yalnız ikonlardan bir sekme sırası (`NotchNavigation`), seçilinin altında nokta; düz gri kartlar; seçimde beyaz dolgu. Işıma, ince çerçeve ve sayfa içi renkli ışık yoktur. Kod ya da görsel kopyalanmadı.
- Açık sayfada kapalı adanın başlığı yerine sekmeler görünür; sıranın boş yerine ya da açık sekmeye tıklamak kapatır. Ses gibi kısa iletiler sıranın yerini alır.
- **Müzik** sayfasını kapağın dört rengi kaplar (`CoverArt::quarters`, `CoverBackdrop`). **Hızlı ayarlar** dikey düzeyler (`LevelColumn`) ve renkli anahtarlardır. **Bugün** tarih, odak, hava ve yük kartlarıyla başlar (`WidgetGrid`). **Pano** yan yana kartlardır. **Görüşme** mikrofonu, süreyi ve aygıtları gösterir. **Yakalama** sayfasında altı uygulama kısayolu vardır.
- Önceki görünüm ilk açılışta “Eski görünüm” adıyla temalara kaydedilir (`adoptNewLook`).

## Proje, dışa aktarma, Alt+Tab, çeviri, tanıtım: 25 Aralık

- **Proje sayfası** (aramada `proje`, dock’taki proje düğmesine sağ tık, Bugün): Projenin süresi, git durumu, AI oturumları, görevleri, notları ve son dosyaları. “Çalışmaya başla” projeye bağlı profili uygular; profil yoksa Godot editörünü ya da klasörü açar. Git yalnız okunur ve kilit almaz.
- **Godot takibi:** Sayfadaki düğme eklentiyi seçili projeye kopyalar, `project.godot` dosyasını önce `.prizma-yedek` olarak yedekler. Eklenti durumu `$XDG_RUNTIME_DIR/prizma-jobs/godot-<pid>.json` dosyasına yazar; ada ilk hatayı gösterir, tıklayınca kopyalar. Şablon eksikse Godot dışa aktarmaya hiç başlamaz, o durum duyurulmaz.
- **Alt+Tab** (Ayarlar → Genel): KWin’in pencere değiştiricisine Prizma çizimi (`integration/switcher`). Tuşlar ve sıra KWin’de kalır; kapatınca önceki düzen döner. KWin rakam tuşlarını iletmediği için numara yoktur.
- **Çeviri** (Meta+Shift+D): Seçili metin `translate-shell` ile Google’a gönderilir; Türkçe metin İngilizceye, ötekiler Türkçeye. Panodaki metin kendiliğinden gönderilmez.
- **Tanıtım:** İlk açılışta bir kez; Ayarlar → Genel ya da aramada `tur` ile yeniden.

## Renkli ikonlar, kapak, Alt+Tab, çeviri düzeltmesi: 25 Aralık

- **İkonlar** (Ayarlar → Dock → “İkonları değiştir”, ya da dock bilgisine veya sekmeye sağ tık): Çizgi, renkli, kutu. Her ikonun rengi, sembolü ya da resmi ayrıca seçilir; uygulama ikonları dock menüsünden değişir ve yalnız dock’ta geçerlidir. Seçilen resmin kopyası uygulama verisinde saklanır. Çizim `Glyph`, renkler `Tones.js`.
- **Kapak:** Tarayıcının kendi oynatıcısında resim yoksa Plasma eklentisininki, o da yoksa YouTube’un küçük resmi kullanılır. Yazılması süren dosya yeniden okunur. Hiçbiri yoksa sitenin renginde kapak çizilir (`CoverStandIn`).
- **Alt+Tab** adadan açılır gibi üst kenardan iner; seçilen kart beyazdır, arka plan uygulamanın ikonundan renk alır.
- **Çeviri:** Metnin dili önce çeviri servisine sorulur; özel harfsiz yazılmış Türkçe artık İngilizceye çevrilir.

## İkon paketleri, ayar listesi, duvar kâğıdı konuları: 25 Aralık

- **İkon paketleri** (Ayarlar → İkonlar): On altı çizilmiş paket (`Packs.js`), bilgisayarda kurulu ikon temaları ve içe aktarılanlar. Dock bilgileri, sekmeler ve dock’taki uygulamalar ayrı ayrı giydirilir. Pakette olmayan ikon çizilmiş kutuyla gösterilir.
- **İçe aktarma:** zip, 7z, tar ya da klasör; `index.theme` varsa ikon teması, yoksa adıyla bulunan resimler (`notes.png`, `firefox.svg`). Yalnız resimler alınır, paketin dışına çıkan bağlantılar atılır (`IconPacks::unpack`). Paketler uygulama verisindeki `icon-packs` klasöründedir.
- **Ada** açılınca Bugün gelir (Ayarlar → Ada’dan Müzik ya da Son sekme). Mikrofon kullanımdayken de.
- **Alt+Tab:** KWin bir kez yüklediği çizimi oturum bitene kadar bellekte tutar; bu yüzden her çizim kendi adıyla (`prizma_<özet>`) kurulur ve eskisi silinir.
- **Ayarlar** soldan listelidir. **Arama** menüsü sade başlıklı, altta hesap satırı var. **Bugün** karşılamayla başlar.
- **Bildirimler** uygulamaya göre toplanır (`+N` açar); son bakıştan sonra gelenlerde beyaz nokta.
- **Duvar kâğıtları** konulara ayrıldı; kaynak wallhaven.cc (yalnız herkese uygun görseller) ve NASA. Konu ya da arama seçilmeden istek gitmez.

## Hızlı panel, bellek, Alt+Tab iki ekranda: 25 Aralık

- **Hızlı panel** (alt barda saatin solundaki ikon): Wi-Fi, Bluetooth, parlaklık, ses, pil ve tasarruf, mikrofon, alan yakalama, gece ışığı, ses çıkışı, kilit ve arka planda bekleyen uygulamalar (`QuickCard`, `TrayItems`; StatusNotifierItem). Sol tık uygulamayı açar; uygulamaların kendi sağ tık menüleri gösterilmez.
- **Alt+Tab:** KWin’in “pencereyi vurgula” ayarı bizim görünüm açıkken kapatılır; yoksa seçilen pencerenin olmadığı ekranda masaüstü görünürdü. Görünüm kapatılınca eski değeri döner.
- **Alt barda bellek** yüzdesi ve çubuğu; tıklayınca yenilenen Sistem sayfası, en çok bellek kullananlarla.
- **Bugün** sayfasında müzik denetimleri ve tek satırda görev ya da saatli hatırlatma ekleme.
- **Müzik** sayfasında kapak renklerini açıp kapatan düğme; **Telefon** sayfasında tanıtım metni.

## Başlat paneli, uygulama ikonu, kompakt ayarlar: 25 Aralık

- **Başlat** hızlı paneli açar; yanındaki dokuz kareli ikon uygulama ve arama menüsünü (Meta+Shift+K ile aynı). Sunum modunda Başlat arama menüsünü açar.
- **Alt+Tab** önizlemeleri kartı kenar boşluğu bırakmadan doldurur; oranı uymayan pencerenin taşan kısmı kesilir.
- **Ayarlar** daha küçük: renkler nokta, seçenekler sağda anahtarlı tek satır; köşe, cam, gölge ve kenar ayarları katlı durur. Arayüzde “Dock” yerine “Alt bar” yazar.
- Pil sınırda bekletilirken “Fişe takılı” yazar.

## Canlı panel, ağ listeleri, widget kaldırma: 25 Aralık

- **Animasyon:** Hızlı panel alttan yükselerek açılır, bölümleri sırayla belirir; alt bar menüleri ve ada sayfaları da yumuşak açılır. “Hareketi azalt” açıkken animasyon yoktur.
- **Panel:** Wi-Fi ve Bluetooth’un oku ağları ve eşleşmiş cihazları listeler (`QuickActions`; nmcli, bluetoothctl). Bilinmeyen parolalı ağda KDE ağ ayarları açılır, parola Prizma’dan geçmez. Gece ışığı ve Uyanık tut anahtardır; kapatma, uyku ve kilit üstteki güç düğmesindedir. Çalan şarkı da panelde.
- **Gece ışığı** açılırken KWin’in kipi sürekliye alınır, kapatılınca önceki kip döner.
- **Kaldırma:** Paneldeki kalem bölümleri ve arka plandaki uygulamaları tek tek kaldırır, geri ekler. Alt bardaki göstergeler sağ tıkla kaldırılır; ses ve pil artık ayrıdır.
- **Alt bar ve oyun:** Prizma’nın bir sayfası klavyeyi alınca arkadaki tam ekran oyun artık öndeymiş sayılmaz; alt bar yerinde kalır.

## Sözler, canlı duvar kâğıdı, emoji, güncellemeler, oyun paneli: 25 Aralık

- **Şarkı sözleri** (Müzik sayfası): lrclib.net’ten gelir; yalnız şarkı adı ve sanatçı gönderilir, o da sözler görünürken. Süresi dört saniyeden çok farklı kaydın zamanları kullanılmaz, sözler zamansız gösterilir. Bulunanlar önbellekte tutulur. Satıra tıklamak oraya sarar. Ayarlar → Ada’dan söylenen satır adada da görünür.
- **Canlı duvar kâğıdı** (Duvar kâğıtları → Canlı): `integration/wallpaper`, bir Plasma duvar kâğıdı eklentisidir (`app.prizma.live`); dört sahne ya da video. Oyunda, pilde ve tam ekran/büyütülmüş pencerenin arkasında o ekran için durur. Kapatınca önceki eklenti döner.
- **Kilit ekranı:** Aynı eklenti saat, hava ve şarkıyı çizer. Parola alanı ve kilit açma KDE’nindir; Prizma yalnız arka planı ve KDE’nin saatini değiştirir.
- **Alt bar widget’ları:** Sıradaki etkinlik, internet hızı, sıcaklık, işlemci ve güncellemeler. Alt barın boş yerine sağ tık ya da “Widget ekle”.
- **Ekran görüntüsü** alınca köşede kart çıkar (`ShotCard`); sürüklenir, kopyalanır ya da düzenlenir (`ShotEditor`: ok, çerçeve, kalem, fosforlu, yazı, numara, gizle). Meta+Shift+X alan seçtirir. Düzenlenen resim yeni dosyaya yazılır.
- **Emoji ve simgeler** (Meta+Shift+E): Plasma’nın Türkçe ve İngilizce sözlükleri; seçilen yazılan yere pano üzerinden yapıştırılır.
- **Güncellemeler:** `checkupdates` ve varsa paru/yay ile dört saatte bir bakılır. Kurulum Konsole’da, kendi kapsamında çalışır.
- **Oyun paneli** (Meta+Shift+G): İşlemci, ekran kartı, ses, kayıt, görüntü ve FPS. FPS, KWin’in kendi sayacıdır (ekrana çizilen kare, oyunun ürettiği değil). `nvidia-smi` yalnız sayfa açıkken çalışır.

## Son saniyeler, klasörler, yerleşim kutuları, konuşma: 25 Aralık

- **Son saniyeler** (Meta+Shift+B): `gpu-screen-recorder -r` son 15–120 saniyeyi yalnız bellekte tutar, kısayolla diske yazar. Varsayılan yalnız oyunda; **Hep** ya da **Kapalı** seçilebilir. Çalışırken alt barda görünür.
- **Alt bar klasörleri:** Bir ikon diğerinin üstünde bekletilince klasör olur (`foldPins`, `dockFolders`); hızlı sürükleme yine sıralar. Yalnız her projede duran sabitlenenler klasöre girer.
- **Yerleşim kutuları:** `SnapZones` KWin'e kendi betiğini yükler; pencere üst ortaya sürüklenince on dört bölge çıkar. Bölgeyi betik seçer ve pencereyi o yerleştirir, `SnapOverlay` yalnız çizer. `tests/kwin_snap_smoke.py` gerçek işaretçiyle sınar.
- **GIF** (Meta+Shift+F): Seçilen alan en çok 20 saniye kaydedilir, `ffmpeg` ile GIF olur ve dosya olarak panoya konur.
- **Karekod** (Meta+Shift+Q): `zbarimg` ekrandan okur, `qrencode` çizer. Okunan bağlantı kendiliğinden açılmaz.
- **Konuşarak yazma** (Meta+Shift+Boşluk): `pw-record`, `ffmpeg` ve `whisper-cli`; hepsi bu bilgisayarda. `…/Prizma/Prizma/speech` içinde kendi `whisper-cli` varsa (Vulkan ile derlenmiş) o çalışır. Model Prizma ile gelmez: Ayarlar → Konuşma'dan küçüğü (190 MB) ya da büyüğü (574 MB) indirilir ve silinir; model yoksa özellik görünmez. Ses, okununca silinir.
- **Disk temizliği:** Büyük dosyalar, eski indirilenler ve önbellekler listelenir. Yalnız listelenen dosya çöpe gider; çöp ikinci tıklamayla boşalır, paketler terminalde `paccache -rk2` ile temizlenir.
- **Süre sınırları:** `limits.json`; adı yazılan site tarayıcı başlığından tanınır. Beş dakika kala ve dolunca ada haber verir.
- **Ayarlar:** Dokuz bölüm, gruplu kartlar (`Section`, `Group`, `Toggle`, `Line`, `Link`) ve bütün bölümlerde arama. Kısayollar `desktop.shortcuts()` ile KDE'deki güncel halinden okunur.

## Özelleştirme: 25 Aralık

- `ui/Look.qml` tek kaynaktır: renkler, yazı tipi, yazı boyutu, animasyon hızı ve bütün ayarlanabilir ölçüler olağan değerleri ve sınırlarıyla burada durur. Dosyalara sabit renk ya da süre yazma; `Look.card`, `Look.type()`, `Look.time()` kullan.
- Değişenler `custom` tercihinde JSON olarak saklanır; yalnız olağandan farklı olanlar yazılır, `Look.sound()` sınır dışını düzeltir. `shell.customize(ad, değer)` yazar, `undefined` geri alır.
- Zemin rengi koyu tutulur. Vurgu ve zemin temalarla birlikte kaydedilir.
- Alt bar sola, ortaya ya da sağa yaslanır (`dockPlace`); gizlenme için gözlemci `EKRAN:left` ve `EKRAN:right` bölgelerini de bildirir.
- Kayıt karesi, kalitesi, klasörü; GIF süresi, hızı, genişliği; yerleşim kutuları ve pencere boşluğu `tune()` ile C++ tarafına gider.

## Uygulama kaldırma ve gizleme: 26 Aralık

- Uygulama listesinde sağ tık ya da satırdaki ⋯: aç, sabitle, gizle, kaldır. Gizlenenler `appsHidden` özelleştirmesinde durur; "Gizlenenler" düğmesinden geri gelir.
- `AppRemoval` önce ne gideceğini söyler (`look`), sonra yalnız onu kaldırır (`remove`): pacman paketi `pkexec` ile, Flatpak kendi aracıyla, Steam oyunu Steam'de, elle eklenen kısayol ve AppImage çöpe. Artık gerekmeyen paketler ancak işaretlenirse gider. Başka paketin ihtiyaç duyduğu paket kaldırılmaz.
- Uygulama listesi artık kurulan ve kaldırılanı kendiliğinden izler (`appsRevision`).

## İkon eşleştirme: 26 Aralık

- `AppMatch::better`: kendini taşıyıcısının adıyla tanıtan pencere (TwinDesk, Electron) başlığındaki addan, olmazsa `/proc/<pid>/cmdline` komutundan gerçek uygulamasına bağlanır. Başlıkta taşıyıcının kendi adı varsa dokunulmaz.
- `looseIcon`: geçerli temada olmayan ikon `pixmaps` ve kurulu öteki temalarda aranır.
- `WindowIcons`: hiçbir yerde ikon dosyası yoksa pencerenin kendi ikonu KWin'den bir kez alınır ve `window-icons/` içinde saklanır. KWin'in yer tutucu ikonları saklanmaz.

## Sistem ve sıcaklıklar

Adadaki termometre sekmesi her sıcaklığı sınırıyla birlikte gösterir: işlemci, ekran kartları, SSD'ler, RAM modülleri. Altında ayrıntılar vardır: çekirdek başına yük ve hız, ekran belleği, güç, disk doluluğu, okuma/yazma hızı, SSD'nin kalan ömrü, fanlar. Yalnızca sayfa açıkken okunur, parola istemez ve uyuyan NVIDIA kartını uyandırmaz. Makinenin bildirmediği değer gösterilmez.

## Notlar adada

Notların adada kendi sekmesi vardır. Son üç not (önce sabitlenenler) "Bugün" sayfasında da görünür.

## Temalar

Sekiz tam tema: `ui/Themes.js`. Neyi değiştirdikleri, kuralları ve kararlar [docs/SOZLESME.md](docs/SOZLESME.md) içinde. Buzlu camın bulanıklığı ada, alt bar ve başlat kartında KWin'den gelir (`desktop.updateSurfaces`, `desktop.blurWindow`).

## Adada yalnız şarkı

`songPlaying`: ada, kart ve ışıma yalnız şarkıyı gösterir. Video, reels, shorts ve TikTok adaya çıkmaz, müzik sayfasından yine yönetilir. Bir karttan sonra 60 saniye yenisi açılmaz (`trackRest`, Ayarlar → Ada → Müzik ve ses).

## Esc ve odak

Sayfa açıkken klavye başka programdaysa (üst kenara dayanarak açılmışsa ya da odağı başka pencere almışsa) Esc yine sayfayı kapatır, programa gitmez: `guardEscape` Esc'yi yalnız o süre için KGlobalAccel'den alır. Odaksız kalan sayfa fare uzaklaşınca kapanır.

## En çok ısıtan uygulamalar

Isının hangi uygulamadan geldiği ölçülemez. `Sensors::heaviest` işlemci süresini ve ekran kartı süresini (`/proc/<pid>/fdinfo`, NVIDIA için `nvidia-smi pmon`) uygulama başına toplar. RAM sınırını 30 saniye aşarsa ada bir kez haber verir.

## Otomatik serinletme

`coolDown`: RAM sınırını ya da işlemci 96°'yi 30 saniye aşarsa güç profili Tasarruf olur; RAM sınırın 4° altında ve işlemci 80°'nin altında 2 dakika kalınca önceki profile dönülür. Oyunda çalışmaz, elle başka profil seçilirse karışmaz. Varsayılan kapalı (Ayarlar → Bildirimler).

## Destek

Ayarlar → "Bize destek ol!". Adada en çok günde bir kez kısa bir hatırlatma çıkar (`remindSupport`): ilk gün, oyunda, sunumda, odakta ve kayıtta çıkmaz, ayarlardan kapanır. Bağış satırı `donateUrl` dolunca görünür.
