#include "notch_overview.h"
#include "workspace_content.h"
#include <QFutureWatcher>
#include <QUuid>
#include <QtConcurrentRun>

#include <QDateTime>
#include <QDesktopServices>
#include <QFile>
#include <QRegularExpression>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QSet>
#include <QCryptographicHash>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrlQuery>
#include <QXmlStreamReader>
#include <memory>

namespace {
QNetworkRequest weatherRequest(const QString &endpoint, const QUrlQuery &query)
{
    QUrl url(endpoint);
    url.setQuery(query);
    QNetworkRequest request(url);
    request.setTransferTimeout(7000);
    return request;
}

QString description(int code)
{
    if (code == 0) return NotchOverview::tr("Açık");
    if (code <= 3) return NotchOverview::tr("Bulutlu");
    if (code <= 48) return NotchOverview::tr("Sisli");
    if (code <= 67) return NotchOverview::tr("Yağmurlu");
    if (code <= 77) return NotchOverview::tr("Karlı");
    if (code <= 86) return NotchOverview::tr("Sağanak");
    return NotchOverview::tr("Gök gürültülü");
}

// Only explicit WMO precipitation codes decorate the wallpaper. Unknown and
// non-precipitation codes remain off; translated labels are never parsed.
QString precipitationEffect(int code)
{
    switch (code) {
    case 71: case 73: case 75: case 77: case 85: case 86: return QStringLiteral("snow");
    case 51: case 53: case 55: case 56: case 57: case 61: case 63: case 65:
    case 66: case 67: case 80: case 81: case 82: case 95: case 96: case 99: return QStringLiteral("rain");
    default: return QStringLiteral("off");
    }
}

QString localImagePath(const QUrl &url)
{
    if (!url.isLocalFile())
        return {};
    const QFileInfo entry(url.toLocalFile());
    const auto path = entry.canonicalFilePath();
    if (!entry.isFile() || !entry.isReadable() || !QImageReader(path).canRead())
        return {};
    return path;
}
}

NotchOverview::NotchOverview(QObject *parent)
    : QObject(parent), m_location(m_settings.value(QStringLiteral("notch/weather/location")).toMap())
{
    if (!m_location.isEmpty())
        m_weather.insert(QStringLiteral("city"), m_location.value("name"));
}

namespace {
QSet<QString> listeningBrowserHosts()
{
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (runtime.isEmpty())
        return {};
    const auto prefix = QFile::encodeName(QDir(runtime).filePath(QStringLiteral("prizma-tabs/")));
    QFile table(QStringLiteral("/proc/net/unix"));
    if (!table.open(QIODevice::ReadOnly))
        return {};
    const QRegularExpression endpoint(QStringLiteral("^(chrome|chromium|firefox)\\.[0-9]+\\.[0-9a-f]{8}\\.sock$"));
    QSet<QString> result;
    const auto data = table.read(1024 * 1024);
    for (const auto &line : data.split('\n')) {
        const auto at = line.indexOf(prefix);
        if (at < 0)
            continue;
        const auto fields = line.left(at).simplified().split(' ');
        bool valid = false;
        const auto flags = fields.size() > 5 ? fields.at(3).toUInt(&valid, 16) : 0;
        if (!valid || !(flags & 0x10000) || fields.at(4) != "0001")
            continue;
        const auto match = endpoint.match(QFile::decodeName(line.mid(at + prefix.size()).trimmed()));
        if (match.hasMatch())
            result.insert(match.captured(1));
    }
    return result;
}

bool advertisesKateInterface(const QString &introspection)
{
    if (introspection.size() > 64000)
        return false;
    QXmlStreamReader xml(introspection);
    while (!xml.atEnd()) {
        if (xml.readNext() == QXmlStreamReader::StartElement && xml.name() == u"interface"
            && xml.attributes().value(QStringLiteral("name")) == u"app.prizma.Kate")
            return true;
    }
    return false;
}

QString buildStatusDirectory()
{
    return QDir(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation))
        .filePath(QStringLiteral("prizma/build-status"));
}
}

