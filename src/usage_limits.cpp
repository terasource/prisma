#include "usage_limits.h"
#include "limit_feed_transport.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QSet>
#include <QSettings>
#include <QTimeZone>
#include <cmath>

namespace {
constexpr qint64 maxCustomBytes = LimitFeedTransport::maxBytes;
constexpr qint64 pollMs = 60000;
constexpr qint64 maxAge = 15 * 60 * 1000;
constexpr qint64 futureAllowance = 2 * 60 * 1000;
constexpr int maxAccounts = 8, maxWindows = 8;
const auto customKey = QStringLiteral("panel/customLimitsFile");
const auto httpsKey = QStringLiteral("panel/customLimitsHttps");

bool isLocalJson(const QString &path)
{
    const QFileInfo info(path);
    // Do not accept UNC paths, symlinks, directories, or special files.
    return info.isAbsolute() && !path.startsWith("//") && !path.startsWith("\\")
        && !info.isSymLink() && info.suffix().compare("json", Qt::CaseInsensitive) == 0;
}

qint64 timestamp(const QJsonValue &value)
{
    if (value.isDouble()) {
        const auto number = value.toDouble();
        // Support Unix seconds and milliseconds, without overflowing qint64.
        if (!std::isfinite(number) || number <= 0 || number > 4102444800000.0)
            return 0;
        return qRound64(number < 100000000000.0 ? number * 1000 : number);
    }
    if (!value.isString()) return 0;
    const auto text = value.toString();
    // Zoned ISO-8601 only; a bare date means midnight UTC.
    if (text.size() == 10) {
        const auto date = QDate::fromString(text, Qt::ISODate);
        return date.isValid() ? QDateTime(date, QTime(0, 0), QTimeZone::UTC).toMSecsSinceEpoch() : 0;
    }
    if (!text.endsWith('Z') && !text.endsWith('z')
        && !text.mid(10).contains('+') && !text.mid(10).contains('-')) return 0;
    const auto date = QDateTime::fromString(text, Qt::ISODate);
    return date.isValid() ? date.toMSecsSinceEpoch() : 0;
}

bool fresh(qint64 at, qint64 now)
{
    return at > 0 && at <= now + futureAllowance && at > now - maxAge;
}

QString label(const QJsonValue &value, int maximum)
{
    // The only strings passed into QML are short display labels, not raw payloads.
    if (!value.isString()) return {};
    const auto text = value.toString().trimmed();
    if (text.isEmpty() || text.size() > maximum) return {};
    for (const auto c : text)
        if (!c.isPrint() || c == '<' || c == '>' || c == '&') return {};
    return text;
}

QJsonValue firstValue(const QJsonObject &object, const QString &snake, const QString &camel)
{
    return object.contains(snake) ? object.value(snake) : object.value(camel);
}
}


UsageLimits::UsageLimits(bool live, QObject *parent, LimitFeedTransport *transport)
    : QObject(parent), m_live(live)
{
    if (!live) return;
    m_transport = transport ? transport : new HttpsLimitFeedTransport(this);
    connect(m_transport, &LimitFeedTransport::completed, this, &UsageLimits::remoteFinished);
    const auto saved = QSettings().value(customKey).toString();
    // If damaged settings somehow contain both sources, prefer the local
    // configuration and do not unexpectedly start a network request.
    if (!saved.isEmpty()) {
        if (isLocalJson(saved)) m_customPath = saved;
    } else m_httpsUrl = HttpsLimitFeedTransport::allowedUrl(QSettings().value(httpsKey).toString());
    connect(&m_timer, &QTimer::timeout, this, [this] { refreshInternal(false); });
    m_timer.setTimerType(Qt::PreciseTimer);
    m_timer.start(pollMs);
    QTimer::singleShot(0, this, [this] { refreshInternal(false); });
}

void UsageLimits::refresh()
{
    refreshInternal(true);
}

