# Pano · Clipboard

Ortak pano sayfasında türleri (tümü, bağlantı, görsel, metin/kod, dosya/yol, renk) ayrı süzün. Arama seçili türü korur; dar panelde türler erişilebilir ikonlara dönüşür.

- Oklar: öğe seçimi; Ctrl+Tab / Ctrl+Shift+Tab: tür değiştir; Ctrl+1…9: numaralı öğe.
- KDE Klipper (varsayılan): Enter yapıştırmayı dener, Ctrl+Enter yalnızca kopyalar. Klipper'dan alınan metin yolunu gerçek bir dosya MIME türüymüş gibi dönüştürmez. KDE'nin kendi pano geçmişini yönetmez veya silmez.
- Ortak Prizma geçmişi: Windows/macOS'ta kullanılabilir; KDE'de saat simgeli **Prizma oturum geçmişini aç** düğmesiyle isteğe bağlı açılır. 30 öğe / ayarlanan dakika, yalnız RAM'de; otomatik yapıştırma varsayılmaz. Enter ve Ctrl+Enter panoya kopyalar. Gerçek yerel MIME dosya listeleri aynı URI listesi olarak geri yüklenir; düz metin olarak kopyalanan dosya yolu düz metin kalır.
- Ortak geçmişte Ctrl+P veya iğne düğmesi bir öğeyi oturum sonuna kadar sabitler; tekrar basınca süre yeniden başlar. Sabitlenenler yine 30 öğe / görüntü bellek sınırına tabidir; yer kalmazsa yeni öğe atlanır. Diskte geçmiş tutulmaz.
- Ayar simgesi geçmiş süresi, elle okuma, silme ve kayıtlı metin parçalarına erişim sağlar. Ortak geçmiş kapatılınca Prizma geçmişi temizlenir; normal pano değiştirilmez.
- Özel pano ve sunum modu ortak geçmişi (sabitlenenler dahil) siler, yeni okumaları ve geri yüklemeleri engeller. Klipper için Prizma'nın bellek önbelleği ve bekleyen asenkron sonuçlar atılır; gizlilik sonrasında eski sonuç geri dönmez. Klipper'ın kendi geçmiş politikası KDE'ye aittir.
- Prizma, işletim sistemi işaretli parola yöneticisi verilerini (desteklenen MIME işaretleri) geçmişe almaz. Her uygulamanın gizli içeriği işaretleyeceği varsayılmaz; özel pano modunu hassas kopyalama öncesinde açın.

Doğrulama: offscreen Qt fixture dosya MIME, renk/bağlantı ayrımı, sabitleme, süre, kapasite ve özel modu; ayrı D-Bus Klipper fixture gecikmeli yanıtların kapanış/gizlilikte atılmasını; QML fixture tür geçişlerini, klavye sabitleme/kopyalamayı ve Klipper'a dönüşü sınar. Windows/macOS'ta gerçek uygulamalardan pano alma ve Linux Wayland odak izinleri canlı masaüstü testi gerektirir.
