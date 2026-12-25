#pragma once

#include <QObject>
#include <QProcess>
#include <QUrl>

// Records one display with gpu-screen-recorder, which encodes on the graphics card.
class ScreenRecorder final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool recording READ recording NOTIFY recordingChanged)
    Q_PROPERTY(qint64 startedAt READ startedAt NOTIFY recordingChanged)

public:
    explicit ScreenRecorder(bool live, QObject *parent = nullptr);
    ~ScreenRecorder() override; // Finishes a running recording, so its file can be played.
    bool available() const { return !m_program.isEmpty(); }
    bool recording() const { return m_startedAt > 0; }
    qint64 startedAt() const { return m_startedAt; }
    Q_INVOKABLE void start(const QString &output, bool sound, bool microphone);
    Q_INVOKABLE void stop();
    // False when the file has been moved or deleted meanwhile.
    Q_INVOKABLE bool open(const QUrl &file) const;
    static QStringList arguments(const QString &output, bool sound, bool microphone, const QString &file);

Q_SIGNALS:
    void recordingChanged();
    void saved(const QUrl &file);
    void failed(const QString &reason);

private:
    void ended();
    QString m_program, m_file;
    QProcess m_process;
    qint64 m_startedAt = 0;
};