void UsageLimits::refreshInternal(bool manual)
{
    if (!m_live) return;
    const auto home = qEnvironmentVariable("T3CODE_HOME", QDir::home().filePath(QStringLiteral(".t3")));
    const auto now = QDateTime::currentMSecsSinceEpoch();
    QMap<QString, QString> uniqueStreams;
    auto limits = read(QDir(home).filePath(QStringLiteral("caches")), now, &uniqueStreams);
    applyRunway(limits, uniqueStreams, now);
    CustomResult custom{{}, QStringLiteral("disabled")};
    qint64 next = pollMs;
    for (const auto &entry : std::as_const(limits)) {
        const auto row = entry.toMap();
        const auto sample = m_samples.value(row.value("source").toString());
        for (const auto &item : row.value("windows").toList()) {
            const auto forecast = item.toMap().value("estimatedExhaustionAt").toLongLong();
            if (forecast > now) next = qMin(next, qMax(qint64(1), qMin(forecast,
                sample.older.value("checkedAt").toLongLong() + maxAge) - now));
        }
    }
    bool request = false;
    quint64 requestedId = 0;
    if (!m_customPath.isEmpty()) custom = readCustom(m_customPath, now);
    else if (!m_httpsUrl.isEmpty()) {
        request = !m_fetching && (manual || !m_lastFetch.isValid() || m_lastFetch.hasExpired(pollMs));
        if (request) {
            m_fetching = true;
            requestedId = ++m_requestSerial;
            m_lastFetch.start();
        }
        // Expire individual windows and accounts from sanitized readings only.
        // The raw HTTPS body is never cached.
        expireRemote(now);
        custom = m_remote;
        if (m_fetching) custom.status = custom.rows.isEmpty() ? QStringLiteral("loading") : QStringLiteral("refreshing");
        // Expiration may wake the timer earlier than the poll. It never creates
        // an automatic retry loop against a server with already-expired data.
        if (!m_fetching && m_lastFetch.isValid())
            next = qMin(next, qMax(qint64(1), pollMs - m_lastFetch.elapsed()));
    }
    if (custom.validUntil > 0)
        next = qMin(next, qMax(qint64(1), custom.validUntil - QDateTime::currentMSecsSinceEpoch()));
    m_timer.start(int(qMin(next, pollMs)));
    limits.append(custom.rows);
    if (custom.status != m_customStatus) {
        m_customStatus = custom.status;
        Q_EMIT customFeedChanged();
    }
    if (limits != m_limits) {
        m_limits = limits;
        Q_EMIT limitsChanged();
    }
    if (request && m_fetching && requestedId == m_requestSerial && !m_httpsUrl.isEmpty())
        m_transport->fetch(m_httpsUrl, requestedId);
}

void UsageLimits::stopRemote()
{
    ++m_requestSerial;
    m_fetching = false;
    if (m_transport) m_transport->cancel();
    m_lastFetch.invalidate();
    m_remote = {{}, QStringLiteral("unavailable")};
}

void UsageLimits::expireRemote(qint64 now)
{
    if (m_remote.rows.isEmpty()) return;
    QVariantList rows;
    qint64 validUntil = 0;
    const auto deadline = [&validUntil](qint64 at) {
        if (at > 0) validUntil = validUntil > 0 ? qMin(validUntil, at) : at;
    };
    for (const auto &entry : std::as_const(m_remote.rows)) {
        auto row = entry.toMap();
        const auto expiry = row.value("expiresAt").toLongLong();
        if (expiry <= now || !fresh(row.value("checkedAt").toLongLong(), now)) continue;
        QVariantList windows;
        const auto previous = row.value("windows").toList();
        for (const auto &window : previous) {
            const auto resets = window.toMap().value("resetsAt").toLongLong();
            if (resets > 0 && resets <= now) continue;
            deadline(resets);
            windows.append(window);
        }
        if (windows.isEmpty()) continue;
        deadline(expiry);
        row.insert("windows", windows);
        rows.append(row);
    }
    m_remote = {rows, rows.isEmpty() ? QStringLiteral("stale") : QStringLiteral("ready"), validUntil};
}

void UsageLimits::remoteFinished(quint64 requestId, const QByteArray &bytes, const QString &error)
{
    if (!m_fetching || requestId != m_requestSerial || m_httpsUrl.isEmpty()) return;
    m_fetching = false;
    const auto now = QDateTime::currentMSecsSinceEpoch();
    m_remote = error.isEmpty() ? parseCustom(bytes, now, now, true)
        : CustomResult{{}, error == "invalid" ? QStringLiteral("invalid") : QStringLiteral("unavailable")};
    refreshInternal(false);
}

