# Medya adası

Medya sayfası tek bir ortak, duyarlı QML oynatıcıdır. KDE, Windows ve macOS aynı `ActivityPane.qml` görünümünü kullanır; hangi komutların geçerli olduğunu platformun mevcut medya oturumu bildirir.

- Kapak, parça adı ve sanatçı yan yana; taşıma düğmeleri metnin altında. Dar pencerede ve küçük sayfa / büyük yazı kombinasyonunda kapak ve düğme ölçüleri uyarlanır.
- Kapak renkleri kapalıyken tüm yazılar, seek, ses ve düğmeler seçili tema renklerini kullanır. Kapak renkleri açıkken okunaklı koyu renkli yüzey ve ona uyan ada başlığı, sekmeler, sözler ve dalga kullanılır.
- Oynatıcı seek destekliyorsa ilerleme konumu değiştirilebilir. Dalga mevcut ses ölçerinin gerçek örneklerinden gelir; azaltılmış hareket, duraklatma, sessizlik ve ölçüm yokluğunda düz bir ilerleme çizgisine döner.
- Süre ve konum bilinmiyorsa ilerleme uydurulmaz. Yalnızca toplam süre biliniyorsa toplam süre gösterilir; bilinmeyen alanlar açıklanır.
- Ses denetiminde yüzde ve mevcut ses servisine bağlı sessiz/aç düğmesi bulunur. Medya komutları aktif oynatıcıya gönderilir; desteklenmeyen komutlar kapalıdır.
- Sözler ve kapak renklendirmesi mevcut ayarlar olarak korunur. Tema, oynatıcının kabiliyetlerini değiştirmez.

## Kaynak seçimi ve doğrulanmış seek

KDE'de mevcut MPRIS keşfi en çok 64 hizmeti değerlendirir; yalnızca doğrulanmış
yanıt veren oturumlar medya kaynakları menüsünde yer alır. Birden fazla kaynak
varken Otomatik veya belirli bir oynatıcı seçilebilir. Otomatik mod önce halen
çalan mevcut oturumu, sonra başka çalan oturumu tercih eder. Açıkça seçilen kaynak
duraklasa bile korunur. Ayrılırsa aynı hizmet adını alan yeni süreç veya başka
oynatıcı kendiliğinden etkinleşmez; kullanıcı Otomatik ya da başka kaynak seçer.
Seçim oturumluk olup ayarlara kaydedilmez.

MPRIS hizmetinin benzersiz DBus sahibi önce çözülür; veri sorguları ve taşıma
komutları bu benzersiz adrese gönderilir, hizmet otomatik başlatılmaz.
Kaynak listesi uygulama/oynatıcı adı gösterir; gizlilik/sunumda menü bulunmaz.
Farklı tarayıcı oturumları artık genel olarak silinmez ve parça başlığına bakılarak
başka oturumun kapak/sanatçı verisi ödünç alınmaz.

Seek için sağlayıcının kabiliyeti, pozitif süre, geçerli konum ve mevcut gerçek
parça kimliği gerekir. Başarısız ya da henüz raporlanmamış değişiklikte tahminî
yeni konum yazılmaz. Bir sürükleme başladığında kaynak/parça kimliği sabitlenir;
sürükleme sırasında kaynak değişirse bırakış başka oynatıcıya seek göndermez.
Windows/macOS hâlâ mevcut native tek-oturum arayüzlerini kullanır; çoklu oturum
seçimi MPRIS'e özgüdür. Native canlı davranış bu değişiklikle doğrulanmış değildir.
Doğrulama yalnızca özel DBus oturumundaki sahte uç noktalar ve çevrimdışı Qt
arayüz fixture'larından yapılır.
