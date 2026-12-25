#include "screen_recorder.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>

#include <csignal>

ScreenRecorder::ScreenRecorder(bool live, QObject *parent)
    : QObject(parent), m_program(live ? QStandardPaths::findExecutable(QStringLiteral("gpu-screen-recorder")) : QString())
{
    m_process.setProcessChannelMode(QProcess::MergedChannels);
    connect(&m_process, &QProcess::finished, this, &ScreenRecorder::ended);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            ended();
    });
}

ScreenRecorder::~ScreenRecorder()
{
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        ::kill(pid_t(m_process.processId()), SIGINT);
        if (!m_process.waitForFinished(5000))
            m_process.kill();
        m_process.waitForFinished(500);
    }
}

QStringList ScreenRecorder::arguments(const QString &output, bool sound, bool microphone, const QString &file)
{
    QStringList arguments{QStringLiteral("-w"), output, QStringLiteral("-f"), QStringLiteral("60")};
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

void ScreenRecorder::start(const QString &output, bool sound, bool microphone)
{
    static const QRegularExpression display(QStringLiteral("^[A-Za-z0-9-]{2,40}$"));
    if (!available() || m_process.state() != QProcess::NotRunning)
        return;
    const auto videos = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation);
    const QDir folder((videos.isEmpty() ? QDir::homePath() : videos) + QStringLiteral("/Screencasts"));
    if (!display.match(output).hasMatch() || !folder.mkpath(QStringLiteral("."))) {
        Q_EMIT failed(output);
        return;
    }
    m_file = folder.filePath(QStringLiteral("Prizma_") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss"))
                             + QStringLiteral(".mp4"));
    m_startedAt = QDateTime::currentMSecsSinceEpoch();
    m_process.start(m_program, arguments(output, sound, microphone, m_file));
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