void NotchOverview::refreshIntegrationChecks()
{
    const auto config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    const auto data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const auto home = QDir::homePath();
    const QString manifestName = QStringLiteral("/app.prizma.tabs.json");
    const auto probe = [&manifestName](const QStringList &directories, const char *allowKey) -> QString {
        bool found = false;
        for (const auto &directory : directories) {
            QFile file(directory + manifestName);
            const QFileInfo entry(file.fileName());
            if (!entry.isFile())
                continue;
            found = true;
            if (!file.open(QIODevice::ReadOnly) || file.size() > 16 * 1024)
                continue;
            const auto manifest = QJsonDocument::fromJson(file.read(16 * 1024 + 1)).object();
            const auto host = manifest.value("path").toString();
            const QFileInfo executable(host);
            if (manifest.value("name").toString() == QStringLiteral("app.prizma.tabs")
                && manifest.value("type").toString() == QStringLiteral("stdio")
                && !manifest.value(QLatin1String(allowKey)).toArray().isEmpty()
                && executable.isAbsolute() && executable.isFile() && executable.isExecutable())
                return QStringLiteral("present");
        }
        return found ? QStringLiteral("invalid") : QStringLiteral("missing");
    };
    const auto chrome = probe({config + "/google-chrome/NativeMessagingHosts",
                               config + "/chromium/NativeMessagingHosts",
                               "/etc/opt/chrome/native-messaging-hosts",
                               "/etc/chromium/native-messaging-hosts"}, "allowed_origins");
    const auto firefox = probe({home + "/.mozilla/native-messaging-hosts", "/usr/lib/mozilla/native-messaging-hosts",
                                "/usr/lib64/mozilla/native-messaging-hosts"}, "allowed_extensions");
    const QString plugin = QStringLiteral("/kf6/ktexteditor/prizma_kate.so");
    const auto roots = QStringList{data + "/prizma/qt-plugins", QDir::homePath() + "/.local/share/prizma/qt-plugins",
                                   "/usr/local/share/prizma/qt-plugins", "/usr/share/prizma/qt-plugins"};
    bool kate = false;
    for (const auto &root : roots) {
        const QFileInfo candidate(root + plugin);
        if (candidate.isFile() && candidate.isReadable()) {
            kate = true;
            break;
        }
    }
    const auto listeners = listeningBrowserHosts();
    QVariantMap checked = m_integrationChecks;
    checked.insert("chromium", chrome);
    checked.insert("firefox", firefox);
    checked.insert("kate", kate);
    const auto updateListener = [&checked](const QString &key, bool listening) {
        const auto previous = checked.value(key).toString();
        checked.insert(key, listening ? QStringLiteral("listening")
            : previous == u"listening" || previous == u"stopped" ? QStringLiteral("stopped") : QStringLiteral("not-observed"));
    };
    updateListener(QStringLiteral("chromiumHost"), listeners.contains(QStringLiteral("chrome")) || listeners.contains(QStringLiteral("chromium")));
    updateListener(QStringLiteral("firefoxHost"), listeners.contains(QStringLiteral("firefox")));
    if (checked != m_integrationChecks) {
        m_integrationChecks = checked;
        Q_EMIT integrationChecksChanged();
    }
    refreshKateConnection();
}

void NotchOverview::setIntegrationCheck(const QString &key, const QVariant &state)
{
    if (m_integrationChecks.value(key) != state) {
        m_integrationChecks.insert(key, state);
        Q_EMIT integrationChecksChanged();
    }
}

void NotchOverview::refreshKateConnection()
{
    const auto bus = QDBusConnection::sessionBus();
    if (m_kateProbePending || !bus.isConnected())
        return;
    m_kateProbePending = true;
    auto names = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"),
        QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("ListNames"));
    names.setAutoStartService(false);
    auto *list = new QDBusPendingCallWatcher(bus.asyncCall(names, 500), this);
    connect(list, &QDBusPendingCallWatcher::finished, this, [this, list, bus] {
        const QDBusPendingReply<QStringList> reply = *list;
        list->deleteLater();
        const auto finish = [this](const QString &value) {
            m_kateProbePending = false;
            setIntegrationCheck(QStringLiteral("kateConnection"), value);
        };
        if (reply.isError()) {
            finish(QStringLiteral("unknown"));
            return;
        }
        QStringList services;
        for (const auto &name : reply.value()) {
            if (name == u"org.kde.kate" || name.startsWith(QStringLiteral("org.kde.kate-")))
                services.append(name);
            if (services.size() == 8)
                break;
        }
        if (services.isEmpty()) {
            finish(QStringLiteral("no-editor"));
            return;
        }
        struct ProbeResult { int remaining; bool connected = false; };
        auto pending = std::make_shared<ProbeResult>(ProbeResult{int(services.size())});
        for (const auto &service : services) {
            auto request = QDBusMessage::createMethodCall(service, QStringLiteral("/PrizmaDocuments"),
                QStringLiteral("org.freedesktop.DBus.Introspectable"), QStringLiteral("Introspect"));
            request.setAutoStartService(false);
            auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(request, 700), this);
            connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, pending, finish] {
                const QDBusPendingReply<QString> result = *watcher;
                watcher->deleteLater();
                if (!result.isError() && advertisesKateInterface(result.value()))
                    pending->connected = true;
                if (--pending->remaining == 0)
                    finish(pending->connected ? QStringLiteral("connected") : QStringLiteral("no-response"));
            });
        }
    });
}

