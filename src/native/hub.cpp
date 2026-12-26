#include "hub.h"
#include <QDateTime>
#include <QFutureWatcher>
#include <QUuid>
#include <QtConcurrentRun>
#include <algorithm>

NativeHub::NativeHub(bool testing) : m_testing(testing)
{
    if (testing) m_audio["players"] = QVariantList{QVariantMap{{"app", "Player"}, {"key", "player"},
        {"volume", 50}, {"muted", false}, {"indexes", QStringList{"player"}}}};
    m_worker.setMaxThreadCount(1);
    m_timer.setInterval(1250);
    connect(&m_timer, &QTimer::timeout, this, &NativeHub::refreshAudio);
    m_routes.setInterval(2000);
    connect(&m_routes, &QTimer::timeout, this, [this] { if (!mixing()) refreshAudio(); });
    m_notices.setInterval(5000);
    connect(&m_notices, &QTimer::timeout, this, [this] { readNotices(false); });
}
NativeHub::~NativeHub()
{
    m_worker.waitForDone();
    if (!m_testing) Platform::stopMixer();
}

void NativeHub::setMixing(bool active)
{
    if (active == mixing()) return;
    if (active) m_timer.start();
    else m_timer.stop();
    Q_EMIT mixingChanged();
}

void NativeHub::change(const QStringList &keys, const QString &field, const QVariant &value)
{
    if (m_testing) return;
    for (const auto &key : keys) {
        auto row = m_changes.value(key).toMap();
        row[field] = value;
        m_changes.insert(key, row);
    }
    refreshAudio();
}
void NativeHub::setPlayerVolume(const QStringList &keys, int value) { change(keys, "volume", qBound(0, value, 100)); }
void NativeHub::mutePlayer(const QStringList &keys, bool muted) { change(keys, "muted", muted); }
void NativeHub::selectAudio(bool input, const QString &name) { if (!input) change({"@output"}, "name", name); }

void NativeHub::refreshAudio()
{
    if (m_testing || m_polling) return;
    m_polling = true;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        m_polling = false;
        auto result = watcher->result();
        watcher->deleteLater();
        if (result.take("routing").toBool()) m_routes.start();
        else m_routes.stop();
        if (result.take("failed").toBool()) Q_EMIT failed("mixer");
        if (!m_changes.isEmpty()) { refreshAudio(); return; }
        if (m_audio != result) { m_audio = result; Q_EMIT audioChanged(); }
    });
    watcher->setFuture(QtConcurrent::run(&m_worker, [changes = std::exchange(m_changes, {})] {
        return Platform::mixer(changes);
    }));
}

void NativeHub::post(const QString &summary, const QString &text, const QString &page)
{
    if (summary.isEmpty()) return;
    m_local.prepend(QVariantMap{{"id", QUuid::createUuid().toString()}, {"source", "Prizma"},
        {"summary", summary}, {"body", text}, {"at", QDateTime::currentMSecsSinceEpoch()},
        {"desktop", true}, {"actionable", !page.isEmpty()}, {"page", page}});
    if (m_local.size() > 50) m_local.removeLast();
    Q_EMIT historyChanged();
    if (!m_testing && !m_quiet) Platform::notify(summary, text);
}
void NativeHub::clear()
{
    m_local.clear();
    m_external.clear();
    Q_EMIT historyChanged();
}
bool NativeHub::open(const QString &id)
{
    for (const auto &item : std::as_const(m_local)) {
        const auto row = item.toMap();
        if (row.value("id") != id) continue;
        Q_EMIT navigate(row.value("page").toString());
        return true;
    }
    return false;
}
QVariantList NativeHub::history() const
{
    auto rows = m_local + m_external;
    std::stable_sort(rows.begin(), rows.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("at").toLongLong() > b.toMap().value("at").toLongLong();
    });
    return rows;
}
void NativeHub::toggleListening()
{
    if (!canListen()) return;
    if (!listening()) { readNotices(true); return; }
    ++m_generation;
    m_notices.stop();
    m_external.clear();
    Q_EMIT historyChanged();
    Q_EMIT listeningChanged();
}
void NativeHub::readNotices(bool request)
{
    if (m_requesting) return;
    m_requesting = true;
    Q_EMIT listeningChanged();
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher, generation = m_generation] {
        auto result = watcher->result();
        watcher->deleteLater();
        m_requesting = false;
        if (generation == m_generation) {
            if (result.value("allowed").toBool()) m_notices.start();
            else { m_notices.stop(); Q_EMIT failed("notifications"); }
            const auto rows = result.value("rows").toList();
            if (m_external != rows) { m_external = rows; Q_EMIT historyChanged(); }
        }
        Q_EMIT listeningChanged();
    });
    watcher->setFuture(QtConcurrent::run(Platform::noticeJob(request)));
}
