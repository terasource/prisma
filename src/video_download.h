#pragma once

#include <QObject>
#include <QPointer>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QTemporaryFile>
#include <QTimer>
#include <memory>

// One explicit transfer, no persistent URL or automatic clipboard/network work.
// The caller attests that the video is authorized and contains no protected music.
class VideoDownload final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(double progress READ progress NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
public:
    VideoDownload(QString folder, bool enabled, QNetworkAccessManager *testNetwork = nullptr);
    ~VideoDownload() override;
    bool available() const;
    bool busy() const { return !m_reply.isNull(); }
    double progress() const { return m_progress; }
    QString status() const { return m_status; }
    Q_INVOKABLE bool start(const QString &link, bool authorized);
    Q_INVOKABLE void cancel();
    void setBlocked(bool blocked);
Q_SIGNALS:
    void changed();
private:
    bool validateResponse();
    void receive();
    void complete();
    void stop(const QString &status, double progress = 0);
    bool fail(const QString &status);
    const QString m_folder;
    const bool m_enabled;
    bool m_blocked = false;
    QNetworkAccessManager m_network;
    QNetworkAccessManager *m_transport;
    QPointer<QNetworkReply> m_reply;
    std::unique_ptr<QTemporaryFile> m_file;
    QTimer m_deadline;
    QString m_destination, m_status, m_extension;
    QByteArray m_header;
    qint64 m_expected = 0, m_received = 0;
    double m_progress = 0;
};
