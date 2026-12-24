#pragma once

#include <QObject>
#include <QSettings>
#include <QProcess>
#include <QTemporaryDir>
#include <QTimer>
#include <memory>
#include <QVariantList>

class WorkspaceLibrary final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList recentFiles READ recentFiles NOTIFY recentFilesChanged)
    Q_PROPERTY(QVariantList sites READ sites NOTIFY sitesChanged)

    Q_PROPERTY(QString voiceStatus READ voiceStatus NOTIFY voiceStatusChanged)

public:
    explicit WorkspaceLibrary(QObject *parent = nullptr);

    QString voiceStatus() const { return m_voiceStatus; }
    Q_INVOKABLE void startVoiceSearch();
    Q_INVOKABLE void cancelVoiceSearch();

    QVariantList recentFiles() const { return m_recentFiles; }
    QVariantList sites() const { return m_sites; }

    Q_INVOKABLE void refreshRecentFiles();
    Q_INVOKABLE bool openRecentFile(const QString &path) const;
    Q_INVOKABLE bool saveSite(int index, const QString &name, const QString &address);
    Q_INVOKABLE bool removeSite(int index);
    Q_INVOKABLE bool openSite(int index) const;

Q_SIGNALS:
    void recentFilesChanged();
    void sitesChanged();
    void voiceStatusChanged();
    void voiceResult(const QString &text);
    void voiceError(const QString &message);

private:
    void finishVoiceStage(int code, QProcess::ExitStatus status);
    void failVoiceSearch(const QString &message);
    QString m_voiceStatus;
    QString m_voiceModel;
    QString m_voiceDecoder;
    std::unique_ptr<QTemporaryDir> m_voiceDirectory;
    QProcess m_voiceProcess;
    QTimer m_voiceTimeout;
    bool m_transcribing = false;
    QSettings m_settings;
    QVariantList m_recentFiles;
    QVariantList m_sites;
};
