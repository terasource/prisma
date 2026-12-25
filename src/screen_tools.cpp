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

void ScreenTools::copy(const QString &text)
{
    auto *data = new QMimeData;
    data->setText(text);
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
}

void ScreenTools::pickColor()
{
    if (!m_live || m_busy)
        return;
    setBusy(true);
    const auto message = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/ColorPicker"),
                                                        QStringLiteral("org.kde.kwin.ColorPicker"), QStringLiteral("pick"));
    // The answer comes when the user clicks, however long that takes.
    auto *watcher = new QDBusPendingCallWatcher(
        QDBusConnection::sessionBus().asyncCall(message, std::numeric_limits<int>::max()), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        call->deleteLater();
        setBusy(false);
        const auto reply = call->reply();
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
            return; // Esc.
        uint value = 0;
        const auto argument = reply.arguments().constFirst().value<QDBusArgument>();
        argument.beginStructure();
        argument >> value;
        argument.endStructure();
        const auto name = QColor::fromRgba(value).name(QColor::HexRgb).toUpper();
        copy(name);
        Q_EMIT colorCopied(name);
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

void ScreenTools::copyText()
{
    if (!m_live || m_busy)
        return;
    if (QStandardPaths::findExecutable(QStringLiteral("spectacle")).isEmpty()
        || QStandardPaths::findExecutable(QStringLiteral("tesseract")).isEmpty()) {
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
    setBusy(true);
    auto *capture = new QProcess(this);
    const auto finish = [this, capture, folder] {
        capture->deleteLater();
        // No file means that the selection was cancelled.
        if (QFile::exists(folder->filePath(QStringLiteral("shot.png"))))
            read(folder);
        else
            setBusy(false);
    };
    connect(capture, &QProcess::finished, this, finish);
    connect(capture, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish();
    });
    capture->start(QStringLiteral("spectacle"), {QStringLiteral("--region"), QStringLiteral("--background"), QStringLiteral("--nonotify"),
                                                 QStringLiteral("--output"), folder->filePath(QStringLiteral("shot.png"))});
}

void ScreenTools::read(const std::shared_ptr<QTemporaryDir> &folder)
{
    const auto data = languages({QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + QStringLiteral("/tessdata"),
                                 QStringLiteral("/usr/share/tessdata")});
    const auto page = folder->filePath(QStringLiteral("page.png"));
    if (data.second.isEmpty() || !readable(QImage(folder->filePath(QStringLiteral("shot.png")))).save(page, "PNG")) {
        setBusy(false);
        Q_EMIT failed(data.second.isEmpty() ? QStringLiteral("language") : QStringLiteral("program"));
        return;
    }
    auto *reader = new QProcess(this);
    const auto finish = [this, reader, folder](bool worked) {
        reader->deleteLater();
        setBusy(false);
        const auto text = tidy(QString::fromUtf8(reader->readAllStandardOutput()));
        if (!worked || text.isEmpty()) {
            Q_EMIT failed(worked ? QStringLiteral("empty") : QStringLiteral("program"));
            return;
        }
        copy(text);
        Q_EMIT textCopied(text);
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