QVariantList UsageLimits::read(const QString &directory, qint64 now, QMap<QString, QString> *uniqueStreams)
{
    // A provider can have several accounts; the most recently checked one speaks for it.
    QMap<QString, QPair<qint64, QVariantMap>> latest;
    QMap<QString, int> counts;
    if (uniqueStreams) uniqueStreams->clear();
    const auto files = QDir(directory).entryInfoList({QStringLiteral("*.json")}, QDir::Files | QDir::Readable);
    for (const auto &info : files) {
        const auto name = info.completeBaseName();
        const auto source = name.startsWith(u"claudeAgent") ? QStringLiteral("Claude Code")
            : name.startsWith(u"codex") ? QStringLiteral("Codex")
            : name.startsWith(u"antigravity") ? QStringLiteral("Antigravity") : QString();
        if (uniqueStreams && !source.isEmpty()) {
            if (++counts[source] == 1) uniqueStreams->insert(source, info.absoluteFilePath());
            else uniqueStreams->remove(source);
        }
        QFile file(info.filePath());
        if (source.isEmpty() || info.size() > 8 * 1024 * 1024 || !file.open(QIODevice::ReadOnly))
            continue;
        const auto usage = QJsonDocument::fromJson(file.readAll()).object().value("usageLimits").toObject();
        if (usage.isEmpty())
            continue;
        const auto checked = QDateTime::fromString(usage.value("checkedAt").toString(), Qt::ISODateWithMs).toMSecsSinceEpoch();
        QVariantList windows;
        for (const auto &value : usage.value("windows").toArray()) {
            const auto window = value.toObject();
            const auto resets = QDateTime::fromString(window.value("resetsAt").toString(), Qt::ISODateWithMs);
            // Past its reset time the recorded share no longer says anything.
            if (!window.value("usedPercent").isDouble() || !resets.isValid() || resets.toMSecsSinceEpoch() <= now)
                continue;
            windows.append(QVariantMap{{"used", qBound(0, qRound(window.value("usedPercent").toDouble()), 100)},
                {"resetsAt", resets.toMSecsSinceEpoch()}, {"minutes", window.value("windowDurationMins").toInt()},
                {"label", window.value("label").toString().left(60)},
                {"paceEligible", window.value("usedPercent").toDouble() >= 0 && window.value("usedPercent").toDouble() <= 100}});
        }
        const bool unavailable = !usage.value("unavailable").toObject().isEmpty();
        if (windows.isEmpty() && !unavailable)
            continue;
        const auto previous = latest.constFind(source);
        if (previous == latest.cend() || checked > previous->first)
            latest.insert(source, {checked, {{"source", source}, {"windows", windows}, {"checkedAt", checked},
                                             {"unavailable", windows.isEmpty()}}});
    }
    QVariantList rows;
    for (const auto &entry : std::as_const(latest))
        rows.append(entry.second);
    return rows;
}

qint64 UsageLimits::estimateExhaustion(const QVariantMap &previous, const QVariantMap &current,
                                      const QVariantMap &window, qint64 now)
{
    const auto from = previous.value("checkedAt").toLongLong();
    const auto to = current.value("checkedAt").toLongLong();
    if (!fresh(from, now) || !fresh(to, now) || to > now || to - from < 2 * pollMs
        || previous.value("source") != current.value("source")
        || previous.value("unavailable").toBool() || current.value("unavailable").toBool()) return 0;
    const auto reset = window.value("resetsAt").toLongLong();
    const auto minutes = window.value("minutes").toInt();
    const auto name = window.value("label").toString();
    if (reset <= now || minutes <= 0 || minutes > 525600 || name.isEmpty() || !window.value("paceEligible").toBool()) return 0;
    if (from < reset - qint64(minutes) * pollMs) return 0;
    const auto matches = [&](const QVariantMap &row) {
        QVariantList matching;
        for (const auto &entry : row.value("windows").toList()) {
            const auto candidate = entry.toMap();
            if (candidate.value("label") == name && candidate.value("minutes").toInt() == minutes
                && candidate.value("resetsAt").toLongLong() == reset) matching.append(entry);
        }
        return matching;
    };
    const auto old = matches(previous), latest = matches(current);
    if (old.size() != 1 || latest.size() != 1 || !old.first().toMap().value("paceEligible").toBool()) return 0;
    const int used = window.value("used").toInt();
    const int change = used - old.first().toMap().value("used").toInt();
    if (change < 2 || used < 0 || used >= 100) return 0;
    const auto forecast = to + qint64(std::ceil(double(100-used) * double(to-from) / change));
    // No claim of exhaustion when the line reaches 100 after reset, or would
    // already be exhausted without a fresh confirming reading.
    return forecast > now && forecast < reset ? forecast : 0;
}

