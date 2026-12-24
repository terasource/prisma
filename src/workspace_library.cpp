#include "workspace_library.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
#include <QXmlStreamReader>
#include <algorithm>

namespace {
constexpr auto sitesKey = "launcher/sites";

QUrl siteAddress(QString address)
{
    address = address.trimmed();
    static const QRegularExpression scheme(QStringLiteral("^[A-Za-z][A-Za-z0-9+.-]*:"));
    if (!scheme.match(address).hasMatch())
        address.prepend(QStringLiteral("https://"));
    const QUrl url(address, QUrl::StrictMode);
    if (!url.isValid() || url.host().isEmpty() || url.authority().contains(u'@')
        || (url.scheme() != u"http" && url.scheme() != u"https")) {
        return {};
    }
    return url;
}

bool isLocalDocument(const QFileInfo &file)
{
    return file.isFile() && file.isReadable() && !file.isExecutable()
        && file.suffix().compare(QStringLiteral("desktop"), Qt::CaseInsensitive) != 0
        && !QMimeDatabase().mimeTypeForFile(file, QMimeDatabase::MatchContent)
                .inherits(QStringLiteral("application/x-executable"));
}
}

WorkspaceLibrary::WorkspaceLibrary(QObject *parent)
    : QObject(parent)
    , m_sites(m_settings.value(QLatin1String(sitesKey)).toList())
{
    m_voiceTimeout.setSingleShot(true);
    connect(&m_voiceProcess, &QProcess::finished, this, &WorkspaceLibrary::finishVoiceStage);
    connect(&m_voiceProcess, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart && !m_voiceStatus.isEmpty())
            failVoiceSearch(QStringLiteral("Sesli arama aracı başlatılamadı."));
    });
    connect(&m_voiceTimeout, &QTimer::timeout, this, [this] {
        failVoiceSearch(QStringLiteral("Sesli arama zaman aşımına uğradı."));
    });
}

void WorkspaceLibrary::startVoiceSearch()
{
    if (!m_voiceStatus.isEmpty() || m_voiceProcess.state() != QProcess::NotRunning)
        return;
    const QString recorder = QStandardPaths::findExecutable(QStringLiteral("arecord"));
    m_voiceDecoder = QStandardPaths::findExecutable(QStringLiteral("whisper-cli"));
    if (m_voiceDecoder.isEmpty())
        m_voiceDecoder = QStandardPaths::findExecutable(QStringLiteral("whisper-cli"), {QDir::homePath() + "/.local/bin"});
    if (recorder.isEmpty() || m_voiceDecoder.isEmpty()) {
        Q_EMIT voiceError(QStringLiteral("Sesli arama için arecord ve whisper-cli kurun."));
        return;
    }
    m_voiceModel = qEnvironmentVariable("PRIZMA_WHISPER_MODEL");
    if (m_voiceModel.isEmpty()) {
        for (const auto &model : {QStringLiteral("prizma/ggml-base.bin"), QStringLiteral("prizma/ggml-tiny.bin")}) {
            m_voiceModel = QStandardPaths::locate(QStandardPaths::GenericDataLocation, model);
            if (!m_voiceModel.isEmpty())
                break;
        }
    }
    if (!QFileInfo(m_voiceModel).isFile() || !QFileInfo(m_voiceModel).isReadable()) {
        Q_EMIT voiceError(QStringLiteral("Türkçe destekli Whisper modelini PRIZMA_WHISPER_MODEL ile belirtin veya ~/.local/share/prizma/ggml-base.bin olarak kaydedin."));
        return;
    }
    m_voiceDirectory = std::make_unique<QTemporaryDir>();
    if (!m_voiceDirectory->isValid()) {
        failVoiceSearch(QStringLiteral("Ses kaydı için geçici dosya oluşturulamadı."));
        return;
    }
    m_transcribing = false;
    m_voiceStatus = QStringLiteral("Dinleniyor… Beş saniye içinde aramanızı söyleyin.");
    Q_EMIT voiceStatusChanged();
    m_voiceTimeout.start(10000);
    m_voiceProcess.start(recorder, {QStringLiteral("-q"), QStringLiteral("-d"), QStringLiteral("5"),
        QStringLiteral("-c"), QStringLiteral("1"), QStringLiteral("-r"), QStringLiteral("16000"),
        QStringLiteral("-f"), QStringLiteral("S16_LE"), QStringLiteral("-t"), QStringLiteral("wav"),
        m_voiceDirectory->filePath(QStringLiteral("query.wav"))});
}

