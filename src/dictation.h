#pragma once

#include <QCryptographicHash>
#include <QFile>
#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariantList>

#include <memory>

class QNetworkReply;
class QTemporaryDir;

// Speech to text with whisper.cpp. The sound never leaves this computer and is deleted once it was read.
class Dictation final : public QObject
{
    Q_OBJECT
    // Programs to record and recognise with are there.
    Q_PROPERTY(bool available READ available CONSTANT)
    // A language model is there. None comes with Prizma; it is fetched from the settings if wanted.
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    // "", "listening", "writing" or "fetching".
    Q_PROPERTY(QString stage READ stage NOTIFY changed)
    Q_PROPERTY(int fetched READ fetched NOTIFY changed) // Percent.
    // { id, size in megabytes, has, chosen, fetching, suggested }
    Q_PROPERTY(QVariantList models READ models NOTIFY changed)

public:
    // Without a folder nothing is ever recorded.
    explicit Dictation(const QString &folder, QObject *parent = nullptr);
    ~Dictation() override;
    bool available() const { return !m_engine.isEmpty() && !m_microphone.isEmpty(); }
    bool ready() const;
    QString stage() const { return m_stage; }
    int fetched() const { return m_percent; }
    QVariantList models() const;
    Q_INVOKABLE void choose(const QString &id);
    Q_INVOKABLE bool remove(const QString &id);
    Q_INVOKABLE void toggle(const QString &language);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void fetch(const QString &id);
    static QString tidy(const QString &text);

Q_SIGNALS:
    void changed();
    void heard(const QString &text);
    void silent();
    void failed(const QString &reason);

private:
    struct Model { const char *id, *name, *address, *digest; qint64 size; };
    static const QList<Model> &known();
    const Model *model() const; // The chosen one if it is there, or else any that is.
    static const Model *find(const QString &id);
    QString pathOf(const Model &model) const;
    void setStage(const QString &stage);
    void clean();
    void recognise();
    void fetchNext(const QList<Model> &wanted);
    QString m_folder, m_engine, m_microphone, m_language, m_stage, m_choice, m_fetching;
    bool m_ownEngine = false;
    int m_percent = 0;
    QProcess m_process;
    QTimer m_limit;
    std::unique_ptr<QTemporaryDir> m_sound;
    QNetworkAccessManager m_network;
    QPointer<QNetworkReply> m_reply;
};
