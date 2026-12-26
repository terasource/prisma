#include "hub.h"

#include <windows.h>
#include <audiopolicy.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>
#ifdef _MSC_VER
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Devices.Radios.h>
#include <winrt/Windows.UI.Notifications.h>
#include <winrt/Windows.UI.Notifications.Management.h>
#endif
#include <QApplication>
#include <QFileInfo>
#include <QStyle>
#include <QSystemTrayIcon>
#include <QThread>

namespace {
using Microsoft::WRL::ComPtr;
struct Apartment {
    HRESULT status = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    ~Apartment() { if (SUCCEEDED(status)) CoUninitialize(); }
};
QString processName(DWORD pid)
{
    auto handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!handle) return {};
    wchar_t path[32768];
    DWORD length = DWORD(std::size(path));
    bool ok = QueryFullProcessImageNameW(handle, 0, path, &length);
    CloseHandle(handle);
    return ok ? QFileInfo(QString::fromWCharArray(path, length)).completeBaseName() : QString();
}
#ifdef _MSC_VER
QString text(const winrt::hstring &s) { return QString::fromWCharArray(s.c_str()); }
struct Runtime {
    Runtime() { winrt::init_apartment(); }
    ~Runtime() { winrt::uninit_apartment(); }
};
#endif
}

namespace Platform {
QVariantMap mixer(const QVariantMap &changes)
{
    Apartment apartment;
    ComPtr<IMMDeviceEnumerator> devices;
    ComPtr<IMMDevice> output;
    ComPtr<IAudioSessionManager2> manager;
    ComPtr<IAudioSessionEnumerator> sessions;
    int count = 0;
    if (FAILED(apartment.status)
        || FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&devices)))
        || FAILED(devices->GetDefaultAudioEndpoint(eRender, eMultimedia, &output))
        || FAILED(output->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(manager.GetAddressOf())))
        || FAILED(manager->GetSessionEnumerator(&sessions)) || FAILED(sessions->GetCount(&count)))
        return {{"failed", !changes.isEmpty()}};
    QMap<QString, QVariantMap> apps;
    bool failed = false;
    for (int i = 0; i < count; ++i) {
        ComPtr<IAudioSessionControl> base;
        ComPtr<IAudioSessionControl2> control;
        ComPtr<ISimpleAudioVolume> level;
        DWORD pid = 0;
        AudioSessionState state{};
        if (FAILED(sessions->GetSession(i, &base)) || FAILED(base.As(&control)) || FAILED(base.As(&level))
            || FAILED(control->GetState(&state)) || state == AudioSessionStateExpired
            || FAILED(control->GetProcessId(&pid)) || !pid || pid == GetCurrentProcessId()) continue;
        auto app = processName(pid);
        if (app.isEmpty()) app = QString::number(pid);
        LPWSTR instance = nullptr;
        if (FAILED(control->GetSessionInstanceIdentifier(&instance)) || !instance) continue;
        const auto key = QString::fromWCharArray(instance);
        CoTaskMemFree(instance);
        const auto change = changes.value(key).toMap();
        if (change.contains("volume") && FAILED(level->SetMasterVolume(change["volume"].toInt() / 100.f, nullptr))) failed = true;
        if (change.contains("muted") && FAILED(level->SetMute(change["muted"].toBool(), nullptr))) failed = true;
        float volume = 0;
        BOOL muted = FALSE;
        if (FAILED(level->GetMasterVolume(&volume)) || FAILED(level->GetMute(&muted))) continue;
        auto &row = apps[app.toCaseFolded()];
        auto indexes = row.value("indexes").toStringList();
        indexes << key;
        row["indexes"] = indexes;
        row["key"] = app.toCaseFolded();
        row["app"] = app;
        row["volume"] = qMax(row.value("volume").toInt(), qRound(volume * 100));
        row["muted"] = row.value("muted", true).toBool() && muted;
    }
    QVariantList players;
    for (const auto &row : std::as_const(apps)) players.append(row);
    return {{"players", players}, {"failed", failed}};
}
QStringList microphoneApps()
{
    Apartment apartment;
    ComPtr<IMMDeviceEnumerator> devices;
    ComPtr<IMMDevice> input;
    ComPtr<IAudioSessionManager2> manager;
    ComPtr<IAudioSessionEnumerator> sessions;
    int count = 0;
    if (FAILED(apartment.status)
        || FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&devices)))
        || FAILED(devices->GetDefaultAudioEndpoint(eCapture, eMultimedia, &input))
        || FAILED(input->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(manager.GetAddressOf())))
        || FAILED(manager->GetSessionEnumerator(&sessions)) || FAILED(sessions->GetCount(&count))) return {};
    QStringList apps;
    for (int i = 0; i < count; ++i) {
        ComPtr<IAudioSessionControl> base;
        ComPtr<IAudioSessionControl2> control;
        AudioSessionState state{};
        DWORD pid = 0;
        if (FAILED(sessions->GetSession(i, &base)) || FAILED(base.As(&control))
            || FAILED(control->GetState(&state)) || state != AudioSessionStateActive
            || FAILED(control->GetProcessId(&pid)) || !pid || pid == GetCurrentProcessId()) continue;
        const auto name = processName(pid);
        apps << (name.isEmpty() ? QString::number(pid) : name);
    }
    return apps;
}
void stopMixer() {}

