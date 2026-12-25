#pragma once

#include <QCryptographicHash>
#include <QFile>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>

#include <memory>

class QNetworkReply;
class QTemporaryDir;

// Speech to text with whisper.cpp. The sound never leaves this computer and is deleted once it was read.
class Dictation final : public QObject
{
    Q_OBJECT
    // Programs to record and recognise with are there.
    Q_PROPERTY(bool available READ available CONSTANT)
    // The language model has been fetched.
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    // "", "listening", "writing" or "fetching".
    Q_PROPERTY(QString stage READ stage NOTIFY changed)
    Q_PROPERTY(int fetched READ fetched NOTIFY changed) // Percent.
    Q_PROPERTY(int modelSize READ modelSize CONSTANT) // Megabytes.

public:
    // Without a folder nothing is ever recorded.
    explicit Dictation(const QString &folder, QObject *parent = nullptr);
    ~Dictation() override;
    bool available() const { return !m_engine.isEmpty() && !m_microphone.isEmpty(); }
    bool ready() const;
    QString stage() const { return m_stage; }
    int fetched() const { return m_percent; }
    int modelSize() const;
    Q_INVOKABLE void toggle(const QString &language);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void fetch();
    static QString tidy(const QString &text);

Q_SIGNALS:
    void changed();
    void heard(const QString &text);
    void silent();
    void failed(const QString &reason);

private:
    struct Model { const char *name, *address, *digest; qint64 size; };
    const Model &model() const;
    QString pathOf(const Model &model) const;
    void setStage(const QString &stage);
    void clean();
    void recognise();
    void fetchNext(const QList<Model> &wanted);
    QString m_folder, m_engine, m_microphone, m_language, m_stage;
    bool m_ownEngine = false;
    int m_percent = 0;
    QProcess m_process;
    QTimer m_limit;
    std::unique_ptr<QTemporaryDir> m_sound;
    QNetworkAccessManager m_network;
    QPointer<QNetworkReply> m_reply;
};
