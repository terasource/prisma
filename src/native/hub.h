#pragma once

#include <QObject>
#include <QThreadPool>
#include <QTimer>
#include <QVariantMap>
#include <functional>

namespace Platform {
using Work = std::function<QVariantMap()>;
Work radioJob(const QString &device, bool on);
QVariantMap mixer(const QVariantMap &changes);
QStringList microphoneApps();
void stopMixer();
void notify(const QString &title, const QString &body);
bool listenerSupported();
Work noticeJob(bool request);
}

class NativeHub final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap audio READ audio NOTIFY audioChanged)
    Q_PROPERTY(bool mixing READ mixing WRITE setMixing NOTIFY mixingChanged)
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)
    Q_PROPERTY(bool canListen READ canListen CONSTANT)
    Q_PROPERTY(bool listening READ listening NOTIFY listeningChanged)
    Q_PROPERTY(bool requesting READ requesting NOTIFY listeningChanged)
    Q_PROPERTY(bool quiet MEMBER m_quiet NOTIFY quietChanged)
public:
    explicit NativeHub(bool testing);
    ~NativeHub() override;
    QVariantMap audio() const { return m_audio; }
    bool mixing() const { return m_timer.isActive(); }
    void setMixing(bool active);
    Q_INVOKABLE void refreshAudio();
    Q_INVOKABLE void setPlayerVolume(const QStringList &keys, int value);
    Q_INVOKABLE void mutePlayer(const QStringList &keys, bool muted);
    Q_INVOKABLE void selectAudio(bool input, const QString &name);
    Q_INVOKABLE void post(const QString &summary, const QString &text, const QString &page);
    Q_INVOKABLE void clear();
    Q_INVOKABLE void toggleListening();
    Q_INVOKABLE bool open(const QString &id);
    QVariantList history() const;
    bool canListen() const { return !m_testing && Platform::listenerSupported(); }
    bool listening() const { return m_notices.isActive(); }
    bool requesting() const { return m_requesting; }
Q_SIGNALS:
    void mixingChanged();
    void audioChanged();
    void historyChanged();
    void listeningChanged();
    void quietChanged();
    void navigate(const QString &page);
    void failed(const QString &reason);
private:
    void change(const QStringList &keys, const QString &field, const QVariant &value);
    void readNotices(bool request);
    QTimer m_timer, m_notices, m_routes;
    QThreadPool m_worker;
    QVariantMap m_audio, m_changes;
    QVariantList m_local, m_external;
    bool m_testing, m_polling = false, m_requesting = false, m_quiet = false;
    int m_generation = 0;
};
