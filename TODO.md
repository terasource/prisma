# Prizma yol haritası

Prizma’yı ortak bir tema ve ayarlar altında çalışan bir masaüstü araçları paketine dönüştürmek istiyoruz. İlk genişleme Windows’ta başlayacak. Linux’ta ada ve dock, macOS’ta yalnızca üst ada kapsamı korunacak.

## Önce performans

- [ ] Mevcut sürümün açılış süresini, boşta CPU ve RAM kullanımını, uygulama kapanışından dock güncellemesine kadar geçen süreyi ve animasyonlarda kaçırılan kareleri ölç.
- [ ] Pencere, ses ve cihaz değişikliklerini mümkün olduğunda olaylardan izle. Sık sorgulamaları azalt, yavaş donanım işlemlerini arayüzden ayır.
- [ ] Her modülü ayrı açıp kapatılabilir yap. Kapalı modüllerin zamanlayıcılarını ve arka plan işlerini durdur.
- [ ] Aynı donanımda boşta, oyun sırasında ve çok sayıda pencere açıkken ölçümleri tekrarla. İlk sonuçlara göre performans sınırları belirle ve sürümler arasındaki farkları otomatik raporla.

## Windows genelinde ortak tema

- [ ] Renk, yazı, simge, köşe, boşluk ve hareket ayarlarını tek tema tanımında topla. İlk olarak ada, dock ve sağ tık menülerine uygula.
- [ ] **Dosya Gezgini** için gezinme çubuğu, klasör görünümü ve sağ tık menüsünü aynı temayla prototiple. Büyük klasörlerde açılış ve kaydırma hızını ölç.
- [ ] **Görev Yöneticisi** için süreç listesi, arama, sıralama ve CPU, bellek, disk ve ağ grafiklerini ortak temayla prototiple. Ekran kapalıyken veri toplama maliyetini ölç.
- [ ] Başlat menüsü, hızlı ayarlar, bildirimler ve pencere başlıklarını sonraki tema adayları olarak değerlendir.
- [ ] Her bileşende Windows’un desteklediği özelleştirmeleri araştır. Gerekirse ayrı bir Prizma arayüzü dene. Kullanıcının her bileşeni tek başına varsayılan görünümüne döndürebildiğini doğrula.

## Refract videosu ve [Smooth](https://github.com/fursonek/smooth) karşılaştırması

İlk sürümde amaç günlük kullanımı hızlandırmak. Aynı işi yapan mevcut Prizma panellerini genişletelim. macOS’ta Dock ve sistem kısayolları kullanıcıda kalsın.

| İş | Windows ve Linux | macOS |
| --- | --- | --- |
| Mor Ufuk, Kutup, Köz, Nane, İnci, Gece ve Hale | Eklendi | Ada ayarlarına eklendi |
| Uygulama ve durum adalarını ayırma | İsteğe bağlı eklendi | Alt bar yok |
| Tema arama, GitHub ve YouTube komutları | Başlat aramasına eklendi | Başlat yok |
| Numarayla pencere seçme ve kapatma | Pencereler görünümüne eklendi | Sistem geçişi korunuyor |

Ayrıntılı üç kaynak karşılaştırması, platform kısıtları ve sıralı uygulama: [REFERANS_PARITE.md](docs/REFERANS_PARITE.md).

### Eklenen işlevler

- [x] Hale: dairesel ses/parlaklık göstergesi, gerçek yatay slider, eksik aygıt için — ve ortak QML tema sözleşmesi.
- [x] Açık İnci ve koyu Gece paletleri, görünüm kodu paylaşımı ve geri alma.
- [x] Ortak ana sayfada medya, odak, pano, görev, bildirim, posta bildirimleri ve haftalık takvim.
- [x] Takvime Türkçe ve İngilizce tek cümleyle etkinlik ekleme ve kayıt öncesi tarih önizlemesi.
- [x] Kullanıcının isteğiyle GitHub hesabının son 30 herkese açık olayını listeleme.
- [x] Üst ve alt kenar seçimi, gruplu ada görünümü, orta tık davranışı ve önizlemeden medya denetimi.
- [x] Yerel Steam kitaplıklarında arama, önizlemeyi başka ekrana sürükleme ve ekran görüntüsünü adadan taşıma.
- [x] İsteğe bağlı ada bildirimleri ve kullanıcı tıklayarak doğrulama kodunu kopyalama.

### Görünüm ve düzen

