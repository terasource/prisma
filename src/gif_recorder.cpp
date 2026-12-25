#include "gif_recorder.h"

#include <KSystemClipboard>
#include <LayerShellQt/Window>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QScreen>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <algorithm>
#include <csignal>
#include <utility>

namespace {
constexpr int longest = 20000; // Longer ones get too large to send.
}

GifRecorder::GifRecorder(QQmlEngine *engine, qreal scale, QObject *parent)
    : QObject(parent), m_engine(engine), m_scale(scale),
      m_recorder(engine ? QStandardPaths::findExecutable(QStringLiteral("gpu-screen-recorder")) : QString()),
      m_converter(engine ? QStandardPaths::findExecutable(QStringLiteral("ffmpeg")) : QString())
{
    m_process.setStandardOutputFile(QProcess::nullDevice());
    m_process.setStandardErrorFile(QProcess::nullDevice());
    connect(&m_process, &QProcess::finished, this, &GifRecorder::recorded);
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            recorded();
    });
    m_limit.setSingleShot(true);
    m_limit.setInterval(longest);
    connect(&m_limit, &QTimer::timeout, this, &GifRecorder::stop);
}

GifRecorder::~GifRecorder()
{
    m_process.disconnect(this);
    if (m_process.state() != QProcess::NotRunning) {
        ::kill(pid_t(m_process.processId()), SIGINT);
        if (!m_process.waitForFinished(2000))
            m_process.kill();
        m_process.waitForFinished(500);
    }
    clear();
}

QRect GifRecorder::desktopArea(const QRectF &area, const QPoint &origin, qreal scale)
{
    const auto even = [](qreal size) { return std::max(2, int(size) / 2 * 2); };
    return {origin.x() + qRound(area.x() * scale), origin.y() + qRound(area.y() * scale), even(area.width() * scale), even(area.height() * scale)};
}

QStringList GifRecorder::recordArguments(const QRect &area, const QString &file)
{
    return {QStringLiteral("-w"), QStringLiteral("region"), QStringLiteral("-region"),
            QStringLiteral("%1x%2+%3+%4").arg(area.width()).arg(area.height()).arg(area.x()).arg(area.y()),
            QStringLiteral("-f"), QStringLiteral("30"), QStringLiteral("-o"), file};
}

void GifRecorder::tune(int seconds, int fps, int width)
{
    m_limit.setInterval(std::clamp(seconds, 5, 40) * 1000);
    m_fps = std::clamp(fps, 8, 25);
    m_width = std::clamp(width, 320, 1200);
}

QStringList GifRecorder::convertArguments(const QString &video, const QString &picture, int fps, int width)
{
    // One palette made for these very pictures, and only the part that changed is stored for each.
    return {QStringLiteral("-v"), QStringLiteral("error"), QStringLiteral("-y"), QStringLiteral("-i"), video, QStringLiteral("-vf"),
            QStringLiteral("fps=%1,scale='min(%2,iw)':-2:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle").arg(fps).arg(width),
            QStringLiteral("-loop"), QStringLiteral("0"), picture};
}

QQuickWindow *GifRecorder::overlay(QScreen *screen, bool framing, const QRectF &area)
{
    QQmlComponent component(m_engine, QUrl(QStringLiteral("qrc:/panel/RegionPicker.qml")));
    auto *object = component.createWithInitialProperties({{QStringLiteral("framing"), framing}, {QStringLiteral("area"), area}});
    auto *window = qobject_cast<QQuickWindow *>(object);
    if (!window) {
        qWarning() << component.errors();
        delete object;
        return nullptr;
    }
    window->setScreen(screen);
    if (QGuiApplication::platformName().startsWith(u"wayland")) {
        auto *surface = LayerShellQt::Window::get(window);
        surface->setScope(QStringLiteral("prizma-region"));
        surface->setScreen(screen);
        surface->setLayer(LayerShellQt::Window::LayerOverlay);
        surface->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom
                                                          | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
        surface->setExclusiveZone(-1);
        surface->setKeyboardInteractivity(framing ? LayerShellQt::Window::KeyboardInteractivityNone : LayerShellQt::Window::KeyboardInteractivityExclusive);
    }
    if (!framing) {
        connect(window, SIGNAL(chosen(QRectF)), this, SLOT(choose(QRectF)));
        connect(window, SIGNAL(cancelled()), this, SLOT(cancel()));
    }
    m_windows.append(window);
    window->show();
    return window;
}

