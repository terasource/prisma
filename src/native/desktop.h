#pragma once
#include "screen_memory.h"

#include "platform.h"
#include <QSettings>
#include <QSet>
#include <QTimer>
#include <QPointer>
#include <QThreadPool>

class NativeDesktop final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool nativeShell READ nativeShell CONSTANT)
    Q_PROPERTY(bool tilePresetPreviewOnly READ tilePresetPreviewOnly CONSTANT)
    Q_PROPERTY(bool islandOnly READ islandOnly CONSTANT)
    Q_PROPERTY(QString accountName READ accountName CONSTANT)
    Q_PROPERTY(QStringList panelOutputs READ panelOutputs NOTIFY panelOutputsChanged)
    Q_PROPERTY(QString panelOutputChoice READ panelOutputChoice NOTIFY panelOutputsChanged)
    Q_PROPERTY(QVariantList launcherPins READ favorites NOTIFY pinsChanged)
    Q_PROPERTY(int appsRevision READ appsRevision NOTIFY appsChanged)
    Q_PROPERTY(QVariantMap windowMenu READ windowMenu NOTIFY windowsChanged)
    Q_PROPERTY(QString activeWindowId READ activeWindowId NOTIFY windowsChanged)
    Q_PROPERTY(QStringList coveredOutputs READ coveredOutputs NOTIFY windowsChanged)
    Q_PROPERTY(QStringList fullscreenOutputs READ fullscreenOutputs NOTIFY windowsChanged)
    Q_PROPERTY(QStringList dockOutputs READ dockOutputs NOTIFY windowsChanged)
    Q_PROPERTY(bool rememberScreens READ rememberScreens WRITE setRememberScreens NOTIFY rememberScreensChanged)
    Q_PROPERTY(bool rememberScreensSupported READ rememberScreensSupported CONSTANT)
    Q_PROPERTY(bool available READ available NOTIFY windowsChanged)
    Q_PROPERTY(bool showDesktopSupported READ showDesktopSupported NOTIFY windowsChanged)
    Q_PROPERTY(bool showDesktopPending READ showDesktopPending NOTIFY showDesktopPendingChanged)
    Q_PROPERTY(bool busy READ busy CONSTANT)
    Q_PROPERTY(QString windowStatus READ windowStatus NOTIFY windowsChanged)
    Q_PROPERTY(QVariantMap sessionActions READ sessionActions CONSTANT)

public:
    NativeDesktop(bool island, bool testing);
    void attach(QQuickWindow *window);
    bool nativeShell() const { return true; }
    bool tilePresetPreviewOnly() const { return !m_island; }
    bool islandOnly() const { return m_island; }
    bool rememberScreensSupported() const {
#ifdef PRIZMA_LINUX_SHELL
        return false;
#else
        return !m_island;
#endif
    }
    bool rememberScreens() const { return rememberScreensSupported() && m_memory.enabled(); }
    void setRememberScreens(bool enabled);
    bool available() const {
#ifdef PRIZMA_LINUX_SHELL
        return !m_island && (m_testing || m_windows.backendReady);
#else
        return !m_island;
#endif
    }
    bool busy() const { return false; }
    bool showDesktopSupported() const { return !m_testing && !m_island && Platform::showDesktopSupported(); }
    bool showDesktopPending() const { return m_desktopPending; }
    QString windowStatus() const {
#ifdef PRIZMA_LINUX_SHELL
        if (!m_island && !m_testing && !m_windows.backendReady)
            return tr("Compositor window connection is unavailable; the window list is not current.");
#endif
        return {};
    }
    QVariantMap sessionActions() const { return {{"canReboot", false}, {"canShutdown", false}, {"canSuspend", false}}; }
    QString accountName() const;
    QStringList panelOutputs() const;
    QString panelOutputChoice() const;
    Q_INVOKABLE void movePanel(const QString &name);
    Q_INVOKABLE void updateSurfaces(const QVariantList &surfaces);
    Q_INVOKABLE void setKeyboardWanted(bool wanted);
    Q_INVOKABLE void quitPanel();
    Q_INVOKABLE bool loginSupported() const { return m_testing || Platform::loginSupported(); }
    Q_INVOKABLE bool startsAtLogin() const { return !m_testing && Platform::startsAtLogin(); }
    Q_INVOKABLE bool setStartsAtLogin(bool enabled) { return !m_testing && Platform::setStartsAtLogin(enabled); }
    Q_INVOKABLE QString keepIcon(const QUrl &source) const;
    Q_INVOKABLE int appearance() const;
    Q_INVOKABLE void saveAppearance(int index);
    Q_INVOKABLE QVariantMap glassPreferences() const;
    Q_INVOKABLE void saveGlassPreference(const QString &key, int value);
    Q_INVOKABLE QVariantMap widgetArrangement(const QString &key) const;
    Q_INVOKABLE void saveWidgetArrangement(const QString &key, const QVariantMap &value);

    int appsRevision() const { return m_revision; }
    Q_INVOKABLE QVariantList allApps() const { return m_apps; }
    Q_INVOKABLE QVariantList search(const QString &text) const;
    Q_INVOKABLE QVariantList favorites() const;
    Q_INVOKABLE QVariantMap windowApp(const QString &id, const QString &name) const;
    Q_INVOKABLE bool launch(const QString &id);
    Q_INVOKABLE QVariantList systemSettingsCommands() const;
    Q_INVOKABLE bool openSystemSettings(const QString &id) const;
    Q_INVOKABLE bool openWith(const QString &id, const QList<QUrl> &urls);
    Q_INVOKABLE void setLauncherPinned(const QString &id, bool pinned);
    Q_INVOKABLE void setLauncherPinOrder(const QStringList &ids);

    QVariantMap windowMenu() const;
    QString activeWindowId() const { return m_windows.active; }
    QStringList coveredOutputs() const { return m_windows.covered; }
    QStringList fullscreenOutputs() const { return m_windows.fullscreen; }
    QStringList dockOutputs() const { return m_windows.dock; }
    Q_INVOKABLE QVariantMap previewTilePreset(const QString &preset, const QString &output, int gap) const;
    Q_INVOKABLE void refreshWindows(const QString &output = {});
    Q_INVOKABLE bool toggleDesktop();
    Q_INVOKABLE void focusWindow(const QString &id, const QString &output);
    Q_INVOKABLE void minimizeWindow(const QString &id, const QString &output);
    Q_INVOKABLE void closeWindow(const QString &id, const QString &output);
    Q_INVOKABLE void closeWindows(const QStringList &ids, const QString &output);
    Q_INVOKABLE void moveWindow(const QString &id, const QString &kind, const QString &target);
