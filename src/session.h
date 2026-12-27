#pragma once

#include "system_readings.h"

#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QQueue>
#include <QSet>
#include <QStringList>
#include <QVariantMap>
#include <QMap>

#include <functional>

class PanelSession final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList memoryApps READ memoryApps NOTIFY memoryAppsChanged)
    Q_PROPERTY(int volume READ volume NOTIFY audioChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY audioChanged)
    Q_PROPERTY(bool headsetMuted READ headsetMuted NOTIFY headsetMutedChanged)
    Q_PROPERTY(bool audioReady READ audioReady NOTIFY audioChanged)
    Q_PROPERTY(QVariantMap media READ media NOTIFY mediaChanged)
    Q_PROPERTY(QVariantList mediaSources READ mediaSources NOTIFY mediaSourcesChanged)
    Q_PROPERTY(QString selectedMediaSource READ selectedMediaSource NOTIFY mediaSourcesChanged)
    Q_PROPERTY(QVariantMap metrics READ metrics NOTIFY metricsChanged)
    Q_PROPERTY(QVariantMap devices READ devices NOTIFY devicesChanged)

public:
    bool headsetMuted() const { return m_headsetMuted; }
    explicit PanelSession(bool live);

    QVariantList memoryApps() const { return m_memoryApps; }
    Q_INVOKABLE void refreshMemoryApps();
    void setMemoryAppsBlocked(bool blocked);
    void refreshVolume();
    void microphoneEvent(bool deviceChanged = false);
    int volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    bool audioReady() const { return m_audioReady; }
    QVariantMap media() const { return m_media; }
    QVariantList mediaSources() const { return m_mediaSources; }
    QString selectedMediaSource() const { return m_selectedMediaSource; }
    QVariantMap metrics() const { return m_metrics; }
    QVariantMap devices() const { return m_devices; }

    Q_INVOKABLE void setVolume(int volume);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void seekMedia(qint64 milliseconds);
    Q_INVOKABLE void mediaCommand(const QString &command);
    Q_INVOKABLE bool selectMediaSource(const QString &id);
    Q_INVOKABLE void mediaCommandFor(const QString &expectedId, const QString &command);
    Q_INVOKABLE void seekMediaFor(const QString &expectedId, const QString &expectedTrack, qint64 milliseconds);
    Q_INVOKABLE void notifyTimer();
    Q_INVOKABLE void notifyReminder(const QString &text);
    Q_INVOKABLE void refreshDevices();
    Q_INVOKABLE void setBrightness(int percent, const QString &display = {});
    Q_INVOKABLE void setPowerProfile(const QString &profile);
    Q_INVOKABLE void toggleDevice(const QString &device);
    Q_INVOKABLE void openPhone();

Q_SIGNALS:
    void memoryAppsChanged();
    void headsetMutedChanged();
    void microphoneFeedback(bool muted);
    void volumeFeedback(int level, bool muted);
    void audioChanged();
    void mediaChanged();
    void mediaSourcesChanged();
    void metricsChanged();
    void devicesChanged();
    void actionFailed(const QString &message);

private Q_SLOTS:
    void playerChanged();

private:
    using ProcessResult = std::function<void(bool, const QString &)>;
    void startAudio(const QStringList &arguments, bool updating = false);
    void refreshMedia();
    void publishMedia(bool selectionChanged = false);
    void refreshMetrics();
    void updateDevices(const QVariantMap &changes);
    void runDeviceCommand(const QString &executable, const QStringList &arguments, ProcessResult finished);
    void probeDevice(const QString &device, const QString &executable, const QStringList &arguments,
                     ProcessResult finished);
    void changeDevice(const QString &device, const QString &executable, const QStringList &arguments);
    Q_SLOT void refreshBrightness();
    void publishBrightness(const QVariantList &displays);
    void sendBrightness(const QString &id, int percent, int maximum);

    QVariantList m_memoryApps;
    bool m_memoryScanning = false, m_memoryBlocked = false;
    quint64 m_memoryGeneration = 0;
    void watchHeadset();
    bool m_headsetMuted = false;
    bool m_headsetConnected = false;
    void refreshMicrophone();
    QTimer m_micDelay;
    QProcess m_micMonitor;
    QString m_micCard;
    bool m_micReading = false, m_micAgain = false, m_micKnown = false, m_micMuted = false;
    int m_micGeneration = 0;
    bool m_volumeAgain = false;
    QProcess m_audio;
    QQueue<QStringList> m_pendingAudio;
    QString m_wpctl;
    QString m_nmcli;
    QString m_bluetoothctl;
    QString m_brightnessctl;
    QString m_powerprofilesctl;
    QString m_kdeConnect;
    QHash<QString, int> m_pendingBrightness;
    QSet<QString> m_writingBrightness;
    quint64 m_brightnessRevision = 0;
    QString m_player, m_selectedMediaSource;
    QMap<QString, QVariantMap> m_mediaPlayers;
    QVariantList m_mediaSources;
    QHash<QString, QString> m_playerApps;
    QVariantMap m_media;
    QVariantMap m_metrics;
    QVariantMap m_devices;
    QSet<QString> m_deviceProbes;
    QSet<QString> m_deviceChanges;
    SystemReadings m_system;
    int m_volume = 0;
    bool m_muted = false;
    bool m_audioReady = false;
    bool m_audioUpdate = false;
    bool m_live = false;
    bool m_mediaRefreshing = false;
};
