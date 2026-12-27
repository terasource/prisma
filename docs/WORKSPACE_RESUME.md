# Oturuma güvenli devam (KDE / KWin)

Refract'taki “pick up where you left off” fikrinin mevcut Prizma profilleriyle güvenli uygulaması.

- **Masaüstü profilleri** başlığındaki saat simgesinden “Son profili hatırla” seçeneğini etkinleştir. Varsayılan kapalıdır. Bir profil başarıyla uygulandığında yalnız kimliğini hatırlar; yeni bir pencere/sekme taraması veya oturum kaydı yapmaz.
- Sonraki Prizma açılışında geçerli profil hâlâ varsa profil düğmesinde işaret ve “Kaldığın yerden devam et” kartı görünür. **Önizle** seçilen profilin yalnız açık, kesin eşleşen pencerelerini listeler. Pencere, uygun ekran ve yerleştirme durumu görünür. Kartı X ile bu açılış için kapatabilir veya başlıktaki seçeneği kapatıp kayıtlı son kimliği silebilirsin.
- Yalnız aynı uygulamanın aynı canlı kimlikli veya benzersiz, tam başlığı eşleşen pencereleri yerleştirilir. Uygulama adına tek başına güvenilmez. Eşleşmeyen, tam ekran, hareket edemeyen ve diğer etkinlikteki pencerelere dokunulmaz. Yeni uygulama, sekme veya belge açma yoktur; sanal masaüstleri değiştirilmez.
- Önizleme uygulamadan önce canlı kimlik, başlık, mevcut geometri, hedef çalışma alanı ve ekranlar yeniden doğrulanır. Profil değişmişse, pencere kapanıp yerini başka bir pencere almışsa, geometri/ekran değişmişse ya da 60 saniye geçmişse yeniden önizleme gerekir. Onaylanmamış bir plan otomatik olarak uygulanmaz. Geri Al, yalnız seçilmiş önceki canlı pencerelerin geometrisini saklar.
- Sunum ve güvenli modda öneri gizlenir. Windows/macOS yerel portları henüz KWin profil API'sine sahip değildir; bu seçenek orada görünmez. Genel çalışma alanı özellikleri çalışmaya devam eder.

## Doğrulama

`node --test tests/window_layout.test.js` (sahte KWin pencereleri), CMake `layout-projects-test` (geçici QSettings ve profil dosyaları), `tests/panel_ui.py` içindeki `test_login_resume_*` (yalıtılmış Qt fixture) davranışları kapsar. Gerçek oturumu açmadan, kullanıcının masaüstünü değiştirmeden test edilebilir.

Bu sürüm açık ve güvenle eşleşen pencerelere devam eder; herhangi bir programın son kapatılan belgelerini otomatik olarak açmaya ya da kaydetmeye çalışmaz.
