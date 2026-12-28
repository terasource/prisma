# Prisma — izinli video indirme önizlemesi

Alt dock → İndirilenler → **Video indir**. Var olan dosya rafı varsayılan kalır;
video sayfası Look, PanelCard, PanelTextField ve PanelButton bileşenlerini kullanır.
Notch, mevcut temalar, global kısayollar ve compositor ayarları değişmez.

- Kaynağın indirme izni verdiği veya kullanıcının kendi oluşturduğu, korunan
  müzik içermeyen videolar için doğrudan HTTPS dosya URL'si gerekir. MP4 ve
  WebM desteklenir. YouTube/X gibi video paylaşım sayfası URL'leri,
  müzik indirme, DRM, oturum/çerez aktarımı ve erişim kısıtı aşma yok.
- Link veya pano arka planda okunmaz; Yapıştır düğmesi yalnız tek kullanıcı tıklamasıyla okur; yalnız açık kullanıcı eyleminde istek
  gönderilir. URL/log geçmişi tutulmaz. Kaynak isimleri güvenli ASCII dosya
  adıyla sınırlıdır; HTTP yönlendirmeleri, bilinmeyen uzunluk, 512 MiB üstü
  yanıt, hatalı MIME ve temel container imzası reddedilir. İmza kontrolü
  video codec'i, telif veya oynatılabilirlik doğrulaması değildir.
- Bir aktarım; 128 KiB network tamponu, 64 KiB dosya yazma parçaları,
  en fazla yaklaşık %1 hassasiyetle UI ilerlemesi, 30 saniye bağlantı
  hareketsizliği ve 10 dakika toplam süre sınırı. Aktif aktarım popover
  kapanınca devam eder. İptal düğmesi tekrar aynı sayfadan ulaşılabilir.
- Dosya sisteminin İndirilenler konumuna geçici dosya yazılır, tamamlanmadan
  normal dosya adına taşınmaz; mevcut dosya/symlink üzerine yazılmaz.
  Hatalı/iptal edilen aktarım geçici dosyası silinir. Uygulama çökmesi veya
  zorla sonlandırılması sonrasında .part kalabilir, otomatik çalıştırılmaz.
- Safe mode, --try, check/snapshot ve gerçek masaüstü olmayan test hostu
  devre dışı. Mahremiyet veya sunum modu aktif aktarımı durdurur ve URL
  formunu kapatır. Başka profil veya tema seçilmesi transfer başlatmaz.
- Qt ortak servis KDE, deneysel Linux shell, Windows ve macOS gerçek
  hostlarına bağlanır. Fiziksel cihaz testleri ayrı gereklidir.

## Doğrulama

`ctest -R '^video-download$' --output-on-failure` sentetik QNetworkReply ile
açık izin, doğrudan HTTPS, MIME ve imza, kısmi/çok büyük dosya, yönlendirme,
iptal, mahremiyet, var olan dosya ve transfer sırasında çakışmayı sınar.
`python tests/video_download_tls_test.py /path/to/video-download-test`
isteğe bağlı yerel TLS smoke testi; FFmpeg ile kendi sessiz test videosunu
üretip sadece loopback üzerinden aktarır, dışarıdan video indirmez.
`python tests/panel_ui.py PanelTest.test_video_download_is_opt_in_and_keeps_downloads_default PanelTest.test_downloads_open_and_go_to_the_trash`
gerçek QML düğmelerini ve dock yerel açılır panelini sentetik provider ile sınar.
