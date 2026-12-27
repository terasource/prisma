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
