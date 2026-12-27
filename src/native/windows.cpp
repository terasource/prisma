#include "platform.h"

#include <windows.h>
#include <dwmapi.h>
#include <endpointvolume.h>
#include <highlevelmonitorconfigurationapi.h>
#include <lowlevelmonitorconfigurationapi.h>
#include <mmdeviceapi.h>
#include <shldisp.h>
#include <wrl/client.h>
#include "windows_brightness.h"
#if defined(_MSC_VER) || __has_include(<winrt/Windows.Media.Control.h>)
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#define PRIZMA_WINRT
#endif

#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QScreen>
#include <QSettings>
#include <vector>
#include <atomic>

namespace {
using Microsoft::WRL::ComPtr;
ComPtr<IAudioEndpointVolume> audio(EDataFlow flow = eRender)
{
    ComPtr<IMMDeviceEnumerator> enumerator;
    ComPtr<IMMDevice> output;
    ComPtr<IAudioEndpointVolume> volume;
    if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&enumerator)))
        && SUCCEEDED(enumerator->GetDefaultAudioEndpoint(flow, eMultimedia, &output)))
        output->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(volume.GetAddressOf()));
    return volume;
}

QString program(DWORD pid)
{
    auto process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!process) return {};
    wchar_t buffer[32768];
    DWORD length = DWORD(std::size(buffer));
    const auto ok = QueryFullProcessImageNameW(process, 0, buffer, &length);
    CloseHandle(process);
    return ok ? QDir::fromNativeSeparators(QString::fromWCharArray(buffer, length)) : QString();
}

BOOL CALLBACK collect(HWND handle, LPARAM context)
{
    auto &result = *reinterpret_cast<Platform::Windows *>(context);
    DWORD pid = 0;
    GetWindowThreadProcessId(handle, &pid);
    if (pid == GetCurrentProcessId() || handle == GetShellWindow() || !IsWindowVisible(handle)) return TRUE;
    const auto style = GetWindowLongPtrW(handle, GWL_EXSTYLE);
    if ((style & WS_EX_TOOLWINDOW) || (!(style & WS_EX_APPWINDOW) && GetWindow(handle, GW_OWNER))) return TRUE;
    DWORD cloaked = 0;
    DwmGetWindowAttribute(handle, DWMWA_CLOAKED, &cloaked, sizeof(cloaked));
    wchar_t title[1024];
    if (cloaked || !GetWindowTextW(handle, title, int(std::size(title)))) return TRUE;
    MONITORINFOEXW monitor{};
    monitor.cbSize = sizeof(monitor);
    if (!GetMonitorInfoW(MonitorFromWindow(handle, MONITOR_DEFAULTTONEAREST), &monitor)) return TRUE;
    const auto output = QString::fromWCharArray(monitor.szDevice);
    const auto id = QString::number(reinterpret_cast<quintptr>(handle));
    const auto path = program(pid);
    const bool active = handle == GetForegroundWindow();
    const bool minimized = IsIconic(handle);
    RECT rect{};
    GetWindowRect(handle, &rect);
    const auto &area = monitor.rcMonitor;
    const auto &work = monitor.rcWork;
    const bool fullscreen = !minimized && !IsZoomed(handle) && rect.left <= area.left && rect.top <= area.top
        && rect.right >= area.right && rect.bottom >= area.bottom;
    if (active) result.active = id;
    if (active && fullscreen) result.fullscreen << output;
    if (!minimized) {
        const auto center = (work.left + work.right) / 2;
        if (rect.top <= work.top + 36 && rect.bottom > work.top && rect.left < center + 100 && rect.right > center - 100)
            result.covered << output;
        if (rect.bottom >= work.bottom - 50 && rect.top < work.bottom) {
            if (rect.left < center + 250 && rect.right > center - 250) result.dock << output;
            if (rect.left < work.left + 500) result.dock << output + ":left";
            if (rect.right > work.right - 500) result.dock << output + ":right";
        }
    }
    const auto styleBits = GetWindowLongPtrW(handle, GWL_STYLE);
    const bool mainWindow = !GetWindow(handle, GW_OWNER) && (styleBits & WS_CAPTION) == WS_CAPTION
        && !(style & WS_EX_NOACTIVATE);
    result.rows.append(QVariantMap{{"mainWindow", mainWindow}, {"id", id}, {"pid", uint(pid)}, {"title", QString::fromWCharArray(title)},
        {"desktopId", path}, {"app", QFileInfo(path).completeBaseName()}, {"output", output}, {"isCurrent", true},
        {"active", active}, {"minimized", minimized}, {"fullscreen", fullscreen}, {"maximized", bool(IsZoomed(handle))}});
    return TRUE;
}