Q_SIGNALS:
    void rememberScreensChanged();
    void panelOutputsChanged();
    void pinsChanged();
    void appsChanged();
    void windowsChanged();
    void showDesktopPendingChanged();
    void showDesktopFinished(bool success);
    void windowNavigationCompleted(const QString &action, bool success);
private:
    ScreenMemory m_memory;
    QHash<QString, QVariantMap> m_tracked;
    bool m_initialWindows = true;
    bool m_desktopPending = false;
    bool m_pollingWindows = false;
    void publishWindows(Platform::Windows next);
    void rememberWindows(const QVariantList &windows);
    void place();
    void action(const QString &id, const QString &kind, const QString &target = {});
    bool m_island, m_testing;
    QPointer<QQuickWindow> m_window;
    QSettings m_settings;
    Platform::Windows m_windows;
    QVariantList m_apps;
    int m_revision = 0;
};

class NativeSession final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap media READ media NOTIFY mediaChanged)
    Q_PROPERTY(QVariantMap metrics READ metrics NOTIFY metricsChanged)
    Q_PROPERTY(bool headsetMuted READ headsetMuted NOTIFY headsetMutedChanged)
    Q_PROPERTY(QVariantMap devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(bool audioReady READ audioReady NOTIFY metricsChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY metricsChanged)
    Q_PROPERTY(int volume READ volume NOTIFY metricsChanged)
public:
    explicit NativeSession(bool testing);
    ~NativeSession() override;
    Q_SIGNAL void headsetMutedChanged();
    Q_SIGNAL void microphoneFeedback(bool muted);
    Q_SIGNAL void volumeFeedback(int level, bool muted);
    QVariantMap media() const { return m_media; }
    QVariantMap metrics() const { return m_metrics; }
    bool headsetMuted() const { return m_headsetMuted; }
    QVariantMap devices() const { return m_devices; }
    bool audioReady() const { return m_metrics.contains("volume"); }
    bool muted() const { return m_metrics.value("muted").toBool(); }
    int volume() const { return m_metrics.value("volume").toInt(); }
    Q_INVOKABLE void setVolume(int value);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void toggleDevice(const QString &device);
    Q_INVOKABLE void mediaCommand(const QString &command);
    Q_INVOKABLE void seekMedia(qint64 position);
    Q_INVOKABLE void refreshDevices();
    Q_INVOKABLE void setBrightness(int value, const QString &id = {});
    static int brightnessStep(int value, const QVariantList &steps)
    {
        const int wanted = qBound(1, value, 100);
        int nearest = wanted, distance = 101;
        for (const auto &step : steps) {
            const int level = step.toInt();
            if (level < 1 || level > 100 || qAbs(level - wanted) >= distance) continue;
            nearest = level;
            distance = qAbs(level - wanted);
        }
        return nearest;
    }
    Q_INVOKABLE void copy(const QString &text);
    Q_INVOKABLE void insert(const QString &text) { copy(text); }
Q_SIGNALS:
    void actionFailed(const QString &message);
    void brightnessFailed();
    void radioFailed(const QString &device);
    void mediaChanged();
    void metricsChanged();
    void devicesChanged();
private:
    void updateRadios(const QString &device = {});
    Platform::VolumeHook m_stopVolume;
    bool m_checkingMic = false;
    bool m_radioBusy = false;
    int m_radioRevision = 0;
    void refreshAudioAndPower();
    void applyAudioAndPower(QVariantMap metrics);
    bool m_linuxAudioReading = false, m_linuxAudioAgain = false;
    void refreshMedia(const QString &command = {}, qint64 position = 0);
    void flushBrightness();
    bool m_testing, m_sending = false, m_reading = false;
    int m_mediaRequests = 0;
    QThreadPool m_player, m_displays;
    QThread *m_headsetThread = nullptr;
    bool m_headsetMuted = false;
    void watchHeadset();
    QVariantMap m_media, m_metrics, m_devices;
    QHash<QString, QVariantMap> m_pending;
    QSet<QString> m_failedDisplays;
    bool m_refreshAfterRead = false;
    quint64 m_revision = 0;
};
