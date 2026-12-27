# Performance measurement and regression budget

This optional benchmark compares the same synthetic interaction in normal and light appearance. It cannot measure production desktop performance, display presentation latency, GPU execution time, or physical monitor refresh. Do not advertise these numbers as platform or hardware guarantees.

## Reproduce

With separate Linux KDE and Qt-only native build directories, respectively:

```sh
python3 scripts/compare-panel-performance.py build-linux/prizma-preview --runs 3 > kde-offscreen.json
python3 scripts/compare-panel-performance.py build-linux/prizma-preview --backend wayland --runs 3 > kde-virtual-wayland.json
python3 scripts/compare-panel-performance.py build-native/prizma-preview --host native --runs 3 > native-offscreen.json
python3 scripts/compare-panel-performance.py build-native/prizma-preview --host native-island --runs 3 > native-island.json
```

Run sequentially, with the same build type, Qt packages, host power mode, and similar system load. Three independent fresh-profile runs per appearance are a practical minimum for a regression comparison; one run is merely a smoke/measurement. Appearance order alternates to reduce warm-cache/thermal bias. No host filesystem caches are forcibly flushed.

The wrapper creates a private HOME/XDG profile and private D-Bus session; removes inherited provider, credential, live desktop and audio overrides; disables QML disk caching and uses offscreen Qt software rendering or private virtual KWin (1100×750). Native preview uses synthetic/check service implementations and separate temporary QSettings. Linux KDE fixture disables live desktop and providers. The wrapper does not install, launch or restart the actual panel and never moves the desktop pointer. These are isolated fixtures, not an OS-level sandbox. Native-only benchmark is supported on Linux, not a real Windows/macOS hardware measurement.

## Measurements (JSON schema 2)

- `startup.qml_ready_ms`: monotonic time from main entry to successful QML root load (excludes OS loader time and wrapper/compositor startup).
- `startup.first_frame_ms`: first Qt `frameSwapped` observed after scene creation, from the same clock. This is not display presentation.
- `startup.rss_kib`, `idle.rss_kib`, `hover.rss_kib`: current process resident memory observed from `/proc/self/status`, not peak RSS or GPU memory.
- `idle.cpu_pct`, `hover.cpu_pct`: process CPU time / sample wall time × 100, so one busy logical core is 100%; a multithreaded process may exceed 100.
- `idle` and `hover`: after 1.25s warm-up, 5s per phase; hover alternates a local synthetic Qt mouse-move event every 160ms on the island control.
- `frame_interval_ms_p50/p95`: nearest-rank percentile of observed consecutive Qt frame swap intervals. If no consecutive swaps, value is null, not 0. An idle panel is expected not to redraw unnecessarily; frame interval is not an idle FPS target.
- `runs`: raw observations for each appearance; `median`: per-metric median, null where any constituent measurement is absent. CPU and RSS include the preview process, not external compositor. Host/renderer/layout differ; compare only like for like.

## Budget

No universal numeric performance budget is enforced by default. Record a baseline before a change and inspect the repeat distribution. Define a budget appropriate to that same host/backend/appearance using startup first frame, idle CPU and RSS, and hover cadence (only if measured), with enough tolerance for observed variation. Set the limits before collecting the candidate report and keep them alongside the baseline and build settings.

`--budget /path/to/budget.json` accepts positive or zero absolute maximum values keyed by `appearance.phase.metric`, e.g. `normal.startup.first_frame_ms`, `normal.idle.cpu_pct`, `light.idle.rss_kib`, `normal.hover.frame_interval_ms_p95`. Unknown or unmeasurable metrics and malformed limits fail rather than pass vacuously. A breached limit yields JSON with `budget.violations` and exit 2; measurement/configuration errors exit 1. No-budget runs emit the same data without declaring a performance pass.

Offline report/validation regression tests: `python3 tests/performance_report_test.py`. Expensive measurement is opt-in; no default CI timing threshold.

## Oyun sırasında hafif görünüm

KDE oyun modu etkinken yeni `gameLightEffects` tercihi (varsayılan açık) mevcut hafif cam yolunu geçici olarak kullanır. Bulanıklık, gölge ve ışıma azaltılır; kullanıcının seçtiği tema ve kalıcı hafif görünüm ayarı yeniden yazılmaz. Oyundan çıkınca kendi görünümü geri döner. Ayarlar → Görünüm → Rahatlık içinde kapatılabilir; animasyon azaltma yine çalışır. Yeni profillerde son an kayıt tamponu varsayılan kapalıdır (`games`/`always` açıkça seçilirse var olan davranış sürer); kayıtlı tercihler değiştirilmez.

Kaynak politikası saf JS testleriyle kontrol edilir. Gerçek UI geçişi ve oyun sırasında kaynak kullanımı ilgili regresyon/benchmark turunda doğrulanacaktır; bu değişikliğin FPS etkisi henüz ölçülmedi.

Memory application details are collected on demand: the visible, enabled
Metrics page requests new rows on open and every five seconds, and only the
primary island samples while a critical memory warning is pending (not more
than once in five seconds, and no more reads after the episode is announced).
The aggregate memory warning remains independent of app names. Background
warning reads are suppressed while gaming; the explicit Metrics page can
still be opened. Presentation, private clipboard, safe and non-live
preview/probe paths cannot start a live memory application scan or publish
previously requested rows after privacy was entered. A running worker may
finish internally, but its generation is revoked. There is no process
control, and aggregate metrics collection is unchanged.