struct MonitorQuery {
    QVariantList rows;
    QVariantMap target;
    bool applied = false;
};
BOOL CALLBACK physical(HMONITOR handle, HDC, LPRECT, LPARAM context)
{
    auto &query = *reinterpret_cast<MonitorQuery *>(context);
    MONITORINFOEXW monitor{};
    monitor.cbSize = sizeof(monitor);
    if (!GetMonitorInfoW(handle, &monitor)) return TRUE;
    const auto output = QString::fromWCharArray(monitor.szDevice);
    const bool writing = !query.target.isEmpty();
    if (writing && output != query.target.value("output").toString()) return TRUE;
    DWORD count = 0;
    if (!GetNumberOfPhysicalMonitorsFromHMONITOR(handle, &count) || !count) return TRUE;
    std::vector<PHYSICAL_MONITOR> devices(count);
    if (!GetPhysicalMonitorsFromHMONITOR(handle, count, devices.data())) return TRUE;
    constexpr BYTE luminance = 0x10;
    for (DWORD i = 0; i < count; ++i) {
        DISPLAY_DEVICEW device{};
        device.cb = sizeof(device);
        EnumDisplayDevicesW(monitor.szDevice, i, &device, EDD_GET_DEVICE_INTERFACE_NAME);
        const auto id = output + "/" + QString::number(i) + "/" + QString::fromWCharArray(device.DeviceID);
        const auto panel = devices[i].hPhysicalMonitor;
        if (writing) {
            if (query.target.value("id").toString() != id) continue;
            // Reuse the range read during discovery instead of reading over DDC on every movement.
            const DWORD low = query.target.value("minimum").toUInt();
            const DWORD high = query.target.value("maximum").toUInt();
            if (high <= low || high > 65535) break;
            const DWORD raw = low + qRound((high - low) * query.target.value("value").toInt() / 100.0);
            query.applied = query.target.value("vcp").toBool() ? SetVCPFeature(panel, luminance, raw)
                                                               : SetMonitorBrightness(panel, raw);
            break;
        }
        DWORD low = 0, value = 0, high = 0;
        const bool vcp = !GetMonitorBrightness(panel, &low, &value, &high) || high <= low || value < low || value > high;
        if (vcp) {
            low = 0;
            if (!GetVCPFeatureAndVCPFeatureReply(panel, luminance, nullptr, &value, &high)) continue;
        }
        if (high <= low || high > 65535 || value < low || value > high) continue;
        auto label = QString::fromWCharArray(device.DeviceString);
        if (label.isEmpty()) label = QString::fromWCharArray(devices[i].szPhysicalMonitorDescription);
        query.rows.append(QVariantMap{{"id", id}, {"output", output}, {"label", label}, {"method", "DDC/CI"},
            {"minimum", uint(low)}, {"maximum", uint(high)}, {"vcp", vcp},
            {"value", qRound((value - low) * 100.0 / (high - low))}});
    }
    DestroyPhysicalMonitors(count, devices.data());
    return !writing;
}
}

