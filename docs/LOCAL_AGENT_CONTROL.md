# Yerel ajan kontrolü — v1 güvenlik sözleşmesi (taslak)

Bu kaynak dilimi **çevrimdışı komut doğrulaması**dır. MCP sunucusu, IPC dinleyicisi, gerçek komut icrası veya etkin kullanıcı yetkisi henüz yok. Neaty Desk videosundaki doğal dil → düzen fikrine Prizma'nın mevcut izinli servisleri üzerinden yaklaşır; herhangi bir sağlayıcıya istek göndermez.

## İleti

En çok 16 KiB UTF-8 taşıma, tek JSON nesnesi, `{version:1,id,method,params}`. Ek alan, bilinmeyen sürüm/metot/eylem, bozuk veya büyük kayıt reddedilir. CLI örneği (yalnız validasyon):

```sh
printf '%s' '{"version":1,"id":"demo","method":"preview","params":{"action":"theme.select","arguments":{"themeId":"aurora"}}}' | node scripts/validate-agent-command.js -
```

| Metot | Parametre | Davranış sözleşmesi |
|---|---|---|
| `capabilities` | `{}` | Onay gerektirmeyen yerel yetenek özeti; kişisel veri yok |
| `preview` | `{action,arguments}` | Destekli ve izinli eyleme ait fark, hiçbir yazma yok |
| `apply` | `{token}` | Yalnız geçerli işlem-onayı ve tek kullanımlık token ile; token tek başına onay değildir |
| `undo` | `{token}` | Ayrı işlem geçmişi/geri alma; destekli güvenli değişikliklerle sınırlı |

Eylem sözleşmeleri: `theme.select(themeId)`, `group.create(name)`, `group.rule(selectionId,groupId,extension)`, `today.anchor(side,outputId)`, `workspace.restore(profileId)`. Bunlar **sözdizimi allowlist'i**; destekli görünmeyen bir eylem çalıştırılamaz. `selectionId` Prizma'nın kullanıcı tarafından açıkça seçilen yerel referanslarından çıkan kısa ömürlü opak kimliktir, dosya yolu değildir. `outputId` dışarı verilen seri numara değildir. Gerçek hesap/işlem oturumu, shell/komut satırı, dosya yolu ve metin içinden başka komut seçilmez. Ham dış MCP verisi `approved` alanı veremez.

## Uygulama sınırı

1. Çekirdek salt okunur yetenek ve preview sorgulanabilir; `AgentCommandPolicy.js` sadece şema/önizleme koşulunu denetler.
2. Gelecek C++ adaptörü OS kullanıcısı ile sınırlandırılmış Unix lokal socket veya Windows named pipe, grup/ACL denetimi, varsayılan kapalı. MCP stdio adaptörü ile CLI aynı çekirdek sözleşmeyi kullanır; dış ağ dinleyicisi yok. Boyut sınırı decode'dan önce uygulanır, bozuk frame ve kuyruk sınırı.
3. Preview mevcut layout/theme revision ve capability durumunu sabitler. Platformun güvenli rastgele kaynağı ile oluşturulan token, en çok 60 saniye, aynı yerel istemci/oturum ve revision, tek kullanım. Zaman monotonik, replay/sleep/hotplug'da geçersiz. İşlem başlamadan kullanıcı yerel arayüzde açıkça onaylar. Kayıt ve yerel onay dış payload'dan kabul edilmez; apply token atomik biçimde tüketilir.
4. İstemci veya uygulama kapandığında açık onaylar temizlenir. İşlem hata verirse kısmi değişiklikleri geri almayı dene ve fail-closed durum bildir. Özel/sunum moduna geçiş güvenilir yetkiyi iptal eder. Teşhisler kişisel başlık, dosya yolu, ajan oturumu veya token içermez.
5. Fixture: `tests/agent_command_policy.test.js` bilinmeyen metot, ek alan/shell, ham path ve sahte approval reddi; stale/expiry/used/yerel onay yokluğu. CLI sadece doğrulayıcıdır. Sonraki gerçek testler: iki farklı istemci, aynı token replay, bağlantı kopması, yanlış OS kullanıcısı, permission değişimi, gerçek panel kapalıyken fail-closed. ACL/IPC/MCP protokol testi olmadan entegrasyon açılmaz.
