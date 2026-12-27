# Medya adası

Medya sayfası tek bir ortak, duyarlı QML oynatıcıdır. KDE, Windows ve macOS aynı `ActivityPane.qml` görünümünü kullanır; hangi komutların geçerli olduğunu platformun mevcut medya oturumu bildirir.

- Kapak, parça adı ve sanatçı yan yana; taşıma düğmeleri metnin altında. Dar pencerede ve küçük sayfa / büyük yazı kombinasyonunda kapak ve düğme ölçüleri uyarlanır.
- Kapak renkleri kapalıyken tüm yazılar, seek, ses ve düğmeler seçili tema renklerini kullanır. Kapak renkleri açıkken okunaklı koyu renkli yüzey ve ona uyan ada başlığı, sekmeler, sözler ve dalga kullanılır.
- Oynatıcı seek destekliyorsa ilerleme konumu değiştirilebilir. Dalga mevcut ses ölçerinin gerçek örneklerinden gelir; azaltılmış hareket, duraklatma, sessizlik ve ölçüm yokluğunda düz bir ilerleme çizgisine döner.
- Süre ve konum bilinmiyorsa ilerleme uydurulmaz. Yalnızca toplam süre biliniyorsa toplam süre gösterilir; bilinmeyen alanlar açıklanır.
- Ses denetiminde yüzde ve mevcut ses servisine bağlı sessiz/aç düğmesi bulunur. Medya komutları aktif oynatıcıya gönderilir; desteklenmeyen komutlar kapalıdır.
- Sözler ve kapak renklendirmesi mevcut ayarlar olarak korunur. Tema, oynatıcının kabiliyetlerini değiştirmez.