void WorkspaceLibrary::finishVoiceStage(int code, QProcess::ExitStatus status)
{
    if (m_voiceStatus.isEmpty())
        return;
    if (code != 0 || status != QProcess::NormalExit) {
        failVoiceSearch(m_transcribing ? QStringLiteral("Ses çözümlenemedi. Whisper modelini kontrol edin.")
                                       : QStringLiteral("Mikrofondan ses alınamadı."));
        return;
    }
    if (!m_transcribing) {
        m_transcribing = true;
        m_voiceStatus = QStringLiteral("Arama metne dönüştürülüyor…");
        Q_EMIT voiceStatusChanged();
        m_voiceTimeout.start(120000);
        m_voiceProcess.start(m_voiceDecoder, {QStringLiteral("-m"), m_voiceModel,
            QStringLiteral("-l"), QStringLiteral("auto"), QStringLiteral("-nt"), QStringLiteral("-otxt"),
            QStringLiteral("-of"), m_voiceDirectory->filePath(QStringLiteral("result")),
            QStringLiteral("-f"), m_voiceDirectory->filePath(QStringLiteral("query.wav"))});
        return;
    }
    QFile result(m_voiceDirectory->filePath(QStringLiteral("result.txt")));
    const QString text = result.open(QIODevice::ReadOnly) ? QString::fromUtf8(result.readAll()).simplified() : QString();
    result.close();
    cancelVoiceSearch();
    if (text.isEmpty())
        Q_EMIT voiceError(QStringLiteral("Konuşma algılanmadı."));
    else
        Q_EMIT voiceResult(text);
}

void WorkspaceLibrary::cancelVoiceSearch()
{
    m_voiceTimeout.stop();
    m_voiceStatus.clear();
    if (m_voiceProcess.state() != QProcess::NotRunning)
        m_voiceProcess.kill();
    m_voiceDirectory.reset();
    Q_EMIT voiceStatusChanged();
}

void WorkspaceLibrary::failVoiceSearch(const QString &message)
{
    cancelVoiceSearch();
    Q_EMIT voiceError(message);
}

void WorkspaceLibrary::refreshRecentFiles()
{
    struct FileRecord {
        QString path;
        QDateTime used;
    };
    QList<FileRecord> entries;
    QFile history(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                  + QStringLiteral("/recently-used.xbel"));
    if (history.open(QIODevice::ReadOnly) && history.size() <= 16 * 1024 * 1024) {
        QXmlStreamReader xml(&history);
        while (!xml.atEnd()) {
            if (xml.readNext() != QXmlStreamReader::StartElement || xml.name() != u"bookmark")
                continue;
            const auto attributes = xml.attributes();
            const QUrl location(attributes.value(QStringLiteral("href")).toString());
            if (!location.isLocalFile() || !location.host().isEmpty())
                continue;
            const auto path = location.toLocalFile();
            if (!QFileInfo(path).isAbsolute())
                continue;
            QDateTime used = QDateTime::fromString(attributes.value(QStringLiteral("visited")), Qt::ISODate);
            used = qMax(used, QDateTime::fromString(attributes.value(QStringLiteral("modified")), Qt::ISODate));
            used = qMax(used, QDateTime::fromString(attributes.value(QStringLiteral("added")), Qt::ISODate));
            entries.append({path, used});
        }
    }
    std::stable_sort(entries.begin(), entries.end(), [](const FileRecord &left, const FileRecord &right) {
        return left.used > right.used;
    });

    QVariantList files;
    QSet<QString> seen;
    const QMimeDatabase mime;
    for (const auto &entry : entries) {
        const QFileInfo file(entry.path);
        const auto path = file.canonicalFilePath();
        if (path.isEmpty() || seen.contains(path) || !isLocalDocument(QFileInfo(path)))
            continue;
        seen.insert(path);
        files.append(QVariantMap{
            {QStringLiteral("path"), path},
            {QStringLiteral("name"), file.fileName()},
            {QStringLiteral("detail"), file.absolutePath()},
            {QStringLiteral("icon"), mime.mimeTypeForFile(file, QMimeDatabase::MatchExtension).iconName()},
        });
        if (files.size() == 20)
            break;
    }
    if (files == m_recentFiles)
        return;
    m_recentFiles = files;
    Q_EMIT recentFilesChanged();
}

bool WorkspaceLibrary::openRecentFile(const QString &path) const
{
    const auto known = std::any_of(m_recentFiles.cbegin(), m_recentFiles.cend(), [&path](const QVariant &file) {
        return file.toMap().value(QStringLiteral("path")).toString() == path;
    });
    const QFileInfo file(path);
    return known && file.canonicalFilePath() == path && isLocalDocument(file)
        && QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

bool WorkspaceLibrary::saveSite(int index, const QString &name, const QString &address)
{
    const auto url = siteAddress(address);
    if (index < -1 || index >= m_sites.size() || url.isEmpty())
        return false;
    const auto title = name.simplified();
    const QVariantMap site{
        {QStringLiteral("name"), title.isEmpty() ? url.host() : title},
        {QStringLiteral("url"), url.toString(QUrl::FullyEncoded)},
        {QStringLiteral("detail"), url.host()},
    };
    if (index == -1)
        m_sites.append(site);
    else
        m_sites[index] = site;
    m_settings.setValue(QLatin1String(sitesKey), m_sites);
    Q_EMIT sitesChanged();
    return true;
}

bool WorkspaceLibrary::removeSite(int index)
{
    if (index < 0 || index >= m_sites.size())
        return false;
    m_sites.removeAt(index);
    m_settings.setValue(QLatin1String(sitesKey), m_sites);
    Q_EMIT sitesChanged();
    return true;
}

bool WorkspaceLibrary::openSite(int index) const
{
    const auto url = siteAddress(m_sites.value(index).toMap().value(QStringLiteral("url")).toString());
    return !url.isEmpty() && QDesktopServices::openUrl(url);
}
