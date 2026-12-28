# Prisma

> **Ayrı deneysel Linux hostu:** [Hyprland/Sway Wayland, XFCE/Cinnamon/GNOME Xorg kılavuzu](docs/LINUX_SHELL_PREVIEW.md). KDE sürümü değişmeden kalır; ek masaüstlerinde gerçek oturum kabul testi henüz yapılmadı.

Varsayılan arama kısayolu **Meta (Windows) + Shift + K**; Ctrl+Space oyun ve uygulamalara bırakılır. Mevcut KDE kısayol tercihleri korunur. Önceki paket, çalıştırılabilir dosya, ayar ve entegrasyon kimlikleri uyumluluk için `Prizma`/`prizma` olarak kalır.

[English overview and interface screenshots](README.en.md) · [Yeni arayüz görselleri ve sentetik test kaynakları](docs/VISUAL_GALLERY.md)

Linux ve Windows’ta uygulama dock’u ve üst ada, macOS’ta yalnızca üst ada. 30 maddenin kapsamı, değişiklikleri ve son test durumu [FEATURES.md](FEATURES.md) dosyasında.
[Masaüstü araçları paketi ve performans yol haritası](TODO.md) · [Kısa kullanım ve deneme rehberi](docs/TRY_GUIDE.md)


## Platformlar

[Platform yetenekleri ve doğrulama sınırları](docs/PLATFORM_SUPPORT.md).