namespace Platform {
void prepare() {}
bool showDesktopSupported() { return GetShellWindow() != nullptr; }
bool toggleDesktop()
{
    if (!showDesktopSupported()) return false;
    // Shell.Application IShellDispatch4 exposes the supported native toggle.
    // The shell preserves the previous window state itself.
    struct Apartment {
        HRESULT status = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
        ~Apartment() { if (SUCCEEDED(status)) CoUninitialize(); }
    } apartment;
    if (FAILED(apartment.status) && apartment.status != RPC_E_CHANGED_MODE) return false;
    CLSID clsid{};
    if (FAILED(CLSIDFromProgID(L"Shell.Application", &clsid))) return false;
    ComPtr<IShellDispatch4> shell;
    return SUCCEEDED(CoCreateInstance(clsid, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&shell)))
        && shell && SUCCEEDED(shell->ToggleDesktop());
}
bool loginSupported() { return true; }
static const auto runKey = QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run");
static QString loginCommand()
{
    return u'"' + QDir::toNativeSeparators(QCoreApplication::applicationFilePath()) + u'"';
}
bool startsAtLogin()
{
    return QSettings(runKey, QSettings::NativeFormat).value("Prizma").toString() == loginCommand();
}
bool setStartsAtLogin(bool enabled)
{
    QSettings run(runKey, QSettings::NativeFormat);
    if (enabled) run.setValue("Prizma", loginCommand());
    else if (startsAtLogin()) run.remove("Prizma");
    run.sync();
    return run.status() == QSettings::NoError && startsAtLogin() == enabled;
}
bool setMicMuted(bool muted)
{
    auto mic = audio(eCapture);
    return mic && SUCCEEDED(mic->SetMute(muted, nullptr));
}
void configureTint(QQuickWindow *) {}
bool stayAwake(bool enabled)
{
    return SetThreadExecutionState(enabled ? ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED : ES_CONTINUOUS) != 0;
}
void configure(QQuickWindow *) {}
int topInset(QQuickWindow *window)
{
    return window->screen()->availableGeometry().top() - window->screen()->geometry().top();
}
void activate(QQuickWindow *window)
{
    window->requestActivate();
    SetForegroundWindow(reinterpret_cast<HWND>(window->winId()));
}
Windows windows()
{
    Windows result;
    EnumWindows(collect, reinterpret_cast<LPARAM>(&result));
    result.covered.removeDuplicates();
    result.dock.removeDuplicates();
    return result;
}
bool windowAction(const QVariantMap &row, const QString &kind, const QString &target)
{
    const auto handle = reinterpret_cast<HWND>(quintptr(row.value("id").toULongLong()));
    DWORD pid = 0;
    if (!GetWindowThreadProcessId(handle, &pid) || pid != row.value("pid").toUInt()) return false;
    if (kind == "exists") return true;
    if (kind == "reopen") {
        MONITORINFOEXW source{};
        source.cbSize = sizeof(source);
        if (!GetMonitorInfoW(MonitorFromWindow(handle, MONITOR_DEFAULTTONULL), &source)
            || QString::fromWCharArray(source.szDevice) != row.value("output").toString()) return false;
        for (auto *screen : QGuiApplication::screens()) {
            if (screen->name() != target) continue;
            const auto origin = screen->geometry().topLeft();
            const auto scale = screen->devicePixelRatio();
            const auto area = screen->availableGeometry();
            const auto start = origin + (area.topLeft() - origin) * scale;
            RECT frame{};
            if (!GetWindowRect(handle, &frame) || IsIconic(handle)) return false;
            const int width = qRound(area.width() * scale), height = qRound(area.height() * scale);
            const bool maximized = IsZoomed(handle);
            const int w = maximized ? width : qMin(width, int(frame.right - frame.left));
            const int h = maximized ? height : qMin(height, int(frame.bottom - frame.top));
            const int x = start.x() + qBound(0, int(frame.left - source.rcWork.left), width - w);
            const int y = start.y() + qBound(0, int(frame.top - source.rcWork.top), height - h);
            return SetWindowPos(handle, nullptr, x, y, w, h, SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS);
        }
        return false;
    }
    if (kind == "focus") {
        if (IsIconic(handle)) ShowWindowAsync(handle, SW_RESTORE);
        return SetForegroundWindow(handle);
    }
    if (kind == "minimize") return ShowWindowAsync(handle, SW_MINIMIZE);
    if (kind == "close") return PostMessageW(handle, WM_CLOSE, 0, 0);
    if (kind == "full") return ShowWindowAsync(handle, SW_MAXIMIZE);
    if (kind == "point") {
        const auto parts = target.split(',');
        if (parts.size() != 2) return false;
        bool validX = false, validY = false;
        const QPoint drop(parts.first().toInt(&validX), parts.last().toInt(&validY));
        auto *screen = validX && validY ? QGuiApplication::screenAt(drop) : nullptr;
        if (!screen) return false;
        RECT frame{};
        if (!GetWindowRect(handle, &frame)) return false;
        const auto area = screen->availableGeometry();
        const auto origin = screen->geometry().topLeft();
        const auto scale = screen->devicePixelRatio();
        const QPoint start = origin + (area.topLeft() - origin) * scale;
        const QPoint cursor = origin + (drop - origin) * scale;
        const int width = qRound(area.width() * scale), height = qRound(area.height() * scale);
        const int w = qMin(width, int(frame.right - frame.left)), h = qMin(height, int(frame.bottom - frame.top));
        const int x = qBound(start.x(), cursor.x() - w / 2, start.x() + width - w);
        const int y = qBound(start.y(), cursor.y() - qRound(16 * scale), start.y() + height - h);
        if (IsZoomed(handle) || IsIconic(handle)) ShowWindowAsync(handle, SW_RESTORE);
        return SetWindowPos(handle, nullptr, x, y, w, h, SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS);
    }
    if (kind != "half" && kind != "output") return false;
    const auto name = kind == "output" ? target : row.value("output").toString();
    for (auto *screen : QGuiApplication::screens()) {
        if (screen->name() != name) continue;
        auto area = screen->availableGeometry();
        if (kind == "half") {
            const int half = area.width() / 2;
            if (target == "right") area.setLeft(area.left() + half);
            else area.setWidth(half);
        }
        const auto scale = screen->devicePixelRatio();
        const auto origin = screen->geometry().topLeft();
        const auto point = origin + (area.topLeft() - origin) * scale;
        if (IsZoomed(handle) || IsIconic(handle)) ShowWindowAsync(handle, SW_RESTORE);
        return SetWindowPos(handle, nullptr, point.x(), point.y(), qRound(area.width() * scale), qRound(area.height() * scale),
                            SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS);
    }
    return false;
}

