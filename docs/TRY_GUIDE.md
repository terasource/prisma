# Prizma'yı güvenli deneme — kısa kullanım yolu

Bu kılavuz geliştirme dalındaki özellikleri keşfetmek içindir. Kurulu paneli
yeniden başlatmak, otomatik kurulum veya gerçek masaüstü dosyalarını taşımak
gerekmez. Önce [README'deki Qt-only görsel denemeyi](../README.en.md#build-and-try)
kullan: `build-native/prizma-preview --try`. Bu ayrı örnek penceresi gerçek
uygulama, cihaz, pano veya hesap erişimi yapmaz. Aşağıdaki normal oturum
eylemleri, ancak yetenek destekliyse ve kullanıcı açıkça seçerse çalışır.

| Özellik | Normal Prizma oturumunda nasıl bulunur |
| --- | --- |
| Tema galerisi | Ayarlar → Görünüm → Topluluk temaları → Yerel örnek katalog. Önce karşılaştır, Ekle veya İptal; görünümü değiştirmek ayrı adımdır. |
| Widget paketi | Bugün/Genel görünüm → Widget paketleri. Örnek veri manifestini seç, önizle, ekle. CPU/RAM/pil/saat/odak; desteklenmeyen değer çizgi olarak kalır. |
| Masa grupları | Araçlar → Masa grupları → Pano. Açıkça seçilen dosya ve uygulama referanslarını grupla; her grup için liste/ikon ızgarası seç, kartı taşı/boyutlandır/daralt. Kaynak dosyalar taşınmaz. Yeni dosya kuralında öneri varsayılan; ayrı yerel otomatik mod onayı yalnız grup referansını ekler, durdur+geri al mümkündür. |
| Today | Pano üzerindeki Bugün sağ/sol/kapalı düğmesi, kart seçme, tutamaçtan sürükleme/oklarla sıralama ve açık Start/Pause/Resume. Başlat'ta `Günümü sağa ekle` komutu ayrı yerleşim önizlemesi açar. |
| Dock | Ayarlar → Görünüm: uygulamalar, durum, tray, saat grup sırası; seçilen monitörün kendi sırası veya global miras. Başlat’ta `dock saatini sola taşı` ayrı global karşılaştırma/Uygula/Geri al açar. |
| Birim dönüştürme | Başlat: `birim 5 km -> m`, `unit 1 MB -> Mbit`; sonucu Enter ile açıkça kopyala. |
| Pencere/profil | Pencereler veya Başlat'ta kayıtlı profil arama; kesin seçimi doğrula ve ayrı önizleme ekranında Uygula/İptal. |
| Notlar ve takvim | Notlarda Ctrl+F, etiket; Takvim → Yapılacaklar checklist ve açık silme geri alma. Takvimde Yerel/ICS kaynak filtresi, isteğe bağlı aynı gün bitiş saati ve gerçek zaman çakışması. Seçili görev kontrol listesinde Dışa aktar → Kopyala. |
| Mini araçlar | Araçlar → Dosya gezgini (seçilmiş klasör), Sistem → Süreç listesi (Linux; Windows ve macOS deneysel, normal yetki; macOS CPU yok; salt okunur). Dosya açma yalnız açıkça seçilen doğrulanmış sıradan dosyalar için. |
| Geçici raf | Dosyaları seç, tekli ayrıntı/önizleme veya çoklu referans kopyalama. PDF ilk sayfası yalnız QtPdf ile açık derleme seçeneğinde. |
| Yerel ajan | KDE'de Genel ayarlarında oturumluk opt-in MCP. Tema/Today ve yeni dosya kuralı uzantısını yalnız önizleme için ister; klasör/grup ve Start/Apply kullanıcıdadır. |
| Bildirimler | AI tamamlanmış yanıtları yerel Okunmamış filtresinde gör; tek veya eşleşenleri okundu işaretle, gerçek OS bildirimleri ve onaylar değişmez. |
| Tanı | Genel → Yetenekler veya Device Studio → Tanı; kişisel veri içermeyen durum özeti önce görünür, sonra kullanıcı kopyalar. |

Windows/macOS preview arayüzü ve gerçek API/donanım yetenekleri ayrı
doğrulanmalıdır. Linux'ta Qt-only binary varsayılan görsel denemenin dışında
gerçek KDE işlevi sağlamaz. Güncel kapsam ve test kayıtları [TODO.md](../TODO.md).
