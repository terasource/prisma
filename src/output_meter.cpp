#include "output_meter.h"
#include <cmath>
#ifdef Q_OS_WIN
#include <windows.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <wrl/client.h>
#elif defined(Q_OS_MACOS)
namespace Platform {
void startOutputMeter();
float readOutputMeter();
void stopOutputMeter();
}
#else
#include <QProcess>
#include <QStandardPaths>
#include <QtEndian>
#endif

struct OutputMeter::Source {
#ifdef Q_OS_WIN
    Microsoft::WRL::ComPtr<IAudioMeterInformation> meter;
    HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    int refresh = 0;
    ~Source() {
        meter.Reset();
        if (SUCCEEDED(init)) CoUninitialize();
    }
    float peak() {
        if (refresh-- <= 0) {
            refresh = 49;
            Microsoft::WRL::ComPtr<IMMDeviceEnumerator> devices;
            Microsoft::WRL::ComPtr<IMMDevice> output;
            meter.Reset();
            if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&devices)))
                && SUCCEEDED(devices->GetDefaultAudioEndpoint(eRender, eMultimedia, &output)))
                output->Activate(__uuidof(IAudioMeterInformation), CLSCTX_ALL, nullptr,
                    reinterpret_cast<void **>(meter.GetAddressOf()));
        }
        float value = 0;
        return meter && SUCCEEDED(meter->GetPeakValue(&value)) ? value : 0;
    }
#elif defined(Q_OS_MACOS)
    Source() { Platform::startOutputMeter(); }
    ~Source() { Platform::stopOutputMeter(); }
    float peak() { return Platform::readOutputMeter(); }
#else
    QProcess monitor;
    int retry = 0;
    int maximum = 0;
    Source() {
        // Select the playback monitor explicitly. Never fall back to a capture device.
        QObject::connect(&monitor, &QProcess::readyReadStandardOutput, &monitor, [this] {
            const QByteArray block = monitor.read(monitor.bytesAvailable() & ~qint64(1));
            for (qsizetype i = 0; i + 1 < block.size(); i += 2)
                maximum = qMax(maximum, std::abs(int(qFromLittleEndian<qint16>(block.constData() + i))));
        });
        monitor.setStandardErrorFile(QProcess::nullDevice());
        open();
    }
    void open() {
        retry = 125;
        const auto path = QStandardPaths::findExecutable("parec");
        if (!path.isEmpty())
            monitor.start(path, {"--raw", "--device=@DEFAULT_MONITOR@", "--format=s16le",
                "--channels=2", "--rate=16000", "--latency-msec=35", "--client-name=Prizma Output Meter"});
    }
    ~Source() {
        if (monitor.state() != QProcess::NotRunning) {
            monitor.kill();
            monitor.waitForFinished(100);
        }
    }
    float peak() {
        if (monitor.state() == QProcess::NotRunning && --retry <= 0) open();
        const float value = maximum / 32768.f;
        maximum = 0;
        return value;
    }
#endif
};

OutputMeter::OutputMeter(bool enabled) : available(enabled) {
    timer.setInterval(40);
    connect(&timer, &QTimer::timeout, this, &OutputMeter::poll);
}
OutputMeter::~OutputMeter() = default;

void OutputMeter::listen(QObject *view, bool active) {
    if (!view || !available) return;
    if (!active) {
        detach(view);
        return;
    }
    if (views.contains(view)) return;
    views.insert(view);
    connect(view, &QObject::destroyed, this, &OutputMeter::detach, Qt::UniqueConnection);
    if (!source) {
        source = std::make_unique<Source>();
        timer.start();
    }
}

void OutputMeter::detach(QObject *view) {
    if (!views.remove(view) || !views.isEmpty()) return;
    timer.stop();
    source.reset();
    clear();
}

void OutputMeter::outputChanged() {
    if (!source) return;
    source.reset();
    clear();
    if (!views.isEmpty()) source = std::make_unique<Source>();
}

void OutputMeter::clear() {
    silent = 0;
    if (m_levels.isEmpty()) return;
    m_levels.clear();
    Q_EMIT levelsChanged();
}

void OutputMeter::poll() {
    if (!source) return;
    const float peak = source->peak();
    if (!(peak > 0.001f)) {
        if (m_levels.isEmpty()) return;
        if (++silent >= 4) { clear(); return; }
    } else silent = 0;
    // A 48 dB display range keeps quiet passages legible without auto-gain.
    const double level = peak > 0 ? qBound(0., 1. + 20. * std::log10(double(peak)) / 48., 1.) : 0.;
    if (m_levels.size() == 48) m_levels.removeFirst();
    m_levels.append(level);
    Q_EMIT levelsChanged();
}
