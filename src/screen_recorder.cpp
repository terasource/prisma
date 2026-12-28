#include "screen_recorder.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>

#include <algorithm>
#include <csignal>
#include <utility>

ScreenRecorder::ScreenRecorder(bool live, QObject *parent)
    : QObject(parent), m_program(live ? QStandardPaths::findExecutable(QStringLiteral("gpu-screen-recorder")) : QString())
{
    m_process.setProcessChannelMode(QProcess::MergedChannels);
    connect(&m_process, &QProcess::finished, this, &ScreenRecorder::ended);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            ended();
    });
    // Only paths of finished files are written there.
    m_memory.setProcessChannelMode(QProcess::SeparateChannels);
    m_memory.setStandardErrorFile(QProcess::nullDevice());
    connect(&m_memory, &QProcess::started, this, &ScreenRecorder::rememberingChanged);
    connect(&m_memory, &QProcess::stateChanged, this, &ScreenRecorder::momentStateChanged);
    connect(&m_memory, &QProcess::finished, this, &ScreenRecorder::memoryEnded);
    connect(&m_memory, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            memoryEnded();
    });
    connect(&m_memory, &QProcess::readyReadStandardOutput, this, [this] {
        while (m_memory.canReadLine()) {
            const auto file = QString::fromUtf8(m_memory.readLine()).trimmed();
            if (!file.startsWith(u'/') || !QFileInfo::exists(file))
                continue;
            m_saving = false;
            Q_EMIT momentStateChanged();
            Q_EMIT momentSaved(QUrl::fromLocalFile(file));
        }
    });
}

ScreenRecorder::~ScreenRecorder()
{
    m_memory.disconnect(this);
    if (m_memory.state() != QProcess::NotRunning) {
        ::kill(pid_t(m_memory.processId()), SIGINT);
        if (!m_memory.waitForFinished(2000))
            m_memory.kill();
        m_memory.waitForFinished(500);
    }
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        ::kill(pid_t(m_process.processId()), SIGINT);
        if (!m_process.waitForFinished(5000))
            m_process.kill();
        m_process.waitForFinished(500);
    }
}

QStringList ScreenRecorder::arguments(const QString &output, bool sound, bool microphone, const QString &file, int fps, const QString &quality)
{
    QStringList arguments{QStringLiteral("-w"), output, QStringLiteral("-f"), QString::number(fps)};
    if (!quality.isEmpty() && quality != u"very_high")
        arguments << QStringLiteral("-q") << quality;
    QStringList sources;
    if (sound)
        sources.append(QStringLiteral("default_output"));
    if (microphone)
        sources.append(QStringLiteral("default_input"));
    // Joined with a bar they are mixed into one track, which every player plays.
    if (!sources.isEmpty())
        arguments << QStringLiteral("-a") << sources.join(u'|');
    return arguments << QStringLiteral("-o") << file;
}

QStringList ScreenRecorder::memoryArguments(const QString &output, bool sound, bool microphone, int seconds, const QString &folder, int fps, const QString &quality)
{
    auto list = arguments(output, sound, microphone, folder, fps, quality);
    list.insert(list.size() - 2, QStringLiteral("-c"));
    list.insert(list.size() - 2, QStringLiteral("mp4"));
    list.insert(list.size() - 2, QStringLiteral("-r"));
    list.insert(list.size() - 2, QString::number(std::clamp(seconds, 10, 300)));
    return list;
}

void ScreenRecorder::tune(int fps, const QString &quality, const QString &folder)
{
    static const QStringList known{QStringLiteral("medium"), QStringLiteral("high"), QStringLiteral("very_high"), QStringLiteral("ultra")};
    m_fps = std::clamp(fps, 30, 120);
    m_quality = known.contains(quality) ? quality : QString();
    m_folder = QDir::isAbsolutePath(folder) ? folder : QString();
}

QString ScreenRecorder::folder() const
{
    // One that is gone, such as on an unplugged disk, must not cost the recording.
    if (!m_folder.isEmpty() && QFileInfo(m_folder).isDir() && QFileInfo(m_folder).isWritable())
        return m_folder;
    const auto videos = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
    const QDir folder((videos.isEmpty() ? QDir::homePath() : videos) + QStringLiteral("/Screencasts"));
    return folder.mkpath(QStringLiteral(".")) ? folder.path() : QString();
}

void ScreenRecorder::remember(const QString &output, bool sound, bool microphone, int seconds)
{
    static const QRegularExpression display(QStringLiteral("^[A-Za-z0-9-]{2,40}$"));
    QStringList wanted;
    if (available() && display.match(output).hasMatch()) {
        const auto place = folder();
        if (!place.isEmpty())
            wanted = memoryArguments(output, sound, microphone, seconds, place, m_fps, m_quality);
    }
    if (wanted == m_wanted)
        return;
    m_wanted = wanted;
    if (m_memory.state() == QProcess::NotRunning)
        beginMemory();
    else
        ::kill(pid_t(m_memory.processId()), SIGINT); // The next one begins once this has gone.
    Q_EMIT rememberingChanged();
    Q_EMIT momentStateChanged();
}

void ScreenRecorder::beginMemory()
{
    if (!m_wanted.isEmpty())
        m_memory.start(m_program, m_wanted);
}

void ScreenRecorder::memoryEnded()
{
    if (std::exchange(m_saving, false))
        Q_EMIT momentFailed();
    // One that ends by itself is not tried again until something is asked anew.
    if (!m_wanted.isEmpty() && m_memory.arguments() == m_wanted) {
        m_wanted.clear();
        Q_EMIT momentFailed();
    } else {
        beginMemory();
    }
    Q_EMIT rememberingChanged();
    Q_EMIT momentStateChanged();
}

void ScreenRecorder::saveMoment()
{
    if (!momentReady() || m_saving)
        return;
    m_saving = true;
    Q_EMIT momentStateChanged();
    if (::kill(pid_t(m_memory.processId()), SIGUSR1) != 0) {
        m_saving = false;
        Q_EMIT momentStateChanged();
        Q_EMIT momentFailed();
    }
}

void ScreenRecorder::start(const QString &output, bool sound, bool microphone)
{
    static const QRegularExpression display(QStringLiteral("^[A-Za-z0-9-]{2,40}$"));
    if (!available() || m_process.state() != QProcess::NotRunning)
        return;
    const QDir folder(this->folder());
    if (!display.match(output).hasMatch() || this->folder().isEmpty()) {
        Q_EMIT failed(output);
        return;
    }
    m_file = folder.filePath(QStringLiteral("Prizma_") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss"))
                             + QStringLiteral(".mp4"));
    m_startedAt = QDateTime::currentMSecsSinceEpoch();
    m_process.start(m_program, arguments(output, sound, microphone, m_file, m_fps, m_quality));
    Q_EMIT recordingChanged();
}

bool ScreenRecorder::open(const QUrl &file) const
{
    return file.isLocalFile() && QFileInfo::exists(file.toLocalFile()) && QDesktopServices::openUrl(file);
}

void ScreenRecorder::stop()
{
    // An interrupt lets it write the end of the file.
    if (m_process.state() == QProcess::Running)
        ::kill(pid_t(m_process.processId()), SIGINT);
}

void ScreenRecorder::ended()
{
    if (!recording())
        return;
    const auto report = QString::fromUtf8(m_process.readAll()).trimmed().section(u'\n', -1).left(200);
    m_startedAt = 0;
    Q_EMIT recordingChanged();
    if (QFileInfo(m_file).size() > 1000)
        Q_EMIT saved(QUrl::fromLocalFile(m_file));
    else
        Q_EMIT failed(report);
}