QVariantMap readings()
{
    QVariantMap result;
    SYSTEM_POWER_STATUS power{};
    if (GetSystemPowerStatus(&power) && power.BatteryLifePercent <= 100) {
        result["battery"] = int(power.BatteryLifePercent);
        result["charging"] = (power.BatteryFlag & 8) != 0;
        result["full"] = power.BatteryLifePercent == 100;
        const bool unplugged = power.ACLineStatus == 0;
        result["batteryState"] = unplugged ? "discharging" : (power.BatteryFlag & 8) ? "charging"
            : power.ACLineStatus != 1 ? "unknown" : power.BatteryLifePercent == 100 ? "full" : "plugged";
        if (unplugged && power.BatteryLifeTime != DWORD(-1))
            result["batterySeconds"] = int(power.BatteryLifeTime);
    }
    MEMORYSTATUSEX memory{};
    memory.dwLength = sizeof(memory);
    if (GlobalMemoryStatusEx(&memory)) result["memory"] = int(memory.dwMemoryLoad);
    if (auto mic = audio(eCapture)) {
        BOOL muted = FALSE;
        if (SUCCEEDED(mic->GetMute(&muted))) result["micMuted"] = bool(muted);
    }
    if (auto endpoint = audio()) {
        float volume = 0;
        BOOL muted = FALSE;
        if (SUCCEEDED(endpoint->GetMasterVolumeLevelScalar(&volume))) result["volume"] = qRound(volume * 100);
        if (SUCCEEDED(endpoint->GetMute(&muted))) result["muted"] = bool(muted);
    }
    return result;
}
class OutputListener final : public IAudioEndpointVolumeCallback
{
    std::atomic<ULONG> refs{1};
    VolumeHook changed;
public:
    explicit OutputListener(VolumeHook hook) : changed(std::move(hook)) {}
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs; }
    ULONG STDMETHODCALLTYPE Release() override {
        const auto left = --refs;
        if (!left) delete this;
        return left;
    }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        if (iid != __uuidof(IUnknown) && iid != __uuidof(IAudioEndpointVolumeCallback)) return E_NOINTERFACE;
        *out = static_cast<IAudioEndpointVolumeCallback *>(this);
        AddRef();
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA) override {
        changed();
        return S_OK;
    }
};
VolumeHook watchVolume(VolumeHook changed)
{
    auto output = audio();
    ComPtr<IAudioEndpointVolumeCallback> listener;
    listener.Attach(new OutputListener(std::move(changed)));
    if (!output || FAILED(output->RegisterControlChangeNotify(listener.Get()))) return {};
    return [output, listener] { output->UnregisterControlChangeNotify(listener.Get()); };
}

