# Prizma mikrofon eklentisi

Linux’ta sistem paketinden kurulan OBS için Qt 6, Qt DBus ve libobs geliştirme dosyaları gerekir. Proje kökünden çalıştır.

```sh
cmake -S integration/obs -B build-obs -DPRIZMA_OBS_TEST=ON
cmake --build build-obs
ctest --test-dir build-obs --output-on-failure
cmake --install build-obs --prefix "$HOME/.config/obs-studio/plugins"
```

Kayıt veya yayın bittikten sonra OBS’yi yeniden aç. WebSocket sunucusu gerekmez. Prizma ada düğmesinden gelen başarılı ses değişikliklerini oturum D-Bus bağlantısıyla iletir. Eklenti yalnızca aynı OBS işleminde, akışla aynı adı taşıyan PulseAudio mikrofon girişlerini değiştirir. Önceden sessize alınmış kaynakları açmaz. OBS’den Prizma’ya ters yönde eşitleme yapmaz.

Kaldırmak için OBS kapalıyken kullanıcı eklentileri içindeki `prizma-mic` klasörünü kaldır.