- **Linux / KDE Plasma Wayland** — Üst ada ve alt dock birlikte çalışır. Dock çalışma alanı ayırmaz. Büyütülen pencereler dock’un arkasına uzanır. Otomatik gizleme açıksa fare ayrıldıktan sonra dock 900 ms bekler. Fare geri dönerse kapanma iptal edilir. Parlaklık menüsünde PowerDevil tarafından sunulan monitörleri ayrı ayrı veya birlikte ayarlayabilirsin. Harici monitörün menüsünde DDC/CI açık olmalı. Gece ışığı düğmesi KWin’i doğrudan kontrol eder. Açarken sabit sıcaklığa geçer, kapatırken önceki zamanlama modunu geri yükler.
- **Windows x64 önizleme** — Üst ada ve alt dock, Başlat menüsü kısayolları, pencere yönetimi, ses ve sistem medya denetimleri. Parlaklık denetimi desteklenen dahili ekranlarda WMI, harici ekranlarda DDC/CI kullanır. Prizma ek çalışma alanı ayırmaz. Windows’un kendi görev çubuğu ayarı korunur. Kaynaktan medya desteğiyle derleme için C++/WinRT başlıkları olan Windows SDK gerekir. KWin gece ışığı ve Plasma servisleri bu sürümde yok.
- **macOS önizleme** — Yalnızca üst ada. Kamera ve menü çubuğu için güvenli alanı dikkate alır. Apple Music ve Spotify denetimi için macOS Otomasyon izni isteyebilir. Uyumlu Apple ekranlarında DisplayServices, Apple Silicon’a bağlı harici monitörlerde DDC/CI için [m1ddc](https://github.com/waydabber/m1ddc) kullanılır. Alt dock derlemeye girmez.

### Medya dalgası

Çubuklar varsayılan ses çıkışının son yaklaşık iki saniyedeki tepe seviyelerini gösterir. Renk şarkının oynatma konumunu belirtir. Aynı çıkışı kullanan oyunlar ve diğer uygulamalar da seviyeyi etkileyebilir. Ses verisi dosyaya yazılmaz veya gönderilmez. Mikrofon kullanılmaz.

Linux’ta PulseAudio veya PipeWire’ın PulseAudio uyumluluk katmanı ve `parec` gerekir. Windows’ta sistem çıkış ölçeri, macOS 14.4 ve sonrasında Core Audio kullanılır. macOS sistem sesi izni isteyebilir. Ölçüm yoksa veya hareket azaltma açıksa oynatma konumu düz bir çizgiyle gösterilir.

### Ekran parlaklığı

Denetimlerde sürgünün üstündeki listeden ekranı seç. **WMI**, **Apple** ve **DDC/CI** fiziksel parlaklığı ayarlar. **Parlaklık · Tüm ekranlar** sadece bu yöntemlerin erişebildiği ekranlara uygulanır. **Karartma** ise yazılımsal bir katmandır. Ayrı çalışır ve %100 konumunda kalkar. Önceki bir karartmanın etkisini kaldırmak için Karartma’yı %100’e getir.

Listede yalnızca Karartma görünüyorsa donanım sorgusunun bitmesini bekle. Harici monitörün menüsünde DDC/CI’yi aç ve mümkünse monitörü doğrudan bilgisayara bağla. Bazı adaptörler, KVM anahtarları ve dock’lar DDC komutlarını iletmez. Apple’ın özel DisplayServices arayüzü macOS güncellemeleriyle değişebilir. Prizma bu arayüz bulunamadığında da çalışır.

### Diğer denetimler

Windows ve macOS’ta varsayılan mikrofon sessize almayı destekliyorsa denetimlerde mikrofon düğmesi görünür. Sıcak filtre sistemin renk ayarlarını değiştirmeden çalışır. Uyanık modu ekranın boşta kapanmasını engeller. İki özellik de çıkışta kapanır.

Oturum açılışında başlatma isteğe bağlıdır. Windows’ta önce ZIP’i kalıcı bir klasöre çıkar. macOS 13 ve üstünde uygulamayı Uygulamalar klasörüne taşı. Prizma ayarlarından **Oturum açılışında çalıştır** seçeneğini aç. Mac onay isterse Sistem Ayarları’ndaki giriş öğelerinden izin ver. İkinci kez çalıştırmak fazladan panel açmaz.

### Windows ve macOS derlemesi

Qt 6.8 veya üstü, Qt Multimedia, Qt SVG, Qt Quick Controls, CMake ve Ninja gerekir. Windows’ta Visual Studio geliştirici terminalini, macOS’ta Xcode araçlarını kullan. Qt kurulumunun bin dizinini PATH’e ekle.

```sh
qt-cmake -S . -B build-native -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build-native
ctest --test-dir build-native --output-on-failure
```

Apple Silicon derlemesinde CMake, MIT lisanslı m1ddc kaynağının sabitlenmiş sürümünü indirir, SHA-256 değerini doğrular ve yardımcı programı lisansıyla uygulamaya ekler. Bu bağımlılığı kapatmak için `-DPRIZMA_MAC_DDC=OFF` kullanabilirsin.

Windows’ta `windeployqt --include-plugins qoffscreen --qmldir ui build-native/prizma-preview.exe`, macOS’ta `macdeployqt build-native/Prizma.app -qmldir=ui -dmg` ile bağımlılıkları paketle. Linux’ta aynı arayüzlerin donanım servisleri olmadan test edilmesi için yapılandırmaya `-DPRIZMA_NATIVE_PREVIEW=ON` ekle. Bu test gerçek işletim sistemi entegrasyonlarını sınamaz. Qt-only Linux ikilisi parametresiz çalıştırıldığında güvenli görsel denemeyi açar. KDE ikilisi yalnız gerçek Wayland Qt arka ucu ve mevcut KWin oturum hizmeti ile masaüstü entegrasyonunu etkinleştirir; X11 ve diğer desteklenmeyen compositor oturumlarında başlamaz.

GitHub Actions’ta **Native desktop previews** iş akışı pull request ve `main` güncellemelerinde Windows/macOS derlemelerini doğrular; elle çalıştırıldığında ayrıca paket çıktısını alabilirsin. **Linux verification** gerçek KDE derlemesini, yalıtılmış testleri ve kurulum dosyalarını doğrular. İş akışı ayrıca paketlenen uygulamayı `--check-panels --check-devices` ile çalıştırır. Bu denetim ses ve parlaklık değerlerini okur, değiştirmez. Donanımsız test makinelerinde boş aygıt listesi geçerlidir. Paketler (yalnızca elle başlatılan işte) SHA-256 dosya envanteriyle birlikte iş akışının çıktılarında kalır; imzalanmaz veya otomatik yayımlanmaz. [Yayın kontrol listesi](docs/RELEASE_CHECKLIST.md) ve [katkı kılavuzu](CONTRIBUTING.md).

### Windows/macOS güvenli deneme ve açılış kurtarma

```powershell
.\Prizma.exe --try
.\Prizma.exe --restore
.\Prizma.exe --normal-mode
```

macOS için Terminal'de aynı seçenekleri kurulu uygulamanın ikilisine ver: `/Applications/Prizma.app/Contents/MacOS/Prizma --try`. Qt-only Linux denemesinde `build-native/prizma-preview --try` (yalnız ada için `--island-only`) kullanılabilir.

**`--try`** normal, kapatılabilir bir pencere açar. Prizma'nın gerçek QML tema, hızlı ayar, medya ve masa grupları/Today bileşenlerini örnek değerlerle kullanabilirsin; aygıt değiştirmez, ses çalmaz, uygulama açmaz, hesap/yerel servisleri okumaz veya ayar kaydetmez. Windows benzeri dock yalnızca önizleme penceresinin içinde çizilir, macOS'ta yalnız ada gösterilir. Normal Prizma açıkken de güvenle çalışır. Canlı masaüstü bulanıklığı ve donanım davranışlarını taklit ettiğini iddia etmez.

**`--restore` / `--safe-mode`** normal Prizma kapalıyken sade görünümle başlatır. Mevcut native uygulama Windows görev çubuğunu, macOS Dock ve menü çubuğunu gizlemez, global tuş kancası kurmaz; bu seçenek işletim sistemi kabuğunu sıfırlamaz veya kayıtlı temayı değiştirmez. Normal açılış başlangıçta yalnız bir kurtarma işareti yazar; ilk 15 saniye içinde kesintiye uğrarsa sonraki açılış sade görünümü seçer. **`--normal-mode`** ile normal görünümü tekrar dene; başarılı ve 15 saniye kararlı açılışta (veya normal çıkışta) işaret temizlenir. Sade açılışta kullanıcı tarafından daha önce açılmış servis tercihleri korunur. Bu, başlangıç hatası kurtarmasıdır; daha sonraki çöküşleri izleyen bir OS kabuk bekçisi değildir. Gerçek Windows ve macOS kurtarma/donanım davranışları ayrıca test edilmelidir.

## Linux’ta kurmadan önizle

Komutları proje klasöründe çalıştır. Derleme için Qt 6.8+, KDE geliştirme kütüphaneleri, CMake, Ninja ve bir C++ derleyicisi gerekir. Kütüphanelerin tam listesi [CMakeLists.txt](CMakeLists.txt) dosyasında.

```bash
build=$(mktemp -d)
cmake -S . -B "$build" -G Ninja
cmake --build "$build" --parallel 6
png=$(bash scripts/preview-local.sh "$build/prizma-preview" overview)
printf '%s\n' "$png"
```

Son satır açabileceğin PNG'nin yolunu verir. `overview` yerine `dock`, `appearance`, `windows`, `profiles`, `studio`, `tools` veya `safe` seçebilirsin. Önizleme geçici ev/ayar klasörleri ve ayrı D-Bus kullanır; çalışan panele ya da otomatik başlatma ayarına dokunmaz. Kapatılacak yeni bir masaüstü penceresi açılmaz.

## Başka bilgisayara kur

Arch ve CachyOS için tek dosyalık paket üretir:

```bash
bash scripts/make-package.sh
```

Paket `dist/` klasörüne çıkar. Betik aynı commit'in kaynaklarını ve paket tarifini kullanır, kaynak arşivinin SHA-256 değerini doğrular ve geçici kurulum ağacını kontrol eder. Kurulum, bağımlılık yükleme veya imzalama seçeneği kabul etmez; var olan aynı adlı arşivin üzerine yazmaz. Testler ayrıdır; paket derlemek testlerin geçtiğini göstermez. Diğer bilgisayara kopyala ve orada `sudo pacman -U prizma-….pkg.tar.zst` ile kur; eksik kütüphaneler kendiliğinden gelir. Sonra uygulama menüsünden **Prizma**’yı aç, her oturumda açılsın istersen Ayarlar → Genel → **Oturum açılışında çalıştır**’ı işaretle. KDE Plasma 6 ve Wayland gerekir; notların, ayarların ve kayıtların pakete girmez.

### Kaldırma ve ayarları koruma

- Linux: önce açık Prizma'da **Oturum açılışında çalıştır** seçeneğini kapat. Etkinleştirdiysen **Blender render’larını izle** özelliğini de kapat. Normal çıkış yap ve Plasma panelinin geri göründüğünü doğrula; panel hâlâ görünmüyorsa kaldırmadan önce sorunu çöz. Ardından Arch paketini `sudo pacman -R prizma` ile kaldır. Bu işlem kullanıcı ayarlarını, notları veya kayıtları silmek için tasarlanmamıştır.
- Prizma'nın Plasma panel köprüsü oturum hizmeti kapandığında paneli geri gösterir. Köprü bileşenine ait kayıt KDE panel düzeninde kalabilir; KDE düzenini sıfırlama veya bütün Plasma ayar dosyanı silme. Düzenleme modunda görünen yalnız Prizma köprü bileşenini kaldırmak isteğe bağlıdır.
- Kaynaktan `integration/setup_live_capture.py` veya başka bir manuel entegrasyon kurduysan, bunların kullanıcı düzeyindeki dosyaları paket yöneticisinin sahip olduğu dosyalar değildir. Kaldırmadan önce tarayıcıda yalnız Prizma eklentisini devre dışı bırak, Kate'te Prizma eklentisinin seçimini kaldır ve mevcut özel Kate başlatıcısındaki yalnız Prizma sarmalayıcısına yönelen çalıştırma kaydını kendi eski durumuna getir. Başka tarayıcı/Kate ayarlarını veya özel başlatıcıyı bütünüyle silme.
- Windows/macOS: varsa otomatik başlatmayı uygulamanın ayarlarından kapat; Prizma'dan çık, sonra yalnız kurduğun uygulama klasörünü veya uygulama paketini kaldır. Native Prizma sistem görev çubuğunu/Dock'u gizlemez. `--restore` görünüm kurtarmasıdır, kaldırıcı değildir.

Uygulama ayarlarını ve kişisel dosyaları ayrı tut. Kaldırma davranışları gerçek temiz işletim sistemi hesaplarında ayrıca doğrulanmalıdır; bu adımlar toplu ayar sıfırlama komutu değildir.

Ekran kaydı için `gpu-screen-recorder`, yazı kopyalama için `spectacle` ile `tesseract-data-tur` ve `tesseract-data-eng` paketleri ayrıca kurulmalıdır.

Başka dağıtımlarda kaynaktan: `cmake -S . -B build -G Ninja -DCMAKE_INSTALL_PREFIX=$HOME/.local && cmake --build build && cmake --install build`.

## Testleri çalıştır

```bash
PRIZMA_VERIFY_KWIN=1 PRIZMA_VERIFY_PERF=1 bash scripts/verify-local.sh "$build"
```

Başka bir terminaldeysen son argümanı derleme klasörünle değiştir veya temiz bir derleme için çıkar. Testler için ayrıca Node.js, Python 3, PySide6, `fd` (veya `fdfind`), `dbus-run-session`, `kwin_wayland` ve `kscreen-doctor` gerekli. `fd` masaüstü kullanımı için isteğe bağlıdır, ancak gerçek dosya arama entegrasyon testinde zorunludur. KWin bayrağını kaldırırsan sanal ekran, dock, monitör önerisi ve güvenli açılış testleri atlanır. Performans bayrağını kaldırırsan normal/hafif görünüm karşılaştırması atlanır. Betik çıktıda geçici dizini verir: ekran görüntüleri, loglar, isteğe bağlı `performance.json` ve kurulum dosyaları yalnızca orada bulunur.

## Masa grupları, Bugün ve yerel öneriler

Masa grupları normal, sürüklenebilir bir paneldir; Prizma yalnızca açıkça seçilen referansları düzenler, gerçek masaüstü dosyalarını taşımaz veya silmez. Seçili klasör tarama ve yeni dosya izleme öneri/inceleme ile çalışır. Bugün kolonunu panelin sağına veya soluna yerleştir; Başlat aramasından tam yerel komutla önizle, uygula ve geri al. Ayarlar araması bir ayarı değiştirmeden ilgili satıra götürür. Geçici rafta açık seçilen PNG/JPEG için sınırlı önizleme var. Yerel MCP yalnız KDE normal oturumunda açıkça etkinleşir; yerleşik tema, Bugün yerleşimi ve yeni dosya uzantısı önerisini hazırlar; uygulama, geri alma, klasör/grup seçimi ve izleme başlatma kullanıcıdadır.

[Dosya gruplama](docs/ORGANIZER_FOLDER_REVIEW.md) · [Bağlam önerileri](docs/CONTEXT_SUGGESTIONS.md) · [Raf önizleme](docs/STASH_PREVIEW.md) · [Ayar araması](docs/SETTINGS_SEARCH.md) · [Yerel ajan kontrolü](docs/LOCAL_AGENT_CONTROL.md)

## Yerel kartlar ve sekme önizlemesi

Projede `prizma-build-status build -- …` veya `prizma-build-status test -- …` çalıştırıldığında Bugün görünümü son derlemeyi ve son testi ayrı tutar. İlgili satır kendi günlüğünü açar.

Profilin proje bağlantıları menüsündeki **Tarayıcı sekmelerini önizle** ile sadece açmak istediklerini işaretle. Açık olduğu görülen adresler atlanır ve açmadan hemen önce tekrar kontrol edilir. Bağlantısı veya profili doğrulanamayan satır açıkça belirtilir. Bu seçenek kayıtlı pencere geometrisini uygulamaz.

## Yalıtılmış Wayland performans karşılaştırması

```bash
python3 scripts/compare-panel-performance.py "$build/prizma-preview" --backend wayland
```

Sanal KWin çıkışı, yazılımsal Qt çizimi ve aynı imleç yolu kullanılır. İşlem CPU kullanımı, RSS, açılış ve Qt kare aralığı ölçülür; bunlar fiziksel ekran sunumu veya GPU yürütme süresi değildir. Tam test koşusunda bu ölçümü eklemek için `PRIZMA_VERIFY_WAYLAND_PERF=1` kullan.

Linux Qt-only yerel önizleme ve tekrarlı ölçümler:

```bash
cmake -S . -B build-native -DPRIZMA_NATIVE_PREVIEW=ON
cmake --build build-native
python3 scripts/compare-panel-performance.py build-native/prizma-preview --host native --runs 3 > performance.json
```

`--host native-island` ada düzenini ölçer. İsteğe bağlı, önceden belirlenmiş bütçe ve ölçüm sınırları için [performans yöntemi](docs/PERFORMANCE.md). Donanım performansı iddiası değildir; yalnızca aynı test ortamındaki karşılaştırmalar anlamlıdır.

## Gerçek uygulamalar ve kalan fiziksel kontroller

Chrome, Firefox, Kate, OBS ve Konsole, gerçek uygulama ikilileriyle fakat geçici profiller ve yalnızca loopback ağı kullanılarak sınanabilir. Test bir tarayıcı hesabına giriş yapmaz, OBS yayını/kaydı başlatmaz. `stage`, doğrulama betiğinin çıktıda yazdığı dizinin altındaki geçici paket yoludur:

```bash
for provider in chrome firefox kate konsole; do
  unshare -Urn sh -c 'ip link set lo up && PYTHONDONTWRITEBYTECODE=1 python3 tests/live_provider_smoke.py "$@"' sh "$provider" "$stage"
done
unshare -Urn sh -c 'ip link set lo up && PYTHONDONTWRITEBYTECODE=1 python3 tests/live_provider_smoke.py "$@"' sh obs "$stage" --obs-probe "$build/island-services-test"
```

Bu isteğe bağlı kontroller için ilgili uygulamalar, Node.js, `ip`, `unshare` ve Kate/Konsole sorguları için `qdbus6` gerekir. Tarayıcı otomasyonunda [Firefox’un geçici uzantı yüklemesi](https://github.com/mozilla/extension-workshop/blob/master/src/content/documentation/develop/temporary-installation-in-firefox.md), [Chromium’un yerel DevTools uzantı yüklemesi](https://chromium.googlesource.com/chromium/src.git/%2B/225b2eaa7f23c33b7c4e30c1bfc58f1bd99cbe1c) kullanılır. Bu komutlar kurulu paneli veya kişisel profilleri değiştirmez.

| Ayrı kalan doğrulama | Denenecek iş |
| --- | --- |
| Fiziksel monitörler | USB-C → DisplayPort üzerinde dock’un tak-çıkar ve tam ekran davranışı gerçek ekranda doğrulandı. Profil önerisi ve pencere uyarlaması gerçek Prizma ile yalıtılmış Wayland çıkışlarında sınandı; fiziksel oturumda düzen taşınmadı. |
| Ayrı Chromium ikilisi | Chrome ve Firefox geçti; ayrı Chromium kurulumu sınanmadı. |
| AI sağlayıcıları | Gerçek Konsole sekmesi kimliğiyle seçildi; imzalı sağlayıcı hesabı veya gerçek AI sohbetini yeniden açma sınanmadı. Kişisel olmayan bir deneme oturumuyla doğrula. |
| Gerçek KDE performansı | Aynı ekran ve yenileme hızında `--perf-log` ile normal/hafif görünümü boşta ve sabit imleç hareketinde karşılaştır. Kare aralığı GPU çizim süresi değildir. |

Herhangi bir üretim oturumuna kurmadan önce ayrı önizleme ve test komutlarını kullan.

## İlham ve teşekkür

- **[Oriel](https://tryoriel.app/)**, Windows 11 için ücretli bir görev çubuğu, Başlat menüsü ve Alt+Tab uygulaması. Prizma’nın adası, hızlı paneli, Alt+Tab ekranı ve genel görünümü tasarlanırken ekran görüntüleri örnek alındı. Oriel’in kodu ya da dosyaları kullanılmadı; Prizma’daki karşılıkları KDE Plasma için baştan yazıldı.
- **[OpenTaskbar](https://github.com/alztrk/opentaskbar)** (MIT), Windows için macOS tarzı bir dock. Alt barın görünümü için incelendi, kodu alınmadı.

Prizma bağımsız bir projedir; bu projelerle bir bağı yoktur ve onlar tarafından desteklenmez.

## Temalar ve hızlı erişim

Ayarlar → Görünüm bölümünde Mor Ufuk, Kutup, Köz ve Nane, İnci ve Gece dahil 14 tema var. Windows ve Linux’ta alt bar ayarlarından **Uygulamalar ve durum ayrı adalarda** seçeneğini açabilirsin. macOS’ta temalar üst adaya uygulanır.

Başlat aramasında `tema kutup` yazıp Enter ile geçiş yap. `gh qt quick` GitHub’da, `yt kde plasma` YouTube’da arama açar. Pencereler görünümünde Alt+1…9 ile görünen sonuçlara geçebilirsin. Kartlar odaktayken Delete seçili pencereye kapatma isteği gönderir.

**Ana sayfa** sekmesi medya, sayaç, pano, görev, bildirim ve takvimi bir araya getirir. Ada açılış tercihlerinden seçilebilir. Örneğin `yarın 15:00 toplantı` yazınca tarih ve saat önizlenir. Tarihsiz metin görev olur. Posta sekmesi sistemin paylaştığı e-posta bildirimlerini listeler.

Görünüm ayarlarındaki **Tema kodunu kopyala** ile renk ve cam ayarlarını paylaşabilirsin. Kodu yapıştırıp uyguladığında önceki görünüme geri dönebilirsin. Barın kenar seçimi, ada düzeni ve orta tıklama davranışı kişisel kalır.

Ana sayfadaki GitHub sekmesi yalnızca **Etkinlik** düğmesine basınca veya Enter ile onaylayınca yazdığın kullanıcı adını GitHub’a gönderir. Herkese açık son 30 olayı listeler. Hesap parolası veya erişim belirteci istemez. Son başarılı sorgunun kullanıcı adı yerel ayarlara kaydedilir.

Windows ve Linux’ta Başlat aramasına `steam` ve oyun adını yazabilirsin. Arama yerel Steam kitaplıklarını okur. Uygulama simgesinin üzerinde bekleyip pencere önizlemesini başka bir konuma sürükleyebilirsin.

Prizma release availability is separate from system package updates. Source builds have no release server configured; no background polling or automatic installation. Release builders can configure a public HTTPS metadata endpoint and official release page as documented in [Release checklist](docs/RELEASE_CHECKLIST.md#optional-prizma-release-availability-metadata).

### Yerel ajan köprüsü (Linux)

`prizma-local-mcp` KDE/Linux paketiyle gelir ve isteğe bağlı Node.js 18+ gerektirir. Dinleyici ya da masaüstü işlemi başlatmadan `prizma-local-mcp --check-runtime` ile kontrol edebilirsin. Geliştirici ağacından çalışan önizlemelerde yalnız açıkça etkinleştirdiğin soket yolunu kopyala ve [yerel ajan bağlantı kılavuzunu](docs/LOCAL_AGENT_CONTROL.md) kullan. Windows/macOS'ta canlı bağlantı henüz sunulmaz.

Bildirim geçmişindeki **Okunmadı** filtresi yalnız Prizma'nın kesin kimlikli AI tamamlanma yanıtlarını gösterir; sağlayıcıya göre gruplar. Tek yanıtı veya aramaya uyan ertelenmemiş yanıtları okundu işaretlemek geçmişi silmez, OS/AI sağlayıcısının okunma durumunu değiştirmez. Bu durum oturumluk, özel/sunum modunda sıfırlanır. Uygulama bildirimlerindeki Yeni göstergesi yalnız son ziyaretten sonra gelen olayları belirtir.

Başlat aramasındaki `Dock saatini sola taşı` / `Move dock clock left` (ve sağa/right) yalnız genel dock grup sırası için inceleme açar: saat uygulamaların istenen tarafına alınır, diğer grupların göreli sırası ve ekrana özel yerleşimler korunur. Önizlemede önce/sonra, Uygula, Vazgeç ve Geri al bulunur; otomatik uygulama veya MCP dock komutu yoktur.
