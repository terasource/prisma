# Prisma — görünümden bağımsız yerleşim yönü

Alp'ın 29 Aralık 2026 isteği: PixelPerch videosu, eski `clone.zip`,
Refract videosu ve [Smooth](https://github.com/fursonek/smooth) içindeki
yerleşim fikirlerini Prismaya uyarlamak; Liquid Glass'ı herhangi bir yerleşimde
kullanılabilir ayrı görünüm olarak sunmak. Kaynak ekran görüntülerindeki
özel içerik ve üçüncü taraf görsel varlıklar taşınmaz. Smooth GPL-3.0
kaynak kodu kopyalanmaz; referans alınan şey işlev ve düzen fikridir.

## Gözlenen referanslar

| Kaynak | Gözlem | Prisma'da hedef |
|---|---|---|
| Clone ekran görüntüsü arşivi | Üstten açılan siyah ada, tek sıra sekme; medya, hızlı ayar, pano, çalışma alanı; alt dock | Klasik görünüm ve yerleşim mevcut kullanıcıya ait tercihlerle kalır |
| PixelPerch, 00:01–03 | Saat ve medya üstte, uygulama ızgarası ve son dosyalar yan yana | Workspace başlat ekranı; gerçek kaynaklar ve dar ekran geri dönüşü |
| PixelPerch, 00:04–09 | Anında filtreli arama; merkezi seçili büyük pencere kartı | Mevcut arama komut paletini koru; seçilebilir kart-karusel Alt+Tab deneyi sonra, her platform ayrı |
| PixelPerch, 00:10–15 | Üstte kapalı halde saat/kısa tarih; takvimde büyük seçili gün ve ay grid'i; doğal dilde hatırlatma | Gizli notch açma kapsülünde saat/tarih ve responsive takvim; mevcut doğrulamalı hatırlatma hizmeti |
| Refract, yaklaşık 00:00–25 | Dar uzun dashboard, medya, odak, görev, sistem ve cihaz kartları | Refract yerleşimi; yerel dock dashboard ve kompakt sekmeler |
| Refract, yaklaşık 01:05–01:15 | Ay grid'i solda, seçili tarih/görev sağda; büyük medya kapağı | Takvim yönü ve medya paneli için tercih; gerçek medya kaynağı |
| Smooth | Sıralanabilir, ortalanmış ayrık dock adaları ve yakın açılan paneller | Ayrık ada yerleşimi; mevcut per-output/anchor, focus ve gizleme kuralları |

## Ayrım

- **Yerleşim**: bileşen grupları, konum, boyut, panel hiyerarşisi ve yoğunluk.
  Default/Klasik eski kullanıcı davranışını korur; Notch düzeni arşivdeki klasik ada yapısını açıkça seçer; diğer seçenekler
  temanın renk ve malzeme seçimini değiştirmez.
- **Tema/malzeme**: renk paleti, yazı, kenar, gölge, yüzey ve hareket dili.
  Liquid Glass yalnız desteklenen blur / sınırlı parlak kenar katmanları;
  gerçek platform optik kırınımı veya her compositor'da backdrop blur iddiası yok.
  Hafif/safe/presentation kipleri ve kontrast önceliklidir.
- Her şey aynı servislerden: saat, medya, görevler, profil ve pencere kaynakları.
  Aynı veri için ikinci sürekli timer/polling veya ayrı gizli durum yok.
  Kullanıcı ayarları ve per-output override'ları korunur; değiştirme/geri dönüş açık.

## Sonraki görsel dilimler

1. **Kısmi:** Workspace seçildiğinde KDE KWin opt-in merkez kart + komşu canlı önizlemeler (ayrı resource, varsayılan çizim byte-identical; özel KWin testi geçti). Diğer hostlar için:
   grafik maliyetini, klavye sırasını, exact window ID'yi ve küçük ekranı test et.
   KDE KWin renderer zaten canlı pencere önizlemesi sunuyor; Windows/macOS ve
   diğer compositor'larda destek doğrulanmadan sistem kısayolunu değiştirme.
2. Refract'in medya için ayrı dikey kapağı ve hızlı ayarlardaki yoğunluk:
   tüm sayfalar açıldığında doğru odak/mask; kaynak kontrolüyle aynı session.
3. Başlat son kullanılanlar için gerçek provider yoksa örnek satır gösterme;
   özel/sunum modunda dosya başlıkları gizli. Arama zaten yerel dosya, ayar,
   komut, hesap ve uygulama sonuçlarını biliyor, yeni sahte arama motoru yok.
4. Gerçek sistem görünmeden başka uygulamanın UI'sını/şifresini okumak veya
   compositor'ı değiştirmek yok. Layout seçici ve bütün yüzeyler test edilebilir,
   fiziksel ekran kabulü ayrı.

## Uygulanan seçenekler

- Klasik (mevcut ayarları korur), Notch düzeni (arşivdeki ikon sırası ve kompakt overview), Kompakt şerit, Çalışma alanı (PixelPerch), Yüzen adalar (Smooth), Sağ pano (Refract). Önizleme kartları aynı seçili renk temasını kullanır. Workspace başlatıcı gerçek dock anchor üzerinden açılır; Refract saat tıklaması dashboard/focus/takvim aile popup’ına gider.
- Takvim seçili gün/agenda ve ay ızgarası, açık hatırlatma önizlemesi; Refract geniş görünümde yalnız kolon sırası ters. Kapalı notch yalnızca hover göstergesinde saat ve kısa tarih; açılan normal ada ve uyarı/medya yüksekliği eskisi gibi, ortak locale ve saat ayarları kullanılır.
- Akışkan cam ayrı, isteğe bağlı malzeme; KDE desteği yoksa veya hafif modda okunabilir opak düşüş. Ekran kartlarının fiziksel ve tüm DPI kabulü hâlâ ayrıca yapılmalıdır.

## 29 Aralık 2026 — ölçüme dayalı ikinci uyarlama

Görünüm ve düzen ayrımı korunarak mevcut bileşenler yeniden yerleştirildi. Aşağıdaki ölçüler 1280×720 veya kaynak görseldeki normal ölçekli referans hedefleridir; gerçek panel ekran, ölçek, erişilebilir metin boyutu ve kullanıcı override'larıyla clamp edilir. Test görüntülerinde kişisel veri yerine fixture, kendi simgelerimiz ve renk temamız kullanılır. Bu nedenle kompozisyon referansa yaklaşır; birebir ekran pikseli veya ticari uygulamanın tüm özellikleri iddiası yoktur.

| Yerleşim | Ölçülü bileşim | Korunan işlevler |
|---|---|---|
| Workspace / PixelPerch | 764×370 üst takvim; yaklaşık 290 px gündem solda, ay sağda; 1100×66 dock; 726×538 dock Start, iki sütun ve alt arama. Opt-in KDE karusel: seçili kart ekran genişliğinin ~42.5%'i, komşular kenarda kırpılır. | Mevcut ay/gündem/ICS/hatırlatma ve yerel arama, medya, pinler; dar ekranda erişilebilir capsule nav. Mevcut KDE switcher tercihini zorla değiştirmez. |
| Notch / Clone | ~400 px dış genişlik; 2×2 overview, iki dikey slider + 3×2 kontrol, sol kapak + sağ medya, 3 sütun site; bildirim, pano, raf, telefon/çağrı ve kayıt için kompakt ayrı sayfalar. Alt dock durum adaları önce, tarih/saat yatay. | Kendi bildirim grupları, arama/snooze, pano gizlilik, gerçek KDE Connect aygıt durumu ve gerçek kayıt desteği; dar/geniş metin scroll/overflow. |
| Smooth | Ayrık dock pill'leri, kaynak/memory/date sistem grupları; 384×458 sistem kontrolleri; 455×795 hedefli Home (yüksekliğe göre clamp), 638×605 dock Start. | Gerçek medya/odak/takvim, görev/clipboard/bildirim segmenti, pin/recent/app rafı; paylaşılmış veri kaynaklarının ömrü özel/sunum/close sınırında korunur. |
| Refract | Apps/media/status ayrı dock grubu ve saat; sağ dashboard geniş medya, odak/görev eş kartları, metrik halka, gerçek aygıt satırı; dock'a bağlı Glow kadranları ve ay-solda gündem-sağda takvim. | Gerçek volume/brightness erişimi ve platform durumları, scroll ile tüm eylemler, olmayan aygıt/bağlantı özellikleri uydurulmaz. |

Tema seçimleri zorlanmaz. Örneğin koyu, sade bir referans için Klasik temasını seçmek büyük halo ve dekorları azaltır; Liquid Glass ayrı görünüm olarak kullanılabilir. Per-output görünüm ve açık kullanıcı override'ları kendi önceliğini sürdürür.

Gerçek compositor testlerini offscreen QML geometrisiyle karıştırmamak gerekir. KDE'nin özel KWin/D-Bus senaryoları ayrı, Windows/macOS host CI ise fiziksel cihaz testi değildir. `scripts/verify-local.sh` içinde özel KWin senaryoları `PRIZMA_VERIFY_KWIN=1` ile çalışır. Yeni medya dwell ve dock'tan yazma aktarımı testleri de bu kapıya dâhildir.

### 29 Aralık takip: gerçek giriş noktaları

Yerleşim seçicisi referans adlarını (PixelPerch, Smooth, Refract, Clone)
ve ilgili açılış rotasını ayrı yazar. Refract'te Prisma Start artık eski
QuickCard yerine referanstaki kompakt, üst aramalı uygulama ızgarasını
açar; saat dashboard/takvim/odak, ses halka ayarlarına gider. Aynı tema
token'ları kullanılır; üstteki Prisma adası genel hover ile desteklenir.
Start ve dashboard ayrı işlevlerdir; aynı eski dashboard iki kez
açılmaz. [11:15 takip doğrulaması](QA_2026-12-29.md).
