# Geçici raf · Temporary stash

- Kapalı ada üzerine yerel bir dosya sürükleyin; dosya **kopyalanmadan veya taşınmadan** geçici rafa eklenir. Raf ana sayfadan ve normal dosya rafından da açılabilir.
- Dosyayı sürükleyip alabilirsiniz; alıcıya sistemin URL-listesi (yalnız kopyalama eylemi) sunulur. Dosya satırına tıklama veya klavyeyle etkinleştirme, bir dosya URL'sini panoya koyar; otomatik yapıştırma, dosya açma veya komut çalıştırma yoktur.
- 24 öğe, 10 dakika. Aynı öğeyi tekrar bırakmak geçicinin süresini yeniler. İğneyle tutulan dosya yalnız uygulama oturumu sonuna kadar kalır; iğneyi kaldırınca yeni 10 dakika başlar. Kaldırma/temizleme yalnız referansları siler.
- Sunum veya özel pano modu etkinleşince tüm geçici referanslar temizlenir, yeniden ekleme/kopyalama/sürükleme engellenir. Özel moddan çıkmak geçmişi geri getirmez.
- Geçici raf yalnızca açıkça bırakılan veya seçilen yerel, erişilebilir normal dosyaları kabul eder; uzak URL, ağ paylaşımı URL'si, bağlantı ve klasör kabul edilmez. İçerik okunmaz, dizin taranmaz, referanslar diske yazılmaz. Kalıcı raf eskisi gibi ayrı bir işlevdir.
- Ortak Qt UI ve NotchTools arka ucu Linux, Windows ve macOS'a ortaktır. Linux offscreen testleri pin/kopyalama/gizlilik ile süre sınırını doğruladı. Gerçek masaüstünde uygulamalar arası sürükleme ve native dosya seçicilerinin doğrulanması ayrı kalır.