QString NotchOverview::checkProjectTabs(const QVariantList &checkpointUrls)
{
    if (m_projectTabsInFlight)
        return {};
    m_projectTabsInFlight = true;
    QStringList urls;
    for (const auto &entry : checkpointUrls) {
        if (urls.size() == 256)
            break;
        const auto url = entry.toString();
        if (url.size() <= 4096)
            urls.append(url);
    }
    const auto id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher, id] {
        const auto summary = watcher->result();
        m_projectTabsInFlight = false;
        watcher->deleteLater();
        Q_EMIT projectTabsChecked(id, summary);
    });
    watcher->setFuture(QtConcurrent::run([urls] { return liveProjectTabSummary(urls); }));
    return id;
}

void NotchOverview::refreshBuildResult(const QString &projectPath)
{
    const QDir base(buildStatusDirectory());
    QString recordPath = base.filePath(QStringLiteral("latest.json"));
    if (!projectPath.isEmpty()) {
        const QFileInfo project(projectPath);
        const auto groups = base.filePath(QStringLiteral("projects"));
        const auto canonical = project.canonicalFilePath();
        recordPath.clear();
        if (project.isAbsolute() && project.isDir() && !canonical.isEmpty() && !QFileInfo(groups).isSymLink()) {
            const auto scope = QCryptographicHash::hash(QFile::encodeName(canonical), QCryptographicHash::Sha256).toHex();
            const auto folder = QDir(groups).filePath(QString::fromLatin1(scope));
            if (!QFileInfo(folder).isSymLink())
                recordPath = QDir(folder).filePath(QStringLiteral("latest.json"));
        }
    }
    const auto readRecord = [](const QString &path) -> QVariantMap {
        QFile file(path);
        QVariantMap result;
        if (!path.isEmpty() && !QFileInfo(path).isSymLink() && file.open(QIODevice::ReadOnly)
            && file.size() <= 8192) {
            const auto item = QJsonDocument::fromJson(file.read(8193)).object();
            const auto kind = item.value("kind").toString();
            const auto name = item.value("project").toString().left(120);
            const auto code = item.value("exitCode").toInt(-1000);
            const auto duration = item.value("durationMs").toInteger(-1);
            const auto finished = item.value("finishedAt").toInteger(-1);
            const auto log = item.value("log").toString();
            const QRegularExpression validLog(QStringLiteral("^[0-9a-f]{32}\\.log$"));
            if (item.value("version").toInt() == 1 && (kind == "build" || kind == "test") && !name.isEmpty()
                && code >= -255 && code <= 255 && duration >= 0 && finished > 0 && validLog.match(log).hasMatch()) {
                result = {{"kind", kind}, {"project", name}, {"exitCode", code}, {"durationMs", duration},
                          {"finishedAt", finished}, {"log", log}};
            }
        }
        return result;
    };
    QVariantList results;
    if (!recordPath.isEmpty()) {
        const QDir scope(QFileInfo(recordPath).absolutePath());
        const auto legacy = readRecord(recordPath);
        for (const auto *kind : {"build", "test"}) {
            const auto key = QString::fromLatin1(kind);
            auto row = readRecord(scope.filePath(QStringLiteral("latest-%1.json").arg(key)));
            if (row.value("kind").toString() != key)
                row.clear();
            if (legacy.value("kind").toString() == key
                && legacy.value("finishedAt").toLongLong() > row.value("finishedAt").toLongLong())
                row = legacy;
            if (!row.isEmpty())
                results.append(row);
        }
    }
    if (results != m_buildResults) {
        m_buildResults = results;
        Q_EMIT buildResultsChanged();
    }
}