void GifRecorder::clear()
{
    for (const auto &window : std::exchange(m_windows, {})) {
        if (window) {
            window->hide();
            window->deleteLater();
        }
    }
}

void GifRecorder::pick()
{
    if (!available() || recording() || m_making || !m_windows.isEmpty())
        return;
    for (auto *screen : QGuiApplication::screens())
        overlay(screen, false, {});
}

void GifRecorder::cancel() { clear(); }

void GifRecorder::choose(const QRectF &area)
{
    const auto *window = qobject_cast<QQuickWindow *>(sender());
    if (!window)
        return;
    auto *screen = window->screen();
    const auto place = desktopArea(area, screen->geometry().topLeft(), m_scale);
    clear();
    overlay(screen, true, area);
    // The shades are gone from the display before the first frame.
    QTimer::singleShot(250, this, [this, place] { record(place); });
}

void GifRecorder::record(const QRect &area)
{
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    m_folder = std::make_unique<QTemporaryDir>((runtime.isEmpty() ? QDir::tempPath() : runtime) + QStringLiteral("/prizma-gif-XXXXXX"));
    if (!m_folder->isValid()) {
        clear();
        Q_EMIT failed();
        return;
    }
    m_startedAt = QDateTime::currentMSecsSinceEpoch();
    m_process.start(m_recorder, recordArguments(area, m_folder->filePath(QStringLiteral("clip.mp4"))));
    m_limit.start();
    Q_EMIT changed();
}

void GifRecorder::stop()
{
    m_limit.stop();
    if (m_process.state() == QProcess::Running)
        ::kill(pid_t(m_process.processId()), SIGINT);
}

void GifRecorder::recorded()
{
    if (!recording())
        return;
    m_limit.stop();
    clear();
    m_startedAt = 0;
    const auto pictures = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    const QDir folder((pictures.isEmpty() ? QDir::homePath() : pictures) + QStringLiteral("/Prizma"));
    const auto clip = m_folder->filePath(QStringLiteral("clip.mp4"));
    if (QFileInfo(clip).size() < 500 || !folder.mkpath(QStringLiteral("."))) {
        m_folder.reset();
        Q_EMIT changed();
        Q_EMIT failed();
        return;
    }
    const auto file = folder.filePath(QStringLiteral("Prizma_") + QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd_HH-mm-ss")) + QStringLiteral(".gif"));
    m_making = true;
    Q_EMIT changed();
    auto *converter = new QProcess(this);
    const auto finish = [this, converter, file](bool worked) {
        converter->deleteLater();
        m_folder.reset();
        m_making = false;
        Q_EMIT changed();
        if (!worked || QFileInfo(file).size() < 100) {
            Q_EMIT failed();
            return;
        }
        // As a file, which is what chats and file managers paste.
        auto *data = new QMimeData;
        data->setUrls({QUrl::fromLocalFile(file)});
        KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
        Q_EMIT saved(QUrl::fromLocalFile(file));
    };
    connect(converter, &QProcess::finished, this,
            [finish](int code, QProcess::ExitStatus status) { finish(status == QProcess::NormalExit && code == 0); });
    connect(converter, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    converter->setStandardOutputFile(QProcess::nullDevice());
    converter->setStandardErrorFile(QProcess::nullDevice());
    converter->start(m_converter, convertArguments(clip, file, m_fps, m_width));
}
