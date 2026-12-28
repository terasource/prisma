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
    // The last seconds are held in memory only; nothing reaches the disk before saveMoment().
    Q_PROPERTY(bool remembering READ remembering NOTIFY rememberingChanged)
    Q_PROPERTY(bool momentReady READ momentReady NOTIFY momentStateChanged)
    Q_PROPERTY(bool momentSaving READ momentSaving NOTIFY momentStateChanged)

public:
    explicit ScreenRecorder(bool live, QObject *parent = nullptr);
    ~ScreenRecorder() override; // Finishes a running recording, so its file can be played.
    bool available() const { return !m_program.isEmpty(); }
    bool recording() const { return m_startedAt > 0; }
    qint64 startedAt() const { return m_startedAt; }
    Q_INVOKABLE void start(const QString &output, bool sound, bool microphone);
    Q_INVOKABLE void stop();
    bool remembering() const { return !m_wanted.isEmpty() && m_memory.state() != QProcess::NotRunning; }
    bool momentReady() const { return !m_wanted.isEmpty() && m_memory.state() == QProcess::Running && m_memory.arguments() == m_wanted; }
    bool momentSaving() const { return m_saving; }
    // Keeps the last seconds of a display at hand. An empty output ends it.
    Q_INVOKABLE void remember(const QString &output, bool sound, bool microphone, int seconds);
    Q_INVOKABLE void saveMoment();
    // False when the file has been moved or deleted meanwhile.
    Q_INVOKABLE bool open(const QUrl &file) const;
    // An empty folder means the usual one below Videos.
    Q_INVOKABLE void tune(int fps, const QString &quality, const QString &folder);
    static QStringList arguments(const QString &output, bool sound, bool microphone, const QString &file, int fps = 60, const QString &quality = {});
    static QStringList memoryArguments(const QString &output, bool sound, bool microphone, int seconds, const QString &folder, int fps = 60, const QString &quality = {});

Q_SIGNALS:
    void recordingChanged();
    void saved(const QUrl &file);
    void rememberingChanged();
    void momentStateChanged();
    void momentSaved(const QUrl &file);
    void momentFailed();
    void failed(const QString &reason);

private:
    void ended();
    void memoryEnded();
    void beginMemory();
    QString folder() const;
    QString m_program, m_file;
    QProcess m_process, m_memory;
    QStringList m_wanted; // What the memory should run with.
    bool m_saving = false;
    int m_fps = 60;
    QString m_quality, m_folder;
    qint64 m_startedAt = 0;
};