Work radioJob(const QString &device, bool on)
{
#ifdef _MSC_VER
    using namespace winrt::Windows::Devices::Radios;
    try {
        // Start the consent operation on the application thread and wait on the worker.
        winrt::Windows::Foundation::IAsyncOperation<RadioAccessStatus> permission{nullptr};
        if (!device.isEmpty()) permission = Radio::RequestAccessAsync();
        return [permission, device, on] {
            QVariantMap result;
            try {
                Runtime runtime;
                const bool allowed = permission && permission.get() == RadioAccessStatus::Allowed;
                auto radios = Radio::GetRadiosAsync().get();
                for (const auto &radio : radios) {
                    QString key;
                    if (radio.Kind() == RadioKind::WiFi) key = "wifi";
                    else if (radio.Kind() == RadioKind::Bluetooth) key = "bluetooth";
                    else continue;
                    if (radio.State() != RadioState::On && radio.State() != RadioState::Off) continue;
                    if (allowed && device == key) {
                        const auto state = on ? RadioState::On : RadioState::Off;
                        if (radio.SetStateAsync(state).get() == RadioAccessStatus::Allowed)
                            for (int i = 0; i < 15 && radio.State() != state; ++i) QThread::msleep(100);
                    }
                    result[key + "Ready"] = true;
                    result[key + "On"] = result.value(key + "On").toBool() || radio.State() == RadioState::On;
                }
            } catch (const winrt::hresult_error &) {}
            return result;
        };
    } catch (const winrt::hresult_error &) {}
#else
    Q_UNUSED(device)
    Q_UNUSED(on)
#endif
    return [] { return QVariantMap{}; };
}

void notify(const QString &title, const QString &body)
{
    if (!QSystemTrayIcon::isSystemTrayAvailable()) return;
    static auto *tray = new QSystemTrayIcon(QApplication::style()->standardIcon(QStyle::SP_MessageBoxInformation), qApp);
    static auto *hide = new QTimer(tray);
    if (!hide->isSingleShot()) {
        hide->setSingleShot(true);
        QObject::connect(hide, &QTimer::timeout, tray, &QSystemTrayIcon::hide);
    }
    tray->setToolTip("Prizma");
    tray->show();
    tray->showMessage("Prizma · " + title, body, QSystemTrayIcon::Information, 8000);
    hide->start(15000);
}
bool listenerSupported()
{
#ifdef _MSC_VER
    return true;
#else
    return false;
#endif
}

Work noticeJob(bool request)
{
#ifdef _MSC_VER
    using namespace winrt::Windows::UI::Notifications;
    using namespace winrt::Windows::UI::Notifications::Management;
    try {
        auto listener = UserNotificationListener::Current();
        winrt::Windows::Foundation::IAsyncOperation<UserNotificationListenerAccessStatus> permission{nullptr};
        if (request) permission = listener.RequestAccessAsync();
        return [permission, listener] {
            QVariantMap result;
            try {
                Runtime runtime;
                const auto access = permission ? permission.get() : listener.GetAccessStatus();
                if (access != UserNotificationListenerAccessStatus::Allowed) return result;
                QVariantList rows;
                auto items = listener.GetNotificationsAsync(NotificationKinds::Toast).get();
                for (const auto &item : items) {
                    try {
                        auto binding = item.Notification().Visual().GetBinding(KnownNotificationBindings::ToastGeneric());
                        if (!binding) continue;
                        auto parts = binding.GetTextElements();
                        if (!parts.Size()) continue;
                        const auto source = text(item.AppInfo().DisplayInfo().DisplayName());
                        QStringList body;
                        for (uint32_t n = 1; n < parts.Size(); ++n) body << text(parts.GetAt(n).Text());
                        const qint64 time = item.CreationTime().time_since_epoch().count() / 10000 - 11644473600000LL;
                        rows.append(QVariantMap{{"desktop", true}, {"actionable", false}, {"id", QString::number(item.Id())},
                            {"at", time}, {"source", source}, {"summary", text(parts.GetAt(0).Text()).left(300)},
                            {"body", body.join(" ").left(600)}});
                    } catch (const winrt::hresult_error &) {}
                }
                std::sort(rows.begin(), rows.end(), [](const QVariant &a, const QVariant &b) {
                    return a.toMap().value("at").toLongLong() > b.toMap().value("at").toLongLong();
                });
                result["rows"] = rows.mid(0, 50);
                result["allowed"] = true;
            } catch (const winrt::hresult_error &) {}
            return result;
        };
    } catch (const winrt::hresult_error &) {}
#else
    Q_UNUSED(request)
#endif
    return [] { return QVariantMap{}; };
}
}
