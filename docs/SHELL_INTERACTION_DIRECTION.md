# Prisma · yüzey ve ekran denetimi yönü

29 Aralık 2026'da Alp'ın onayladığı ürün yönü. 105 saniyelik arkadaş karşılaştırması, üst notch'ta çok sayfa açılması ve alt tıklamanın uzağa taşınması (yaklaşık 00:35–00:50), referanstaki yerel hızlı denetim (01:05), ayrı bildirim merkezi (01:21–01:35) ve dashboard (01:41) için başlangıç gözlemi. Referans bir görsel davranış örneğidir; kod, varlık veya ayar kopyalamayı gerektirmez.

## Sıralı hedefler

1. **Notch = kısa bakış alanı.** Medya/fokus/durum kapsülleri, kısa özet ve isteğe bağlı üstten başlayan panel erişimi devam eder. Üst notch her dock tıklamasının hedefi olmaz.
2. **Dock = yakın eylem.** Açılan küçük yüzey tetikleyicinin merkezine yakın ve doğru ekran kenarında, ters yönde açılır. Gerçek ekran geometrisinde kalmalı; aynı canlı provider ve izinleri kullanmalı. Tek tık aç/kapat, iç tık açık tutar, dış tık/Esc kapatır; aynı ekran ve geçerli anchor kaybolduğunda kapanır. Modül gizlenme/overflow/top-bottom değişiminde yetim yüzey bırakmaz.
3. **Sağ kenar = bildirimler.** Ayrı bölgeye geldiğinde hangi uygulamanın açıldığı açıkça belirtilir. Grup ve tekil eylemler aynı bildirim sağlayıcısından, privacy/presentation ve focus politikalarına uyarak yürür. Notch'taki özet bir ikinci veri kopyası değildir. Gerçek sağlayıcı yoksa işlev açıkça kullanılamaz; görsel örnek gerçek bildirim gibi sunulmaz.
4. **Hareket = aynı dil.** Ortak Look süre/easing ve yön, kısa giriş/çıkış; herhangi bir kapatma animasyonunda eski hitbox/odak tutulmaz. Reduced-motion ve hafif mod önceliklidir. Arkaplan zamanlayıcısı veya sürekli efekt ancak mevcut özellik gerektirirse; gerçek render ölçümü son kabulde.
5. **Gerçek ekran denetimi.** Doğrulanmış API, aktif oturum ve ekran/connector kimliği; yalnız açık eylemde yazma; readback, yetki/servis/hotplug hatası ayrımı. Yazılım karartma penceresi gerçek donanım parlaklığı ya da compositor gece ışığı değildir. Destek matrisi ve fixture/gerçek cihaz testleri ayrı raporlanır.

## Stil

Varsayılan görünüm Klasik kalır. İsteğe bağlı **Piksel** teması mevcut token şemasına özgün, mat koyu yeşil ve açık vurgu paleti, keskin blok kartlar ve kapalı efektler ekler; bu retro/piksel esintili preset, sprite/pixel-font paketi değildir. Kullanıcı fontu, dock geometrisi, ölçek, kısayollar ve hareket tercihleri aynı kurallara tabidir. UI'da tema adına göre özel işlev dallanması yok. Mevcut tema galerisi seçimi ve geri alma yolu kullanılır.

## Mimari sınırlar

- Ortak Qt Quick görünümü, C++ servis sınırı ve var olan platform adaptörleri korunur; aynı veri için ayrı polling/timer değil ortak model.
- `--try` sample-only ve non-invasive kalır: gerçek aygıt/uygulama erişimi yok. Pencereli örnek görünüm native layer-shell/monitor davranışı kanıtı değildir.
- Fiziksel host davranışı test edilmedikçe platform paritesi ilan edilmez. KDE ayrı olgun backend; Hyprland/Sway ve XFCE/Cinnamon/GNOME Xorg önizleme backend'leri; GNOME Wayland hâlâ yalnız görsel örnek (db9814b, üç hosted CI sonucu ve shell artifact bütünlüğü doğrulandı).
- Tam native Linux shell ileride değerlendirilecek bağımsız hedef. Ayrı/isteğe bağlı oturum, kurtarma ve uninstall planı olmadan mevcut sistem kabuğunu değiştirmeyiz. Windows/macOS companion davranışı bundan bağımsızdır.

Takip: TODO P1-18, P1-19, P1-20, P2-05a, P1-21, P3-12. Bu kabul hedefleri tamamlanmış özellik iddiası değildir.
