#include "screen_tools.h"

#include <KSystemClipboard>
#include <QColor>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFile>
#include <QMimeData>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>

#include <limits>

ScreenTools::ScreenTools(bool live, QObject *parent) : QObject(parent), m_live(live) {}

void ScreenTools::setBusy(bool busy)
{
    if (busy != m_busy) {
        m_busy = busy;
        Q_EMIT busyChanged();
    }
}

bool ScreenTools::captureCurrent(quint64 generation) const
{
    return m_live && !m_blocked && m_busy && generation == m_captureGeneration;
}

void ScreenTools::finishCapture(quint64 generation)
{
    if (!captureCurrent(generation)) return;
    m_captureProcess.clear();
    m_codeReadRequest.clear();
    setBusy(false);
}

void ScreenTools::invalidateCapture()
{
    // Revoke authority before killing the old process or emitting a public signal.
    ++m_captureGeneration;
    m_codeReadRequest.clear();
    const auto process = m_captureProcess;
    m_captureProcess.clear();
    if (process) process->kill();
    setBusy(false);
}

void ScreenTools::setBlocked(bool blocked)
{
    if (blocked == m_blocked) return;
    m_blocked = blocked;
    if (!blocked) return;
    ++m_privacyGeneration;
    invalidateCapture();
    const auto draws = m_draws;
    for (auto *process : draws) process->kill();
}

void ScreenTools::cancelCodeRead(const QString &request)
{
    if (!request.isEmpty() && request == m_codeReadRequest) invalidateCapture();
}

void ScreenTools::copy(const QString &text)
{
    if (!m_live || m_blocked) return;
    auto *data = new QMimeData;
    data->setText(text);
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
}

void ScreenTools::pickColor()
{
    if (!m_live || m_blocked || m_busy)
        return;
    const auto generation = ++m_captureGeneration;
    setBusy(true);
    if (!captureCurrent(generation)) return;
    const auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/ColorPicker"),
                                                        QStringLiteral("org.kde.kwin.ColorPicker"), QStringLiteral("pick"));
    // The answer comes when the user clicks, however long that takes.
    auto *watcher = new QDBusPendingCallWatcher(
        QDBusConnection::sessionBus().asyncCall(message, std::numeric_limits<int>::max()), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, generation](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        if (!captureCurrent(generation)) return;
        const auto reply = call->reply();
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty()) {
            finishCapture(generation);
            return; // Esc.
        }
        uint value = 0;
        const auto argument = reply.arguments().constFirst().value<QDBusArgument>();
        argument.beginStructure();
        argument >> value;
        argument.endStructure();
        const auto name = QColor::fromRgba(value).name(QColor::HexRgb).toUpper();
        copy(name);
        if (captureCurrent(generation)) Q_EMIT colorCopied(name);
        finishCapture(generation);
    });
}

QPair<QString, QString> ScreenTools::languages(const QStringList &folders)
{
    QPair<QString, QString> best;
    int most = 0;
    for (const auto &folder : folders) {
        QStringList found;
        for (const auto *language : {"tur", "eng"}) {
            if (QFile::exists(QDir(folder).filePath(QLatin1String(language) + QStringLiteral(".traineddata"))))
                found.append(QLatin1String(language));
        }
        if (found.size() > most) {
            most = int(found.size());
            best = {folder, found.join(u'+')};
        }
    }
    return best;
}

QImage ScreenTools::readable(const QImage &picture)
{
    // Letters on a screen are small; recognition was made for scanned pages.
    const auto grey = picture.convertToFormat(QImage::Format_Grayscale8);
    return grey.height() < 1100 && grey.width() < 2600 ? grey.scaled(grey.size() * 2, Qt::KeepAspectRatio, Qt::SmoothTransformation) : grey;
}

QString ScreenTools::tidy(const QString &text)
{
    QStringList lines;
    for (const auto &line : text.split(u'\n')) {
        auto kept = line;
        kept.remove(QChar(u'\f'));
        while (!kept.isEmpty() && kept.back().isSpace())
            kept.chop(1);
        if (!kept.isEmpty() || (!lines.isEmpty() && !lines.constLast().isEmpty()))
            lines.append(kept);
    }
    while (!lines.isEmpty() && lines.constLast().isEmpty())
        lines.removeLast();
    return lines.join(u'\n');
}

void ScreenTools::copyText() { capture(false); }
void ScreenTools::readCode(const QString &request)
{
    if (!request.isEmpty() && request.size() <= 32) capture(true, request);
}

QString ScreenTools::clipboardText() const
{
    const auto text = m_live && !m_blocked ? KSystemClipboard::instance()->text(QClipboard::Clipboard).trimmed() : QString();
    return text.size() <= 1000 ? text : QString();
}

void ScreenTools::drawCode(const QString &request, const QString &text)
{
    if (!m_live || m_blocked || request.isEmpty() || request.size() > 32 || text.isEmpty() || text.size() > 1200)
        return;
    const auto program = QStandardPaths::findExecutable(QStringLiteral("qrencode"));
    if (program.isEmpty()) return;
    const auto generation = m_privacyGeneration;
    auto *process = new QProcess(this);
    m_draws.insert(process);
    connect(process, &QProcess::finished, this, [this, process, request, text, generation](int code, QProcess::ExitStatus status) {
        m_draws.remove(process);
        process->deleteLater();
        if (m_blocked || generation != m_privacyGeneration) return;
        const auto png = process->readAllStandardOutput();
        if (status == QProcess::NormalExit && code == 0 && !png.isEmpty())
            Q_EMIT codeDrawn(request, text, QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64()));
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_draws.remove(process);
            process->deleteLater();
        }
    });
    // The text goes in by the pipe, where no list of processes shows it.
    process->start(program, {QStringLiteral("-t"), QStringLiteral("PNG"), QStringLiteral("-s"), QStringLiteral("12"),
                             QStringLiteral("-m"), QStringLiteral("1"), QStringLiteral("-l"), QStringLiteral("M"), QStringLiteral("-o"), QStringLiteral("-")});
    process->write(text.toUtf8());
    process->closeWriteChannel();
}