bool NotchOverview::openBuildLog(const QString &name) const
{
    const auto current = std::any_of(m_buildResults.cbegin(), m_buildResults.cend(), [&name](const auto &row) {
        return row.toMap().value("log").toString() == name;
    });
    if (!current)
        return false;
    if (name.isEmpty())
        return false;
    const QDir folder(buildStatusDirectory());
    const QFileInfo log(folder.filePath(QStringLiteral("logs/") + name));
    const QString base = QFileInfo(folder.filePath(QStringLiteral("logs"))).canonicalFilePath();
    if (base.isEmpty() || log.isSymLink() || !log.isFile() || !log.isReadable()
        || log.canonicalPath() != base || QFileInfo(folder.filePath(QStringLiteral("logs"))).isSymLink())
        return false;
    return QDesktopServices::openUrl(QUrl::fromLocalFile(log.absoluteFilePath()));
}

void NotchOverview::searchCity(const QString &query)
{
    const auto city = query.trimmed().left(80);
    if (city.size() < 2)
        return;
    const int serial = ++m_cityRequest;
    m_cities.clear();
    m_weatherStatus = tr("Şehir aranıyor…");
    Q_EMIT weatherChanged();
    const QUrlQuery params{{QStringLiteral("name"), city}, {QStringLiteral("count"), QStringLiteral("5")},
                          {QStringLiteral("language"), QStringLiteral("tr")}};
    auto *reply = m_network.get(weatherRequest(QStringLiteral("https://geocoding-api.open-meteo.com/v1/search"), params));
    connect(reply, &QNetworkReply::finished, this, [this, reply, serial] {
        reply->deleteLater();
        if (serial != m_cityRequest)
            return;
        const auto locations = QJsonDocument::fromJson(reply->readAll()).object().value("results").toArray();
        for (const auto &entry : locations) {
            const auto location = entry.toObject();
            const auto name = location.value("name").toString();
            if (name.isEmpty() || !location.value("latitude").isDouble() || !location.value("longitude").isDouble())
                continue;
            QStringList label{name};
            const auto region = location.value("admin1").toString();
            const auto country = location.value("country").toString();
            if (!region.isEmpty() && region != name)
                label.append(region);
            if (!country.isEmpty() && !label.contains(country))
                label.append(country);
            m_cities.append(QVariantMap{{"name", name}, {"label", label.join(QStringLiteral(" · "))},
                {"latitude", location.value("latitude").toDouble()}, {"longitude", location.value("longitude").toDouble()}});
        }
        m_weatherStatus = reply->error() != QNetworkReply::NoError ? tr("Şehir araması şu anda kullanılamıyor.")
            : m_cities.isEmpty() ? tr("Eşleşen şehir bulunamadı.") : QString();
        Q_EMIT weatherChanged();
    });
}

void NotchOverview::selectCity(int index)
{
    if (index < 0 || index >= m_cities.size())
        return;
    m_location = m_cities.at(index).toMap();
    m_settings.setValue(QStringLiteral("notch/weather/location"), m_location);
    m_cities.clear();
    m_weather = {{QStringLiteral("city"), m_location.value("name")}};
    m_weatherAt = 0;
    m_weatherPending = false;
    refreshWeather();
}