- [ ] Açık ve koyu duvar kâğıtları üzerinde kontrastı test et.
- [x] KDE ana ekran duvar kâğıdından isteğe bağlı, kontrast koruyan vurgu rengi; manuel renk öncelikli.
- [ ] Ekran başına ve native Windows/macOS duvar kâğıdı kaynakları.
- [x] Veriye dayalı topluluk tema paketi: yerel dosya/kod ekleme, önizleme, galeri, arama, dışa aktarma ve kaldırma. [Tema paketi kılavuzu](docs/THEME_PACKS.md).
- [ ] Çevrimiçi topluluk galerisi, isteğe bağlı güncelleme ve paket katkı süreci (kod çalıştırmaz).
- [x] 13 durum okumasını Shift-sürükle, Shift+ok veya sağ menü ile sırala; kaydet ve gizlenenleri koru.
- [ ] Saat ve uygulama ada grupları; kamera boşluğu, açılır paneller, fiziksel çoklu ekran sınırları.
- [ ] Hareketi azalt ayarına uyan basma, açılma, kenardan belirme ve canlı ses dalgası efektleri ekle.

### Günlük kullanım

- [ ] Pencere taşıma sırasında Esc ile iptali farklı pencere yöneticilerinde doğrula.
- [x] Geçici dosya rafı, pin, süre, sürükleme ve özel mod. [Belge](docs/TEMPORARY_STASH.md).
- [ ] Dosya, pano ve ekran görüntüsünü adadan sürüklemeyi üç gerçek platformda doğrula.
- [ ] Başlat aramasına ayrıntılı sistem ayarlarını ekle. Sistem kısayollarını tek tek geri verme ve kurmadan deneme seçeneklerini sun.
- [ ] İsteğe bağlı oturum geri yüklemesi için kapanış öncesi açık uygulamaları göster. Belge ve tarayıcı verilerini izinsiz kaydetme.
- [ ] Birleşik e-posta kutusu, telefon bildirimlerine yanıt ve çağrı denetimleri için sağlayıcı ve platform izinlerini incele. Hesap bağlantısı varsayılan olarak kapalı olsun.
- [ ] Şarkı sözleri, notlar, pano araması, bildirimler, zamanlayıcı ve ekran görüntüsü düzenleyicisinin portlar arasındaki farklarını kapat.
- [x] Opt-in yerel JSON AI limit kaynağı, birden çok hesap ve tüm limit pencereleri. [Belge](docs/AI_LIMIT_FEED.md).
- [ ] Gerçek sağlayıcı hesapları, HTTPS feed, GitHub etkinliği, ekran süresi ve ajan bildirimlerini ayrı açılabilir bileşenlere dönüştür.

### Açık kaynak yayını

- [ ] Proje lisansını seç, bağımlılık ve varlık lisanslarını listele. Smooth kodu veya görselleri bu çalışmaya aktarılmadı.
- [ ] Windows’ta güvenli deneme ve kabuğu geri yükleme akışını çökme senaryosuyla test et. Linux ve macOS için kurulum ve kaldırmayı belgele.
- [ ] Her platform için kısa demo ve test paketi yayımla. Gönüllü geri bildirimle kurulum başarısını, bir hafta sonra kullanımı ve en çok kapatılan modülleri değerlendir.

## 27 Aralık — ikinci tur teslim ve açık işler

- [x] Yerel tema paketi üretici + doğrulama CLI, yapısal galeri, yerel halka/çubuk stili, kompakt gezinme ve cam kontrastı.
- [x] Dock taraf değişimi, ekran filtresi, tray pin/taşma, ekran süresi/disk, destekli masaüstü togglesı.
- [x] Güvenli KDE çalışma alanı devamı ve seçerek döşeme; native döşeme salt okunur önizleme.
- [x] AI HTTPS/local JSON ve multi-agent durum feed, muhafazakâr T3 tahmin; hassas verileri göstermeme.
- [x] Pano filtre/pin, ekran görüntüsü yakalama/editör, yerel ICS tekrarları, bildirim ve posta etkinliği, allowlist sistem ayarları.
- [x] Native deneme/kurtarma, opt-in sürüm bilgisi, CI tanımları, benchmark raporu.
- [ ] Son birleşik kaynak doğrulaması (oyun sırasında ertelendi); doğrudan gerçek Windows/macOS ve farklı Linux compositor/hardware testleri.
- [ ] Ekran başına duvar kâğıdı ve ada düzeni, platformlar arası canlı önizleme ve güvenli tuş/kurulum uçları.
- [ ] Gerçek sağlayıcı kimliği/oturum rotası, isteğe bağlı posta/telefon entegrasyonları, topluluk tema kataloğu.
- [ ] Lisans/varlık incelemesi, imzalı dağıtım, gönüllü beta. Yayın yapılmadı.

Referansların ayrıntılı güncel paritesi ve test sınırları: [REFERANS_PARITE.md](docs/REFERANS_PARITE.md).