void setVolume(int percent, bool muted)
{
    if (auto endpoint = audio()) {
        endpoint->SetMasterVolumeLevelScalar(percent / 100.f, nullptr);
        endpoint->SetMute(muted, nullptr);
    }
}
QVariantMap media(const QString &command, qint64 position)
{
#ifdef PRIZMA_WINRT
    using namespace winrt::Windows::Media::Control;
    try {
        struct Apartment {
            Apartment() { winrt::init_apartment(); }
            ~Apartment() { winrt::uninit_apartment(); }
        };
        static thread_local Apartment apartment;
        auto manager = GlobalSystemMediaTransportControlsSessionManager::RequestAsync().get();
        auto session = manager.GetCurrentSession();
        if (!session) return {};
        if (command == "PlayPause") session.TryTogglePlayPauseAsync().get();
        if (command == "Next") session.TrySkipNextAsync().get();
        if (command == "Previous") session.TrySkipPreviousAsync().get();
        if (command == "Seek") session.TryChangePlaybackPositionAsync(position * 10000).get();
        auto meta = session.TryGetMediaPropertiesAsync().get();
        auto playback = session.GetPlaybackInfo();
        auto timeline = session.GetTimelineProperties();
        if (!meta || !playback || !timeline) return {};
        auto controls = playback.Controls();
        if (!controls) return {};
        const auto text = [](const winrt::hstring &s) { return QString::fromWCharArray(s.c_str()); };
        static thread_local QStringList previousTrack;
        static thread_local QString artwork;
        const QStringList track{text(session.SourceAppUserModelId()), text(meta.Title()), text(meta.Artist()), text(meta.AlbumTitle())};
        if (track != previousTrack) {
            previousTrack = track;
            artwork.clear();
            // Artwork is optional. Never lose the transport controls on a failed thumbnail read.
            try {
                if (auto thumbnail = meta.Thumbnail()) {
                    auto stream = thumbnail.OpenReadAsync().get();
                    if (stream && stream.Size() > 0 && stream.Size() <= 2 * 1024 * 1024) {
                        winrt::Windows::Storage::Streams::DataReader reader{stream.GetInputStreamAt(0)};
                        const auto size = reader.LoadAsync(static_cast<uint32_t>(stream.Size())).get();
                        std::vector<uint8_t> bytes(size);
                        reader.ReadBytes(winrt::array_view<uint8_t>(bytes));
                        const auto data = QByteArray::fromRawData(reinterpret_cast<const char *>(bytes.data()), size);
                        if (data.startsWith("\x89PNG") || data.startsWith("\xff\xd8"))
                            artwork = QString::fromLatin1(data.startsWith("\x89PNG") ? "data:image/png;base64," : "data:image/jpeg;base64,")
                                + QString::fromLatin1(data.toBase64());
                    }
                }
            } catch (const winrt::hresult_error &) {}
        }
        return {{"artwork", artwork}, {"playable", controls.IsPlayEnabled()}, {"available", true}, {"playing", playback.PlaybackStatus() == GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing},
                {"app", text(session.SourceAppUserModelId())}, {"title", text(meta.Title())}, {"artist", text(meta.Artist())},
                {"duration", qint64(timeline.EndTime().count() / 10000)}, {"position", qint64(timeline.Position().count() / 10000)},
                {"sampledAt", QDateTime::currentMSecsSinceEpoch()}, {"canSeek", controls.IsPlaybackPositionEnabled()},
                {"next", controls.IsNextEnabled()}, {"previous", controls.IsPreviousEnabled()}, {"pausable", controls.IsPauseEnabled()}};
    } catch (const winrt::hresult_error &) { return {}; }
#else
    Q_UNUSED(command)
    Q_UNUSED(position)
    return {};
#endif
}
QVariantList displays()
{
    MonitorQuery query;
    query.rows = Backlight::query();
    EnumDisplayMonitors(nullptr, nullptr, physical, reinterpret_cast<LPARAM>(&query));
    return query.rows;
}
bool setBrightness(const QVariantMap &display)
{
    MonitorQuery query;
    const auto id = display.value("id").toString();
    if (id.startsWith("wmi:")) {
        Backlight::query(id, display.value("value").toInt(), &query.applied);
    } else {
        query.target = display;
        EnumDisplayMonitors(nullptr, nullptr, physical, reinterpret_cast<LPARAM>(&query));
    }
    return query.applied;
}
}