void NotchOverview::refreshWeather()
{
    const auto now = QDateTime::currentMSecsSinceEpoch();
    if (m_location.isEmpty() || m_weatherPending || now - m_weatherAt < 15 * 60 * 1000)
        return;
    const int serial = ++m_weatherRequest;
    m_weatherPending = true;
    m_weatherStatus = tr("Hava durumu alınıyor…");
    Q_EMIT weatherChanged();
    const QUrlQuery params{{QStringLiteral("latitude"), m_location.value("latitude").toString()},
        {QStringLiteral("longitude"), m_location.value("longitude").toString()},
        {QStringLiteral("daily"), QStringLiteral("temperature_2m_max,temperature_2m_min")},
        {QStringLiteral("timezone"), QStringLiteral("auto")}, {QStringLiteral("forecast_days"), QStringLiteral("1")},
        {QStringLiteral("current"), QStringLiteral("temperature_2m,weather_code")}};
    auto *reply = m_network.get(weatherRequest(QStringLiteral("https://api.open-meteo.com/v1/forecast"), params));
    connect(reply, &QNetworkReply::finished, this, [this, reply, serial] {
        reply->deleteLater();
        if (serial != m_weatherRequest)
            return;
        m_weatherPending = false;
        const auto forecast = QJsonDocument::fromJson(reply->readAll()).object();
        const auto current = forecast.value("current").toObject();
        if (reply->error() != QNetworkReply::NoError || !current.value("temperature_2m").isDouble()) {
            m_weatherStatus = tr("Hava durumu alınamadı.");
            m_weather.remove("ambientEffect");
            m_weather.remove("ambientUntil");
        } else {
            m_weatherAt = QDateTime::currentMSecsSinceEpoch();
            m_weatherStatus.clear();
            m_weather.insert(QStringLiteral("temperature"), qRound(current.value("temperature_2m").toDouble()));
            const auto daily = forecast.value("daily").toObject();
            const auto high = daily.value("temperature_2m_max").toArray().at(0);
            const auto low = daily.value("temperature_2m_min").toArray().at(0);
            m_weather.remove("high");
            m_weather.remove("low");
            if (high.isDouble() && low.isDouble()) {
                m_weather.insert("high", qRound(high.toDouble()));
                m_weather.insert("low", qRound(low.toDouble()));
            }
            m_weather.remove("ambientEffect");
            m_weather.remove("ambientUntil");
            if (current.value("weather_code").isDouble()) {
                const int code = current.value("weather_code").toInt(-1);
                m_weather.insert(QStringLiteral("condition"), description(code));
                const auto effect = precipitationEffect(code);
                if (effect != u"off") {
                    m_weather.insert("ambientEffect", effect);
                    m_weather.insert("ambientUntil", m_weatherAt + 30 * 60 * 1000);
                }
            }
        }
        Q_EMIT weatherChanged();
    });
}

void NotchOverview::loadWallpapers()
{
    if (!m_wallpapers.isEmpty())
        return;
    QSet<QString> paths;
    const auto add = [this, &paths](const QString &path, const QString &title, bool personal) {
        const auto image = QUrl::fromLocalFile(path);
        const auto normalized = localImagePath(image);
        if (normalized.isEmpty() || paths.contains(normalized))
            return;
        paths.insert(normalized);
        m_wallpapers.append(QVariantMap{{"name", title}, {"url", QUrl::fromLocalFile(normalized)},
            {"personal", personal}, {"modified", QFileInfo(normalized).lastModified().toMSecsSinceEpoch()}});
    };
    for (const auto &path : m_settings.value(QStringLiteral("notch/wallpapers")).toStringList())
        add(path, m_settings.value("wallpaperTitles/" + QFileInfo(path).completeBaseName(), QFileInfo(path).completeBaseName()).toString(), true);

    const QStringList suffixes{QStringLiteral("*.jpg"), QStringLiteral("*.jpeg"), QStringLiteral("*.png"),
        QStringLiteral("*.webp"), QStringLiteral("*.jxl")};
    for (const auto &path : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation,
             QStringLiteral("wallpapers"), QStandardPaths::LocateDirectory)) {
        const QDir base(path);
        for (const auto &folder : base.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QDir variants(base.filePath(folder + QStringLiteral("/contents/images")));
            const auto package = variants.entryInfoList(suffixes, QDir::Files | QDir::Readable, QDir::Size);
            if (!package.isEmpty())
                add(package.constFirst().filePath(), folder, false);
        }
        for (const auto &entry : base.entryInfoList(suffixes, QDir::Files | QDir::Readable))
            add(entry.filePath(), entry.completeBaseName(), false);
    }
    Q_EMIT wallpapersChanged();
}

void NotchOverview::addWallpaper(const QUrl &url)
{
    const auto path = localImagePath(url);
    if (path.isEmpty()) {
        m_wallpaperStatus = tr("Bu görsel okunamadı.");
        Q_EMIT wallpapersChanged();
        return;
    }
    auto choices = m_settings.value(QStringLiteral("notch/wallpapers")).toStringList();
    choices.removeAll(path);
    choices.prepend(path);
    while (choices.size() > 32)
        choices.removeLast();
    m_settings.setValue(QStringLiteral("notch/wallpapers"), choices);
    m_wallpaperStatus.clear();
    m_wallpapers.clear();
    loadWallpapers();
}

