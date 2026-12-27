#pragma once
#include <QHash>

#include <QJsonArray>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QDeadlineTimer>
#include <QUrl>
#include <QVariantList>
#include <QWebSocket>

class DeviceStudio final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap audio READ audio NOTIFY audioChanged)
    // True while the mixer is open; only then are changes of other programs followed at once.
    Q_PROPERTY(bool mixing MEMBER m_mixing)
    Q_PROPERTY(QVariantList phones READ phones NOTIFY phonesChanged)
    Q_PROPERTY(QString phoneState READ phoneState NOTIFY phonesChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(bool measuring READ measuring NOTIFY meterChanged)
    Q_PROPERTY(qreal level READ level NOTIFY meterChanged)
    Q_PROPERTY(QString obsState READ obsState NOTIFY obsChanged)
    Q_PROPERTY(QString obsConnection READ obsConnection NOTIFY obsChanged)
    Q_PROPERTY(qint64 obsConnectionAt READ obsConnectionAt NOTIFY obsChanged)
    Q_PROPERTY(bool obsConnecting READ obsConnecting NOTIFY obsChanged)
    Q_PROPERTY(bool recordPending READ recordPending NOTIFY obsChanged)
    Q_PROPERTY(bool streamPending READ streamPending NOTIFY obsChanged)
    Q_PROPERTY(bool recordKnown READ recordKnown NOTIFY obsChanged)
    Q_PROPERTY(bool streamKnown READ streamKnown NOTIFY obsChanged)
    Q_PROPERTY(bool obsReady READ obsReady NOTIFY obsChanged)
    Q_PROPERTY(bool recording READ recording NOTIFY obsChanged)
    Q_PROPERTY(qint64 liveSince READ liveSince NOTIFY obsChanged)
    Q_PROPERTY(bool streaming READ streaming NOTIFY obsChanged)
public:
    explicit DeviceStudio(QObject *parent = nullptr);
    ~DeviceStudio() override;
    QVariantMap audio() const { return m_audio; }
    QVariantList phones() const { return m_phones; }
    QString phoneState() const { return m_phoneState; }
    QString status() const { return m_status; }
    bool measuring() const { return m_meter.state() != QProcess::NotRunning; }
    qreal level() const { return m_level; }
    QString obsState() const { return m_obsState; }
    QString obsConnection() const { return m_obsConnection; }
    qint64 obsConnectionAt() const { return m_obsConnectionAt; }
    bool obsConnecting() const { return m_obsConnection == u"connecting" || m_obsConnection == u"identifying"; }
    bool recordPending() const { return !m_outputs[0].commandId.isEmpty(); }
    bool streamPending() const { return !m_outputs[1].commandId.isEmpty(); }
    bool recordKnown() const { return m_outputs[0].known; }
    bool streamKnown() const { return m_outputs[1].known; }
    bool obsReady() const { return m_obsReady; }
    bool recording() const { return m_recording; }
    qint64 liveSince() const { return m_liveSince; }
    bool streaming() const { return m_streaming; }

    Q_INVOKABLE void refreshAudio();
    Q_INVOKABLE void refreshPhones();
    Q_INVOKABLE void selectAudio(bool input, const QString &name);
    Q_INVOKABLE void muteAudio(bool input);
    Q_INVOKABLE void muteStream(int index, bool muted);
    Q_INVOKABLE void setPlayerVolume(const QVariantList &indexes, int percent);
    Q_INVOKABLE void mutePlayer(const QVariantList &indexes, bool muted);
    // The programs that play sound, from pactl's list of streams; one entry per program.
    static QVariantList players(const QJsonArray &streams);
    void followAudio();
    Q_INVOKABLE void startMeter();
    Q_INVOKABLE void stopMeter();
    Q_INVOKABLE void testSpeaker();
    Q_INVOKABLE void setPhonePlugin(const QString &id, const QString &plugin, bool enabled);
    Q_INVOKABLE void ring(const QString &id);
    Q_INVOKABLE void share(const QString &id, const QUrl &file);
    Q_INVOKABLE void openPhoneSettings();
    Q_INVOKABLE QString phoneLaunchCommand(const QString &desktopId) const;
    Q_INVOKABLE void editPhoneShortcuts(const QString &deviceId);
    Q_INVOKABLE void openObs();
    Q_INVOKABLE void connectObs(int port, const QString &password);
    Q_INVOKABLE void disconnectObs();
    Q_INVOKABLE void refreshObsOutputs();
    Q_INVOKABLE void setObsOutput(bool stream, bool active);

Q_SIGNALS:
    void outputLevelChanged();
    void inputLevelChanged(bool deviceChanged);
    void audioChanged();
    void phonesChanged();
    void statusChanged();
    void meterChanged();
    void obsChanged();
private:
    void setStatus(const QString &message);
    void run(const QString &program, const QStringList &args, const QString &success);
    bool canPhone(const QString &id, const QString &plugin) const;
    void obsMessage(const QString &message);
    QString obsRequest(const QString &type);
    void resetObs(const QString &connection, const QString &state);
    void failObs(const QString &connection, const QString &state);
    void readObsOutput(int index, bool active, qint64 duration = -1);
    void queryObsOutput(int index);
    void checkObsOutputDeadlines();
    struct OutputState {
        bool known = false, requested = false;
        QString commandId, statusId;
        QDeadlineTimer commandDeadline, statusDeadline;
    };

    QHash<int, bool> m_streamTargets;
    bool m_audioAgain = false;
    QVariantMap m_audio;
    QVariantList m_phones;
    QString m_phoneState, m_status;
    bool m_mixing = false, m_audioBusy = false, m_phonesBusy = false;
    QProcess m_meter, m_audioEvents;
    QTimer m_audioSettle;
    qreal m_level = 0;
    QByteArray m_partial;
    QWebSocket m_socket;
    QString m_password, m_obsState;
    QString m_obsConnection = QStringLiteral("disconnected");
    QTimer m_obsHandshake, m_obsOutputTimer;
    OutputState m_outputs[2];
    bool m_obsReady = false, m_recording = false, m_streaming = false;
    qint64 m_liveSince = 0;
    qint64 m_obsConnectionAt = 0;
    int m_request = 0;
};