void UsageLimits::applyRunway(QVariantList &rows, const QMap<QString, QString> &streams, qint64 now)
{
    QMap<QString, Samples> next;
    for (auto &entry : rows) {
        auto row = entry.toMap();
        const auto provider = row.value("source").toString();
        const auto stream = streams.value(provider);
        if (stream.isEmpty() || row.value("unavailable").toBool() || !fresh(row.value("checkedAt").toLongLong(), now)) continue;
        auto sample = m_samples.value(provider);
        const auto checked = row.value("checkedAt").toLongLong();
        const auto latest = sample.newer.value("checkedAt").toLongLong();
        if (sample.stream != stream || checked < latest || (checked == latest && sample.newer != row)) sample = {};
        if (checked != sample.newer.value("checkedAt").toLongLong()) {
            sample.older = sample.newer;
            sample.newer = row;
        }
        sample.stream = stream;
        next.insert(provider, sample);
        QVariantList windows;
        for (const auto &item : row.value("windows").toList()) {
            auto window = item.toMap();
            if (const auto forecast = estimateExhaustion(sample.older, row, window, now); forecast > 0)
                window.insert("estimatedExhaustionAt", forecast);
            windows.append(window);
        }
        row.insert("windows", windows);
        entry = row;
    }
    m_samples = std::move(next);
}

bool UsageLimits::chooseCustomFeed(const QUrl &url)
{
    if (!m_live || !url.isLocalFile() || !url.host().isEmpty()) return false;
    if (!isLocalJson(url.toLocalFile())) return false;
    const auto path = QDir::cleanPath(url.toLocalFile());
    if (!isLocalJson(path) || !QFileInfo(path).isFile()) return false;
    stopRemote();
    m_httpsUrl.clear();
    m_customPath = path;
    QSettings().remove(httpsKey);
    QSettings().setValue(customKey, path);
    refresh();
    Q_EMIT customFeedChanged();
    return true;
}

bool UsageLimits::validCustomHttps(const QString &text) const
{
    return m_live && !HttpsLimitFeedTransport::allowedUrl(text).isEmpty();
}

bool UsageLimits::chooseCustomHttps(const QString &text)
{
    if (!m_live) return false;
    const auto url = HttpsLimitFeedTransport::allowedUrl(text);
    if (url.isEmpty()) return false;
    stopRemote();
    m_customPath.clear();
    m_httpsUrl = url;
    QSettings().remove(customKey);
    QSettings().setValue(httpsKey, url.toString(QUrl::FullyEncoded));
    refresh();
    Q_EMIT customFeedChanged();
    return true;
}

void UsageLimits::removeCustomFeed()
{
    if (!m_live || !customFeedEnabled()) return;
    stopRemote();
    m_customPath.clear();
    m_httpsUrl.clear();
    QSettings().remove(customKey);
    QSettings().remove(httpsKey);
    refresh();
    Q_EMIT customFeedChanged();
}

UsageLimits::CustomResult UsageLimits::readCustom(const QString &path, qint64 now)
{
    const QFileInfo info(path);
    if (!isLocalJson(path) || !info.isFile() || !info.isReadable())
        return {{}, "unavailable"};
    if (info.size() > maxCustomBytes) return {{}, "invalid"};
    const auto modified = info.lastModified().toMSecsSinceEpoch();
    if (!fresh(modified, now)) return {{}, "stale"};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {{}, "unavailable"};
    const auto bytes = file.read(maxCustomBytes + 1);
    return parseCustom(bytes, now, modified, false);
}