void NotchOverview::applyWallpaper(const QUrl &url)
{
    const auto path = localImagePath(url);
    if (path.isEmpty()) {
        m_wallpaperStatus = tr("Duvar kâğıdı dosyası artık bulunamıyor.");
        Q_EMIT wallpapersChanged();
        return;
    }
    const auto uri = QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded);
    const auto argument = QJsonDocument(QJsonArray{uri}).toJson(QJsonDocument::Compact);
    const auto script = QStringLiteral(
        "const image = %1[0];"
        "for (const view of desktopsForActivity(currentActivity())) {"
        "view.wallpaperPlugin = 'org.kde.image';"
        "view.currentConfigGroup = ['Wallpaper','org.kde.image','General'];"
        "view.writeConfig('Image', image);"
        "}").arg(QString::fromUtf8(argument));
    auto request = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
        QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
    request << script;
    m_wallpaperStatus = tr("Uygulanıyor…");
    Q_EMIT wallpapersChanged();
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(request, 2500), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
        const QDBusPendingReply<QString> reply = *watcher;
        watcher->deleteLater();
        m_wallpaperStatus = reply.isError() ? tr("Plasma duvar kâğıdını değiştiremedi.")
                                            : tr("Duvar kâğıdı uygulandı.");
        Q_EMIT wallpapersChanged();
    });
}

void NotchOverview::browseCollection(const QString &key, const QString &words)
{
    const int serial = ++m_collectionRequest;
    m_collectionItems.clear();
    m_wallpaperStatus.clear();
    Q_EMIT wallpapersChanged();
    const QMap<QString, QString> topics{{"earth", "Earth from space"}, {"nebula", "nebula"}, {"mars", "Mars landscape"}};
    static const QMap<QString, QString> subjects{{"top", ""}, {"new", ""}, {"nature", "nature landscape"}, {"mountains", "mountains"}, {"ocean", "ocean"},
        {"forest", "forest"}, {"space", "space"}, {"city", "cityscape"}, {"architecture", "architecture"}, {"minimal", "minimalism"},
        {"abstract", "abstract"}, {"night", "night sky"}};
    if (subjects.contains(key) || (key == u"search" && !words.trimmed().isEmpty())) {
        browseWallhaven(key == u"search" ? words.trimmed().left(80) : subjects.value(key), key == u"new" ? QStringLiteral("date_added") : key == u"search" ? QStringLiteral("relevance") : QStringLiteral("toplist"), serial);
        return;
    }
    if (!topics.contains(key)) return;
    QUrlQuery query;
    query.addQueryItem("q", topics.value(key));
    query.addQueryItem("media_type", "image");
    query.addQueryItem("page_size", "24");
    auto *reply = m_network.get(weatherRequest("https://images-api.nasa.gov/search", query));
    m_wallpaperStatus = tr("Koleksiyon yükleniyor…");
    Q_EMIT wallpapersChanged();
    connect(reply, &QNetworkReply::finished, this, [this, reply, serial] {
        reply->deleteLater();
        if (serial != m_collectionRequest) return;
        const auto items = QJsonDocument::fromJson(reply->readAll()).object().value("collection")
            .toObject().value("items").toArray();
        for (const auto &value : items) {
            const auto item = value.toObject();
            const auto data = item.value("data").toArray();
            if (data.isEmpty()) continue;
            QUrl preview;
            QUrl download;
            int widest = 0;
            for (const auto &entry : item.value("links").toArray()) {
                const auto link = entry.toObject();
                const QUrl url(link.value("href").toString());
                if (url.scheme() != "https" || url.host() != "images-assets.nasa.gov"
                    || !url.path().endsWith(".jpg", Qt::CaseInsensitive)) continue;
                if (preview.isEmpty() || link.value("rel").toString() == "preview") preview = url;
                const int width = link.value("width").toInt(1);
                if (width > widest && link.value("size").toDouble() <= 24 * 1024 * 1024) {
                    widest = width;
                    download = url;
                }
            }
            if (!preview.isEmpty() && !download.isEmpty())
                m_collectionItems.append(QVariantMap{{"url", preview}, {"download", download},
                    {"name", data.first().toObject().value("title").toString()}});
        }
        m_wallpaperStatus = reply->error() ? tr("NASA koleksiyonuna erişilemedi.")
            : m_collectionItems.isEmpty() ? tr("Koleksiyon boş.") : QString();
        Q_EMIT wallpapersChanged();
    });
}