void ScreenTools::decode(const std::shared_ptr<QTemporaryDir> &folder, quint64 generation)
{
    if (!captureCurrent(generation)) return;
    auto *reader = new QProcess(this);
    m_captureProcess = reader;
    const auto finish = [this, reader, folder, generation](bool started) {
        reader->deleteLater();
        if (!captureCurrent(generation) || m_captureProcess != reader) return;
        const auto bytes = reader->readAllStandardOutput();
        const auto utf8 = QString::fromUtf8(bytes);
        const auto text = (utf8.contains(QChar::ReplacementCharacter) ? QString::fromLatin1(bytes) : utf8).trimmed().left(4000);
        if (!started || text.isEmpty()) {
            Q_EMIT failed(started ? QStringLiteral("code") : QStringLiteral("program"));
            finishCapture(generation);
            return;
        }
        const auto request = m_codeReadRequest;
        copy(text);
        if (captureCurrent(generation)) Q_EMIT codeRead(request, text);
        finishCapture(generation);
    };
    connect(reader, &QProcess::finished, this, [finish] { finish(true); });
    connect(reader, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    // As plain bytes; left to itself it takes accented letters for Chinese.
    reader->start(QStringLiteral("zbarimg"), {QStringLiteral("--quiet"), QStringLiteral("-Sbinary"), QStringLiteral("--raw"), QStringLiteral("--oneshot"),
                                              folder->filePath(QStringLiteral("shot.png"))});
}

void ScreenTools::capture(bool code, const QString &request)
{
    if (!m_live || m_blocked || m_busy)
        return;
    if (QStandardPaths::findExecutable(QStringLiteral("spectacle")).isEmpty()
        || QStandardPaths::findExecutable(code ? QStringLiteral("zbarimg") : QStringLiteral("tesseract")).isEmpty()) {
        Q_EMIT failed(QStringLiteral("program"));
        return;
    }
    // The picture may show anything, so it stays in the private runtime folder and goes away at once.
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    const auto folder = std::make_shared<QTemporaryDir>(runtime + QStringLiteral("/prizma-text-XXXXXX"));
    if (runtime.isEmpty() || !folder->isValid()) {
        Q_EMIT failed(QStringLiteral("program"));
        return;
    }
    const auto generation = ++m_captureGeneration;
    m_codeReadRequest = code ? request : QString();
    setBusy(true);
    if (!captureCurrent(generation)) return;
    auto *capture = new QProcess(this);
    m_captureProcess = capture;
    const auto finish = [this, capture, folder, code, generation] {
        capture->deleteLater();
        if (!captureCurrent(generation) || m_captureProcess != capture) return;
        m_captureProcess.clear();
        // No file means that the selection was cancelled.
        if (QFile::exists(folder->filePath(QStringLiteral("shot.png"))))
            code ? decode(folder, generation) : read(folder, generation);
        else
            finishCapture(generation);
    };
    connect(capture, &QProcess::finished, this, finish);
    connect(capture, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish();
    });
    capture->start(QStringLiteral("spectacle"), {QStringLiteral("--region"), QStringLiteral("--background"), QStringLiteral("--nonotify"),
                                                 QStringLiteral("--output"), folder->filePath(QStringLiteral("shot.png"))});
}

void ScreenTools::read(const std::shared_ptr<QTemporaryDir> &folder, quint64 generation)
{
    if (!captureCurrent(generation)) return;
    const auto data = languages({QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/tessdata"),
                                 QStringLiteral("/usr/share/tessdata")});
    const auto page = folder->filePath(QStringLiteral("page.png"));
    if (data.second.isEmpty() || !readable(QImage(folder->filePath(QStringLiteral("shot.png")))).save(page, "PNG")) {
        Q_EMIT failed(data.second.isEmpty() ? QStringLiteral("language") : QStringLiteral("program"));
        finishCapture(generation);
        return;
    }
    auto *reader = new QProcess(this);
    m_captureProcess = reader;
    const auto finish = [this, reader, folder, generation](bool worked) {
        reader->deleteLater();
        if (!captureCurrent(generation) || m_captureProcess != reader) return;
        const auto text = tidy(QString::fromUtf8(reader->readAllStandardOutput()));
        if (!worked || text.isEmpty()) {
            Q_EMIT failed(worked ? QStringLiteral("empty") : QStringLiteral("program"));
            finishCapture(generation);
            return;
        }
        copy(text);
        if (captureCurrent(generation)) Q_EMIT textCopied(text);
        finishCapture(generation);
    };
    connect(reader, &QProcess::finished, this,
            [finish](int code, QProcess::ExitStatus status) { finish(status == QProcess::NormalExit && code == 0); });
    connect(reader, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    reader->start(QStringLiteral("tesseract"), {page, QStringLiteral("-"), QStringLiteral("--tessdata-dir"), data.first,
                                                QStringLiteral("-l"), data.second, QStringLiteral("--psm"), QStringLiteral("6")});
}
