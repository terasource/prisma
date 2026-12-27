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
| Widget paketi | Bugün/Genel görünüm → Widget paketleri. Örnek veri manifestini seç, önizle, ekle. CPU/RAM/pil/saat/odak, disk ve geçerli ağ hızı; desteklenmeyen veya eski değer çizgi olarak kalır. Paket sırasını düzenleyebilirsin. |
| Masa grupları | Araçlar → Masa grupları → Pano. Açıkça seçilen dosya ve uygulama referanslarını grupla; geçici gizleme yalnız kart görünümünü etkiler, kaynakları silmez; her grup için liste/ikon ızgarası seç, kartı taşı/boyutlandır/daralt. Kaynak dosyalar taşınmaz. Yeni dosya kuralında öneri varsayılan; ayrı yerel otomatik mod onayı yalnız grup referansını ekler, durdur+geri al mümkündür. |
| Today | Ada ayarlarında dört yerleşik kartı tek tek gizle/geri getir; bildirim erişimi kalır. Pano üzerindeki Bugün sağ/sol/kapalı düğmesi, kart seçme; yoğunluk, varsa ekran süresi ve 7 günlük ajanda; tutamaçtan sürükleme/oklarla sıralama ve açık Start/Pause/Resume. Başlat'ta `Günümü sağa ekle` komutu ayrı yerleşim önizlemesi açar. |
| Dock | Ayarlar → Görünüm: uygulamalar, durum, tray, saat grup sırası; seçilen monitörün kendi sırası, kenarı ve hizası veya global miras; diğer bir uygun dock görünür kaldığı sürece o ekrandaki dock ayrı gizlenebilir. Başlat’ta `dock saatini sola taşı` ayrı global karşılaştırma/Uygula/Geri al açar. |
| Birim dönüştürme | Başlat: `birim 5 km -> m`, `unit 1 MB -> Mbit`; sonucu Enter ile açıkça kopyala. |
| Pencere/profil | Pencereler veya Başlat'ta kayıtlı profil arama; kesin seçimi doğrula ve ayrı önizleme ekranında Uygula/İptal. |
| Notlar ve takvim | Notlarda Ctrl+F, etiket; Takvim → Yapılacaklar checklist ve açık silme geri alma. Takvimde Yerel/ICS kaynak filtresi, isteğe bağlı aynı gün bitiş saati ve gerçek zaman çakışması. Göreve isteğe bağlı tarih, filtre, alt görev sırası ve başlık düzenleme; seçili görev kontrol listesinde Dışa aktar → Kopyala. Yerel etkinliği düzenle; ICS dış kaynağı değiştirilmez. |
| Mini araçlar | Araçlar → Dosya gezgini (seçilmiş klasör), Sistem → Süreç listesi (Linux; Windows ve macOS deneysel, normal yetki; macOS CPU yalnız kaynak kodu denetlenmiş yerel saat/sürümde, fiziksel doğrulama bekliyor; salt okunur). Dosya açma yalnız açıkça seçilen doğrulanmış sıradan dosyalar için. |
| Geçici raf | Dosyaları seç, tekli ayrıntı/önizleme veya çoklu referans kopyalama. PDF ilk sayfası yalnız QtPdf ile açık derleme seçeneğinde. |
| Yerel ajan | KDE'de Genel ayarlarında oturumluk opt-in MCP. Tema/Today ve yeni dosya kuralı uzantısını yalnız önizleme için ister; klasör/grup ve Start/Apply kullanıcıdadır. |
| Bildirimler | AI tamamlanmış yanıtları yerel Okunmamış filtresinde gör; tercihe bağlı sessiz saatler yalnız AI tamamlanma uyarısını bastırır, onayları değil; tek veya eşleşenleri okundu işaretle, gerçek OS bildirimleri ve onaylar değişmez. |
| Tanı | Genel → Yetenekler veya Device Studio → Tanı; kişisel veri içermeyen durum özeti önce görünür, sonra kullanıcı kopyalar. |

Windows/macOS preview arayüzü ve gerçek API/donanım yetenekleri ayrı
doğrulanmalıdır. Linux'ta Qt-only binary varsayılan görsel denemenin dışında
gerçek KDE işlevi sağlamaz. Güncel kapsam ve test kayıtları [TODO.md](../TODO.md).