void NotchOverview::browseWallhaven(const QString &words, const QString &order, int serial)
{
    QUrlQuery query;
    if (!words.isEmpty())
        query.addQueryItem("q", QString::fromLatin1(QUrl::toPercentEncoding(words)));
    // General pictures that are safe to show anywhere, large enough for a desktop.
    query.addQueryItem("categories", "100");
    query.addQueryItem("purity", "100");
    query.addQueryItem("atleast", "1920x1080");
    query.addQueryItem("ratios", "16x9,16x10");
    query.addQueryItem("sorting", order);
    if (order == u"toplist")
        query.addQueryItem("topRange", "1y");
    auto request = weatherRequest("https://wallhaven.cc/api/v1/search", query);
    request.setHeader(QNetworkRequest::UserAgentHeader, QByteArrayLiteral("Mozilla/5.0"));
    auto *reply = m_network.get(request);
    m_wallpaperStatus = tr("Koleksiyon yükleniyor…");
    Q_EMIT wallpapersChanged();
    connect(reply, &QNetworkReply::finished, this, [this, reply, serial] {
        reply->deleteLater();
        if (serial != m_collectionRequest) return;
        const auto rows = QJsonDocument::fromJson(reply->readAll()).object().value("data").toArray();
        for (const auto &value : rows) {
            const auto row = value.toObject();
            const QUrl preview(row.value("thumbs").toObject().value("large").toString()), full(row.value("path").toString());
            if (row.value("purity").toString() != u"sfw" || preview.scheme() != u"https" || preview.host() != u"th.wallhaven.cc"
                || full.scheme() != u"https" || full.host() != u"w.wallhaven.cc" || row.value("file_size").toDouble() > 24 * 1024 * 1024) continue;
            m_collectionItems.append(QVariantMap{{"url", preview}, {"download", full},
                {"name", QStringLiteral("Wallhaven ") + row.value("id").toString().left(12) + QStringLiteral(" · ") + row.value("resolution").toString().left(12)}});
        }
        m_wallpaperStatus = reply->error() ? tr("Duvar kâğıtlarına erişilemedi.")
            : m_collectionItems.isEmpty() ? tr("Sonuç yok.") : QString();
        Q_EMIT wallpapersChanged();
    });
}

void NotchOverview::saveCollectionImage(const QUrl &preview)
{
    QUrl image;
    QString title;
    for (const auto &value : std::as_const(m_collectionItems)) {
        const auto item = value.toMap();
        if (item.value("url").toUrl() == preview) {
            image = item.value("download").toUrl();
            title = item.value("name").toString();
            break;
        }
    }
    if (image.isEmpty()) return;
    auto *reply = m_network.get(weatherRequest(image.toString(), {}));
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64 total) {
        if (qMax(received, total) > 24 * 1024 * 1024) reply->abort();
    });
    m_wallpaperStatus = tr("Görsel indiriliyor…");
    Q_EMIT wallpapersChanged();
    connect(reply, &QNetworkReply::finished, this, [this, reply, preview, title] {
        reply->deleteLater();
        const auto dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/wallpapers";
        const auto name = QCryptographicHash::hash(preview.toEncoded(), QCryptographicHash::Sha256).toHex();
        const auto bytes = reply->readAll();
        const bool png = bytes.startsWith(QByteArray::fromHex("89504e47"));
        QSaveFile file(dir + "/" + QString::fromLatin1(name) + (png ? ".png" : ".jpg"));
        if (reply->error() || (!png && !bytes.startsWith(QByteArray::fromHex("ffd8ff"))) || !QDir().mkpath(dir)
            || !file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit()) {
            m_wallpaperStatus = tr("Görsel indirilemedi.");
            Q_EMIT wallpapersChanged();
            return;
        }
        const QUrl local = QUrl::fromLocalFile(file.fileName());
        m_settings.setValue("wallpaperTitles/" + QString::fromLatin1(name), title);
        addWallpaper(local);
        applyWallpaper(local);
    });
}