UsageLimits::CustomResult UsageLimits::parseCustom(const QByteArray &bytes, qint64 now, qint64 modified, bool remote)
{
    if (bytes.size() > maxCustomBytes || bytes.isEmpty()) return {{}, "invalid"};
    if (!fresh(modified, now)) return {{}, "stale"};
    QJsonParseError error;
    const auto document = QJsonDocument::fromJson(bytes, &error);
    if (error.error != QJsonParseError::NoError) return {{}, "invalid"};

    QJsonArray accounts;
    auto rootCheckedAt = modified;
    bool timestamped = false;
    auto validUntil = modified + maxAge;
    if (document.isArray()) accounts = document.array();
    else if (document.isObject()) {
        const auto root = document.object();
        const auto checked = firstValue(root, "checked_at", "checkedAt");
        if (!checked.isUndefined()) {
            timestamped = true;
            rootCheckedAt = timestamp(checked);
            if (!fresh(rootCheckedAt, now)) return {{}, "stale"};
            validUntil = qMin(validUntil, rootCheckedAt + maxAge);
        }
        if (root.contains("accounts")) {
            if (!root.value("accounts").isArray()) return {{}, "invalid"};
            accounts = root.value("accounts").toArray();
        } else accounts.append(root);
    } else return {{}, "invalid"};
    if (accounts.isEmpty() || accounts.size() > maxAccounts) return {{}, "invalid"};

    const auto rootExpiry = validUntil;
    QSet<QString> names;
    QVariantList rows;
    for (const auto &entry : accounts) {
        const auto account = entry.toObject();
        const auto name = label(account.value("name"), 48);
        if (name.isEmpty() || names.contains(name.toCaseFolded())) return {{}, "invalid"};
        names.insert(name.toCaseFolded());
        const auto checked = firstValue(account, "checked_at", "checkedAt");
        if (remote && !timestamped && checked.isUndefined()) return {{}, "invalid"};
        const auto checkedAt = checked.isUndefined() ? rootCheckedAt : timestamp(checked);
        if (!fresh(checkedAt, now)) return {{}, "stale"};
        validUntil = qMin(validUntil, checkedAt + maxAge);
        const auto value = account.value("windows");
        if (!value.isArray()) return {{}, "invalid"};
        const auto windows = value.toArray();
        if (windows.isEmpty() || windows.size() > maxWindows) return {{}, "invalid"};
        QSet<QString> labels;
        QVariantList readings;
        for (const auto &entry : windows) {
            const auto window = entry.toObject();
            const auto name = label(window.value("label"), 48);
            const auto used = window.value("used");
            if (name.isEmpty() || labels.contains(name.toCaseFolded()) || !used.isDouble()
                || !std::isfinite(used.toDouble()) || used.toDouble() < 0)
                return {{}, "invalid"};
            labels.insert(name.toCaseFolded());
            double percent = used.toDouble();
            if (window.contains("of")) {
                const auto of = window.value("of");
                if (!of.isDouble() || !std::isfinite(of.toDouble()) || of.toDouble() <= 0)
                    return {{}, "invalid"};
                percent = used.toDouble() >= of.toDouble() ? 100 : used.toDouble() / of.toDouble() * 100;
            }
            const auto reset = firstValue(window, "resets_at", "resetsAt");
            const qint64 resetsAt = reset.isUndefined() ? 0 : timestamp(reset);
            if (!reset.isUndefined() && resetsAt <= 0) return {{}, "invalid"};
            const auto minutes = window.value("minutes");
            if (!minutes.isUndefined() && (!minutes.isDouble()
                || minutes.toDouble() != minutes.toInt() || minutes.toInt() <= 0 || minutes.toInt() > 525600))
                return {{}, "invalid"};
            if (resetsAt > 0 && resetsAt <= now) continue;
            if (resetsAt > 0) validUntil = qMin(validUntil, resetsAt);
            readings.append(QVariantMap{{"used", qRound(qBound(0.0, percent, 100.0))},
                {"resetsAt", resetsAt}, {"minutes", minutes.toInt()}, {"label", name}, {"custom", true}});
        }
        if (!readings.isEmpty()) {
            // Distinct from the legacy provider names. Never infer a user's account
            // identity from filenames or merge this data into the T3 provider row.
            QVariantMap row{{"source", (remote ? QStringLiteral("HTTPS · ") : QStringLiteral("Local · ")) + name},
                {"windows", readings}, {"checkedAt", checkedAt}, {"unavailable", false}, {"custom", true}};
            if (remote) row.insert("expiresAt", qMin(rootExpiry, checkedAt + maxAge));
            rows.append(row);
        }
    }
    return {rows, rows.isEmpty() ? QStringLiteral("stale") : QStringLiteral("ready"), rows.isEmpty() ? 0 : validUntil};
}
