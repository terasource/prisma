#include "planner.h"
#include "planner_ics.h"
#include "planner_local_time.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QTimeZone>
#include <QUrl>
#include <QUuid>
#include <algorithm>
#include <utility>
#include <optional>

namespace {
const QString taskGroup = QStringLiteral("planner/tasks/");
const QString eventGroup = QStringLiteral("planner/events/");
constexpr int maxChecklistItems = 24;
constexpr int maxChecklistTitle = 160;
constexpr int maxTaskTitle = 2048;
constexpr int maxCalendarLabel = 40;
constexpr int maxCalendarLabels = 32;

std::optional<QString> normalizedCalendarLabel(const QString &raw)
{
    if (raw.size() > maxCalendarLabel) return std::nullopt;
    // This is an explicitly typed local grouping word, not a path, URI,
    // provider id, freeform description, or inferred source metadata.
    for (const auto ch : raw)
        if (!(ch.isLetterOrNumber() || ch.isMark() || ch == u' ' || ch == u'-' || ch == u'_'))
            return std::nullopt;
    const auto label = raw.trimmed().normalized(QString::NormalizationForm_C);
    if (label.size() > maxCalendarLabel) return std::nullopt;
    if (!label.isEmpty() && std::none_of(label.begin(), label.end(), [](QChar ch) { return ch.isLetterOrNumber(); }))
        return std::nullopt;
    return label;
}

QString calendarLabelOf(const QVariantMap &event)
{
    if (event.value("icsKey").toString().isEmpty()) return {};
    const auto value = event.value("calendarLabel");
    if (value.metaType().id() != QMetaType::QString) return {};
    const auto normalized = normalizedCalendarLabel(value.toString());
    return normalized && *normalized == value.toString() ? *normalized : QString{};
}

QSet<QString> calendarLabels(const QVariantList &records)
{
    QSet<QString> result;
    for (const auto &entry : records) {
        const auto label = calendarLabelOf(entry.toMap());
        if (!label.isEmpty()) result.insert(label);
    }
    return result;
}


QString newId()
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

bool validId(const QString &id)
{
    return !QUuid(id).isNull() && QUuid(id).toString(QUuid::WithoutBraces) == id;
}

QString checklistTitle(const QString &raw)
{
    const auto name = raw.trimmed();
    if (name.isEmpty() || name.size() > maxChecklistTitle) return {};
    for (const auto ch : name) {
        const auto code = ch.unicode();
        if (ch.category() == QChar::Other_Control || (code >= 0x202a && code <= 0x202e)
            || (code >= 0x2066 && code <= 0x2069)) return {};
    }
    return name;
}

// Rename has the same bounded single-line representation as task export.
// Leave legacy creation/checklist projection unchanged; never truncate or
// silently repair an existing oversized or malformed title during an edit.
QString renameTitle(const QString &raw, int limit)
{
    if (raw.size() > limit) return {};
    for (const auto ch : raw) {
        const auto code = ch.unicode();
        if (ch.category() == QChar::Other_Control || (code >= 0x2028 && code <= 0x202e)
            || (code >= 0x2066 && code <= 0x2069)) return {};
    }
    return raw.trimmed();
}

bool titleMatches(const QVariantMap &record, const QString &expected)
{
    const auto title = record.value("title");
    return title.metaType().id() == QMetaType::QString && title.toString() == expected;
}

std::optional<QVariantList> checklistOf(const QVariantMap &record)
{
    if (!record.contains("checklist")) return QVariantList{};
    const auto value = record.value("checklist");
    if (value.metaType().id() != QMetaType::QVariantList) return std::nullopt;
    const auto items = value.toList();
    if (items.size() > maxChecklistItems) return std::nullopt;
    QSet<QString> ids;
    for (const auto &entry : items) {
        if (entry.metaType().id() != QMetaType::QVariantMap) return std::nullopt;
        const auto item = entry.toMap();
        const auto identifier = item.value("id");
        const auto title = item.value("title");
        if (identifier.metaType().id() != QMetaType::QString || !validId(identifier.toString())
            || ids.contains(identifier.toString()) || title.metaType().id() != QMetaType::QString
            || checklistTitle(title.toString()).isEmpty()
            || checklistTitle(title.toString()) != title.toString()
            || item.value("completed").metaType().id() != QMetaType::Bool) return std::nullopt;
        ids.insert(identifier.toString());
    }
    return items;
}

void setChecklist(QVariantMap &record, const QVariantList &items)
{
    if (items.isEmpty()) record.remove("checklist");
    else record.insert("checklist", items);
}

bool validDueDate(const QString &date)
{
    if (date.isEmpty()) return true;
    if (date.size() != 10) return false;
    const auto day = QDate::fromString(date, Qt::ISODate);
    return day.isValid() && day.toString(Qt::ISODate) == date;
}

std::optional<QString> dueDateOf(const QVariantMap &record)
{
    if (!record.contains("dueDate")) return QString{};
    const auto date = record.value("dueDate");
    if (date.metaType().id() != QMetaType::QString || !validDueDate(date.toString())) return std::nullopt;
    return date.toString();
}

bool validEventClock(const QString &text)
{
    const auto time = QTime::fromString(text, "HH:mm");
    return time.isValid() && time.toString("HH:mm") == text;
}

// QVariant's value equality can coerce a number/string comparison. For a
// reviewed write, compare type and nested values as well. Unmanageable deep
// or unsupported metadata fails closed instead of being silently repaired.
bool sameStoredEventValue(const QVariant &left, const QVariant &right, int depth = 0)
{
    if (depth > 16 || left.metaType() != right.metaType()) return false;
    const auto compareMap = [&](const auto &a, const auto &b) {
        if (a.size() != b.size()) return false;
        for (auto it = a.cbegin(); it != a.cend(); ++it) {
            const auto other = b.constFind(it.key());
            if (other == b.cend() || !sameStoredEventValue(it.value(),other.value(),depth+1)) return false;
        }
        return true;
    };
    if (left.metaType().id() == QMetaType::QVariantMap) return compareMap(left.toMap(),right.toMap());
    if (left.metaType().id() == QMetaType::QVariantHash) return compareMap(left.toHash(),right.toHash());
    if (left.metaType().id() == QMetaType::QVariantList) {
        const auto a = left.toList(), b = right.toList();
        if (a.size() != b.size()) return false;
        for (qsizetype i=0; i<a.size(); ++i)
            if (!sameStoredEventValue(a.at(i),b.at(i),depth+1)) return false;
        return true;
    }
    return left == right;
}

std::optional<QVariantMap> localEventDraft(const QVariantMap &record, const QString &id)
{
    if (!validId(id) || record.value("id").metaType().id() != QMetaType::QString
        || record.value("id").toString() != id) return std::nullopt;
    // Imported events, reminders and malformed/ambiguous event types are
    // never reclassified as ordinary editable local appointments.
    for (const auto *field : {"icsKey", "kind", "allDay", "endDate", "calendarLabel"})
        if (record.contains(field)) return std::nullopt;
    if (record.contains("sourceKind") && (record.value("sourceKind").metaType().id() != QMetaType::QString
        || record.value("sourceKind").toString() != u"local")) return std::nullopt;
    for (const auto *field : {"date", "time", "title"})
        if (record.value(field).metaType().id() != QMetaType::QString) return std::nullopt;
    auto date = record.value("date").toString(), time = record.value("time").toString();
    const auto title = record.value("title").toString();
    if (date.isEmpty() || !validDueDate(date) || !validEventClock(time)
        || title.isEmpty() || renameTitle(title,maxTaskTitle) != title) return std::nullopt;
    const auto link = record.value("link").toString();
    if (record.contains("link") && (record.value("link").metaType().id() != QMetaType::QString
        || link.isEmpty() || Planner::webLink(link) != link)) return std::nullopt;
    const bool timed = record.contains("at");
    if (timed != record.contains("endsAt")) return std::nullopt;
    QString end;
    if (timed) {
        if (record.value("at").metaType().id() != QMetaType::LongLong
            || record.value("endsAt").metaType().id() != QMetaType::LongLong) return std::nullopt;
        const auto at = record.value("at").toLongLong(), endsAt = record.value("endsAt").toLongLong();
        const auto start = QDateTime::fromMSecsSinceEpoch(at), finish = QDateTime::fromMSecsSinceEpoch(endsAt);
        if (!start.isValid() || !finish.isValid() || start.date() != finish.date()) return std::nullopt;
        date = start.date().toString(Qt::ISODate);
        time = start.time().toString("HH:mm");
        end = finish.time().toString("HH:mm");
        // A timezone change can yield an overnight, ambiguous or
        // sub-minute interval. Do not round/reinterpret an existing instant.
        const auto interval = PlannerLocalTime::sameDay(date,time,end,QTimeZone::LocalTime);
        if (!interval.error.isEmpty() || interval.at != at || interval.endsAt != endsAt) return std::nullopt;
    }
    return QVariantMap{{"id",id},{"title",title},{"date",date},{"time",time},{"endTime",end},
                       {"link",link},{"timed",timed}};
}

QByteArray foldedLine(const QByteArray &line);

QByteArray summaryLine(QString title)
{
    title.replace(u'\\', QStringLiteral("\\\\"));
    title.replace(QStringLiteral("\r\n"), QStringLiteral("\n"));
    title.replace(u'\r', u'\n');
    title.replace(u'\n', QStringLiteral("\\n"));
    title.replace(u',', QStringLiteral("\\,"));
    title.replace(u';', QStringLiteral("\\;"));
    return foldedLine("SUMMARY:" + title.toUtf8());
}

QByteArray foldedLine(const QByteArray &line)
{
    QByteArray folded;
    int column = 0;
    for (qsizetype i = 0; i < line.size();) {
        qsizetype end = i + 1;
        while (end < line.size() && (line[end] & 0xc0) == 0x80)
            ++end;
        if (column + end - i > 75) {
            folded += "\r\n ";
            column = 1;
        }
        folded.append(line.constData() + i, end - i);
        column += int(end - i);
        i = end;
    }
    return folded + "\r\n";
}
}

Planner::Planner(QObject *parent) : QObject(parent) {}

QVariantList Planner::records(const QString &group) const
{
    QVariantList result;
    for (const QString &key : m_settings.allKeys()) {
        if (key.startsWith(group) && validId(key.mid(group.size())))
            result.append(m_settings.value(key));
    }
    return result;
}

QVariantList Planner::tasks() const
{
    auto result = records(taskGroup);
    // Malformed optional data is never migrated or overwritten. Expose an
    // unavailable marker rather than rendering or silently repairing it.
    for (auto &entry : result) {
        auto task = entry.toMap();
        if (!checklistOf(task)) {
            task.remove("checklist");
            task.insert("checklistUnavailable", true);
        } else {
            task.remove("checklistUnavailable");
        }
        if (!dueDateOf(task)) {
            task.remove("dueDate");
            task.insert("dueDateUnavailable", true);
        } else {
            task.remove("dueDateUnavailable");
        }
        if (task != entry.toMap()) entry = task;
    }
    std::stable_sort(result.begin(), result.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("created").toLongLong() < b.toMap().value("created").toLongLong();
    });
    return result;
}

QVariantList Planner::events() const
{
    auto result = records(eventGroup);
    for (auto &entry : result) {
        // Imported and explicitly duration-bearing manual events retain an
        // absolute instant. Recompute their local presentation on read.
        auto event = entry.toMap();
        const bool imported = !event.value("icsKey").toString().isEmpty();
        // Derived, fixed source facet only. Never persist a source path or
        // infer a label from the imported filename or UID.
        event.insert("sourceKind", imported ? QStringLiteral("ics") : QStringLiteral("local"));
        if (calendarLabelOf(event).isEmpty()) event.remove("calendarLabel");
        if ((imported || event.contains("endsAt")) && !event.value("allDay").toBool() && event.contains("at")) {
            const auto local = QDateTime::fromMSecsSinceEpoch(event.value("at").toLongLong());
            event.insert("date", local.date().toString(Qt::ISODate));
            event.insert("time", local.time().toString("HH:mm"));
        }
        entry = event;
    }
    std::stable_sort(result.begin(), result.end(), [](const QVariant &a, const QVariant &b) {
        const auto left = a.toMap(), right = b.toMap();
        return left.value("date").toString() + left.value("time").toString()
            < right.value("date").toString() + right.value("time").toString();
    });
    return result;
}

bool Planner::save(QString group, QVariantMap record)
{
    m_settings.setValue(group + record.value("id").toString(), record);
    m_settings.sync();
    return m_settings.status() == QSettings::NoError;
}

bool Planner::remove(QString group, const QString &id)
{
    if (!validId(id) || !m_settings.contains(group + id))
        return false;
    m_settings.remove(group + id);
    m_settings.sync();
    return m_settings.status() == QSettings::NoError;
}

bool Planner::addTask(const QString &title)
{
    return saveTask(title, {});
}

bool Planner::addTaskWithDueDate(const QString &title, const QString &date)
{
    return saveTask(title, {}, date);
}

bool Planner::addProjectTask(const QString &title, const QString &projectPath)
{
    if (projectPath.isEmpty() || !QDir::isAbsolutePath(projectPath))
        return false;
    return saveTask(title, QDir::cleanPath(projectPath));
}

bool Planner::saveTask(const QString &title, const QString &projectPath, const QString &dueDate)
{
    const auto name = title.trimmed();
    if (name.isEmpty() || !validDueDate(dueDate))
        return false;
    QVariantMap record{{"id", newId()}, {"title", name}, {"completed", false},
                       {"created", QDateTime::currentMSecsSinceEpoch()}};
    if (!projectPath.isEmpty())
        record.insert("projectPath", projectPath);
    if (!dueDate.isEmpty())
        record.insert("dueDate", dueDate);
    if (!save(taskGroup, record))
        return false;
    Q_EMIT tasksChanged();
    return true;
}

int Planner::checklistLimit() const
{
    return maxChecklistItems;
}

QVariantMap Planner::storedTask(const QString &id) const
{
    if (!validId(id)) return {};
    const auto record = m_settings.value(taskGroup + id).toMap();
    return record.value("id").toString() == id ? record : QVariantMap{};
}

bool Planner::saveTaskChange(const QVariantMap &before, const QVariantMap &after)
{
    if (save(taskGroup, after)) return true;
    // Best effort rollback if a write fails; never advertise success.
    m_settings.setValue(taskGroup + before.value("id").toString(), before);
    m_settings.sync();
    return false;
}

void Planner::invalidateTaskUndo(const QString &id)
{
    if (m_taskDeletion.taskId == id) m_taskDeletion = {};
}

bool Planner::setCompleted(const QString &id, bool completed)
{
    const auto before = storedTask(id);
    if (before.isEmpty()) return false;
    if (before.value("completed").metaType().id() == QMetaType::Bool
        && before.value("completed").toBool() == completed) return true;
    auto record = before;
    record.insert("completed", completed);
    if (!saveTaskChange(before, record)) return false;
    invalidateTaskUndo(id);
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::setTaskDueDate(const QString &id, const QString &date, const QString &expected)
{
    if (!validDueDate(date) || !validDueDate(expected)) return false;
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) return false;
    const auto before = storedTask(id);
    if (before.isEmpty()) return false;
    const auto previous = dueDateOf(before);
    if (!previous || *previous != expected) return false; // stale or malformed stored data
    if (*previous == date) return true;
    auto after = before;
    if (date.isEmpty()) after.remove("dueDate");
    else after.insert("dueDate", date);
    if (!saveTaskChange(before, after)) return false;
    invalidateTaskUndo(id);
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::renameTask(const QString &id, const QString &title, const QString &expected)
{
    const auto name = renameTitle(title, maxTaskTitle);
    if (!validId(id) || name.isEmpty() || renameTitle(expected, maxTaskTitle).isEmpty()) return false;
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) return false;
    const auto before = storedTask(id);
    if (before.isEmpty() || !titleMatches(before, expected)) return false;
    if (name == expected) return true;
    auto after = before;
    after.insert("title", name);
    if (!saveTaskChange(before, after)) return false;
    invalidateTaskUndo(id);
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::removeTask(const QString &id)
{
    const auto before = storedTask(id);
    if (before.isEmpty()) return false;
    m_settings.remove(taskGroup + id);
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) {
        m_settings.setValue(taskGroup + id, before);
        m_settings.sync();
        return false;
    }
    m_taskDeletion = {newId(), id, before, {}, true};
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::addChecklistItem(const QString &taskId, const QString &title)
{
    const auto before = storedTask(taskId);
    const auto name = checklistTitle(title);
    if (before.isEmpty() || name.isEmpty()) return false;
    auto items = checklistOf(before);
    if (!items || items->size() >= maxChecklistItems) return false;
    items->append(QVariantMap{{"id", newId()}, {"title", name}, {"completed", false}});
    auto after = before;
    setChecklist(after, *items);
    if (!saveTaskChange(before, after)) return false;
    invalidateTaskUndo(taskId);
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::setChecklistItemCompleted(const QString &taskId, const QString &itemId, bool completed)
{
    if (!validId(itemId)) return false;
    const auto before = storedTask(taskId);
    if (before.isEmpty()) return false;
    auto items = checklistOf(before);
    if (!items) return false;
    for (auto &entry : *items) {
        auto item = entry.toMap();
        if (item.value("id").toString() != itemId) continue;
        if (item.value("completed").toBool() == completed) return true;
        item.insert("completed", completed);
        entry = item;
        auto after = before;
        setChecklist(after, *items);
        if (!saveTaskChange(before, after)) return false;
        invalidateTaskUndo(taskId);
        Q_EMIT tasksChanged();
        return true;
    }
    return false;
}

bool Planner::renameChecklistItem(const QString &taskId, const QString &itemId,
                                  const QString &title, const QString &expected)
{
    const auto name = renameTitle(title, maxChecklistTitle);
    if (!validId(taskId) || !validId(itemId) || name.isEmpty()
        || renameTitle(expected, maxChecklistTitle).isEmpty()) return false;
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) return false;
    const auto before = storedTask(taskId);
    if (before.isEmpty()) return false;
    auto items = checklistOf(before);
    if (!items) return false;
    for (auto &entry : *items) {
        auto item = entry.toMap();
        if (item.value("id").toString() != itemId) continue;
        if (!titleMatches(item, expected)) return false;
        if (name == expected) return true;
        item.insert("title", name);
        entry = item;
        auto after = before;
        setChecklist(after, *items);
        if (!saveTaskChange(before, after)) return false;
        invalidateTaskUndo(taskId);
        Q_EMIT tasksChanged();
        return true;
    }
    return false;
}

bool Planner::moveChecklistItem(const QString &taskId, const QString &itemId, int delta,
                                const QVariantList &expectedOrder)
{
    if (!validId(taskId) || !validId(itemId) || (delta != -1 && delta != 1)
        || expectedOrder.size() < 2 || expectedOrder.size() > maxChecklistItems) return false;
    // Re-read the task before the exact-order compare. Preserve any newer
    // title/completion or parent metadata while refusing a stale index/order.
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) return false;
    const auto before = storedTask(taskId);
    if (before.isEmpty()) return false;
    auto items = checklistOf(before);
    if (!items || items->size() != expectedOrder.size()) return false;
    qsizetype from = -1;
    for (qsizetype i = 0; i < items->size(); ++i) {
        const auto currentId = items->at(i).toMap().value("id").toString();
        if (expectedOrder.at(i).metaType().id() != QMetaType::QString
            || expectedOrder.at(i).toString() != currentId) return false;
        if (currentId == itemId) from = i;
    }
    const auto to = from + delta;
    if (from < 0 || to < 0 || to >= items->size()) return false;
    items->swapItemsAt(from, to);
    auto after = before;
    setChecklist(after, *items);
    if (!saveTaskChange(before, after)) return false;
    invalidateTaskUndo(taskId);
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::removeChecklistItem(const QString &taskId, const QString &itemId)
{
    if (!validId(itemId)) return false;
    const auto before = storedTask(taskId);
    if (before.isEmpty()) return false;
    auto items = checklistOf(before);
    if (!items) return false;
    for (qsizetype i = 0; i < items->size(); ++i) {
        if (items->at(i).toMap().value("id").toString() != itemId) continue;
        items->removeAt(i);
        auto after = before;
        setChecklist(after, *items);
        if (!saveTaskChange(before, after)) return false;
        m_taskDeletion = {newId(), taskId, before, after, false};
        Q_EMIT tasksChanged();
        return true;
    }
    return false;
}

bool Planner::taskUndoMatches() const
{
    if (m_taskDeletion.token.isEmpty() || !validId(m_taskDeletion.taskId)
        || m_settings.status() != QSettings::NoError) return false;
    const auto key = taskGroup + m_taskDeletion.taskId;
    return m_taskDeletion.wholeTask ? !m_settings.contains(key)
        : m_settings.contains(key) && m_settings.value(key).toMap() == m_taskDeletion.expected;
}

QVariantMap Planner::taskUndo() const
{
    if (!taskUndoMatches()) return {};
    return {{"token", m_taskDeletion.token}, {"taskId", m_taskDeletion.taskId},
        {"kind", m_taskDeletion.wholeTask ? QStringLiteral("task") : QStringLiteral("checklist")}};
}

bool Planner::undoTaskDeletion(const QString &token)
{
    if (token.isEmpty() || token != m_taskDeletion.token) return false;
    // Refresh settings before comparing the exact post-deletion state.
    // Another writer's task, item or edit is never overwritten by undo.
    m_settings.sync();
    if (!taskUndoMatches()) {
        m_taskDeletion = {};
        Q_EMIT tasksChanged();
        return false;
    }
    const auto snapshot = std::exchange(m_taskDeletion, {});
    if (!save(taskGroup, snapshot.before)) {
        const auto key = taskGroup + snapshot.taskId;
        if (snapshot.wholeTask) m_settings.remove(key);
        else m_settings.setValue(key, snapshot.expected);
        m_settings.sync();
        Q_EMIT tasksChanged();
        return false;
    }
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::addEvent(const QString &date, const QString &time, const QString &title, const QString &link)
{
    return saveEvent(date,time,title,link);
}

QString Planner::timedEventTimeError(const QString &date, const QString &time, const QString &endTime) const
{
    return PlannerLocalTime::sameDay(date,time,endTime,QTimeZone::LocalTime).error;
}

bool Planner::addTimedEvent(const QString &date, const QString &time, const QString &endTime,
                            const QString &title, const QString &link)
{
    const auto interval = PlannerLocalTime::sameDay(date,time,endTime,QTimeZone::LocalTime);
    if (!interval.error.isEmpty()) return false;
    return saveEvent(date,time,title,link,{{"at",interval.at},{"endsAt",interval.endsAt}});
}

bool Planner::saveEvent(const QString &date, const QString &time, const QString &title, const QString &link,
                        const QVariantMap &interval)
{
    const QDate day = QDate::fromString(date, Qt::ISODate);
    const QTime start = QTime::fromString(time, "HH:mm");
    if (!day.isValid() || day.toString(Qt::ISODate) != date || !start.isValid()
        || start.toString("HH:mm") != time || title.trimmed().isEmpty())
        return false;
    const auto address = webLink(link);
    if (address.isEmpty() && !link.trimmed().isEmpty())
        return false;
    QVariantMap record{{"id", newId()}, {"date", date}, {"time", time}, {"title", title.trimmed()}};
    if (interval.contains("at") && interval.contains("endsAt")) {
        record.insert("at", interval.value("at"));
        record.insert("endsAt", interval.value("endsAt"));
    }
    if (!address.isEmpty())
        record.insert("link", address);
    if (!save(eventGroup, record))
        return false;
    Q_EMIT eventsChanged();
    return true;
}

bool Planner::addReminder(double at, const QString &title)
{
    const auto moment = QDateTime::fromMSecsSinceEpoch(qint64(at));
    if (title.trimmed().isEmpty() || moment <= QDateTime::currentDateTime() || moment > QDateTime::currentDateTime().addDays(400))
        return false;
    if (!save(eventGroup, {{"id", newId()}, {"date", moment.date().toString(Qt::ISODate)}, {"time", moment.toString("HH:mm")},
                           {"title", title.trimmed().left(300)}, {"kind", "reminder"}, {"at", moment.toMSecsSinceEpoch()}}))
        return false;
    Q_EMIT eventsChanged();
    return true;
}

bool Planner::removeEvent(const QString &id)
{
    if (!remove(eventGroup, id))
        return false;
    Q_EMIT eventsChanged();
    return true;
}

QVariantMap Planner::reviewLocalEvent(const QString &id)
{
    m_eventEdit = {};
    if (!validId(id)) return {};
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) return {};
    const auto before = m_settings.value(eventGroup + id).toMap();
    const auto draft = localEventDraft(before,id);
    if (!draft) return {};
    m_eventEdit = EventEdit{newId(),id,before,*draft};
    auto review = *draft;
    review.insert("token",m_eventEdit.token);
    return review;
}

QString Planner::updateLocalEvent(const QString &token, const QString &date, const QString &time,
                                  const QString &endTime, const QString &title, const QString &link)
{
    if (token.isEmpty() || token != m_eventEdit.token) return QStringLiteral("stale");
    m_settings.sync();
    const auto key = eventGroup + m_eventEdit.id;
    const auto before = m_settings.value(key).toMap();
    const auto reviewed = localEventDraft(before,m_eventEdit.id);
    if (m_settings.status() != QSettings::NoError || !sameStoredEventValue(before,m_eventEdit.expected)
        || !reviewed || *reviewed != m_eventEdit.draft) {
        m_eventEdit = {};
        return QStringLiteral("stale");
    }
    if (date.isEmpty() || !validDueDate(date) || !validEventClock(time)) return QStringLiteral("format");
    const auto name = renameTitle(title,maxTaskTitle);
    if (name.isEmpty()) return QStringLiteral("title");
    const auto address = webLink(link);
    if (address.isEmpty() && !link.trimmed().isEmpty()) return QStringLiteral("link");
    const bool timed = reviewed->value("timed").toBool();
    // An old floating/point event is never silently promoted to a duration;
    // a duration-bearing event must keep a valid same-day interval.
    if (timed == endTime.isEmpty()) return QStringLiteral("type");
    PlannerLocalTime::Interval interval;
    if (timed) {
        interval = PlannerLocalTime::sameDay(date,time,endTime,QTimeZone::LocalTime);
        if (!interval.error.isEmpty()) return interval.error;
    } else if (!PlannerLocalTime::exactWallTime(QDate::fromString(date,Qt::ISODate),
                  QTime::fromString(time,"HH:mm"),QTimeZone::LocalTime).isValid()) return QStringLiteral("zone");
    auto after = before;
    after.insert("title",name);
    if (address.isEmpty()) after.remove("link");
    else after.insert("link",address);
    if (date != reviewed->value("date").toString() || time != reviewed->value("time").toString()
        || endTime != reviewed->value("endTime").toString()) {
        after.insert("date",date);
        after.insert("time",time);
        if (timed) {
            after.insert("at",interval.at);
            after.insert("endsAt",interval.endsAt);
        }
    }
    // Commit consumes the one-use token, even on a write error. Preserve all
    // fields not explicitly edited, and retain the stable record UUID.
    m_eventEdit = {};
    if (after == before) return {};
    if (!save(eventGroup,after)) {
        m_settings.setValue(key,before);
        m_settings.sync();
        return QStringLiteral("write");
    }
    Q_EMIT eventsChanged();
    return {};
}

void Planner::cancelLocalEventEdit(const QString &token)
{
    if (token == m_eventEdit.token) m_eventEdit = {};
}

QVariantMap Planner::previewIcs(const QUrl &url)
{
    return previewLabeledIcs(url, {});
}

QVariantMap Planner::previewLabeledIcs(const QUrl &url, const QString &calendarLabel)
{
    m_importToken.clear();
    m_importPreview.clear();
    const auto label = normalizedCalendarLabel(calendarLabel);
    if (!label) return {{"error", "label"}};
    const auto parsed = PlannerIcs::readLocal(url);
    if (!parsed.error.isEmpty())
        return {{"error", parsed.error}};
    QSet<QString> existing;
    const auto current = records(eventGroup);
    for (const auto &entry : current) {
        const auto key = entry.toMap().value("icsKey").toString();
        if (!key.isEmpty()) existing.insert(key);
    }
    int duplicate = 0;
    QStringList titles;
    for (const auto &entry : parsed.events) {
        auto record = entry.toMap();
        if (existing.contains(record.value("icsKey").toString())) ++duplicate;
        else {
            if (!label->isEmpty()) record.insert("calendarLabel", *label);
            m_importPreview.append(record);
            if (titles.size() < 3) titles.append(record.value("title").toString());
        }
    }
    if (!m_importPreview.isEmpty()) {
        const auto labels = calendarLabels(current);
        if (!label->isEmpty() && !labels.contains(*label) && labels.size() >= maxCalendarLabels) {
            m_importPreview.clear();
            return {{"error", "labels"}};
        }
        m_importToken = newId();
    }
    QVariantMap result{{"token", m_importToken}, {"count", m_importPreview.size()},
                       {"skipped", parsed.skipped}, {"duplicates", duplicate}, {"titles", titles}};
    if (!label->isEmpty()) result.insert("calendarLabel", *label);
    return result;
}

int Planner::confirmIcs(const QString &token)
{
    if (token.isEmpty() || token != m_importToken) return -1;
    const auto preview = std::exchange(m_importPreview, {});
    m_importToken.clear();
    // Recheck against current settings in case an event was added since preview.
    QSet<QString> existing;
    const auto current = records(eventGroup);
    for (const auto &entry : current)
        existing.insert(entry.toMap().value("icsKey").toString());
    // The reviewed in-memory label is part of the same one-use import token.
    // Recheck group capacity as well as UID identity against current records.
    auto labels = calendarLabels(current);
    for (const auto &entry : preview) {
        const auto record = entry.toMap();
        if (existing.contains(record.value("icsKey").toString())) continue;
        const auto label = calendarLabelOf(record);
        if (!label.isEmpty() && !labels.contains(label)) {
            if (labels.size() >= maxCalendarLabels) return -1;
            labels.insert(label);
        }
    }
    QStringList saved;
    for (const auto &entry : preview) {
        auto record = entry.toMap();
        const auto key = record.value("icsKey").toString();
        if (existing.contains(key)) continue;
        existing.insert(key);
        const auto id = newId();
        record.insert("id", id);
        m_settings.setValue(eventGroup + id, record);
        saved.append(id);
    }
    m_settings.sync();
    if (m_settings.status() != QSettings::NoError) {
        // Retain no pending import in memory after a failed write.
        for (const auto &id : saved) m_settings.remove(eventGroup + id);
        m_settings.sync();
        return -1;
    }
    if (!saved.isEmpty()) Q_EMIT eventsChanged();
    return saved.size();
}

void Planner::cancelIcs(const QString &token)
{
    if (token != m_importToken) return;
    m_importToken.clear();
    m_importPreview.clear();
}

QString Planner::webLink(const QString &text)
{
    const auto typed = text.trimmed();
    if (typed.isEmpty() || typed.size() > 2000 || typed.contains(QRegularExpression(QStringLiteral("\\s"))))
        return {};
    const QUrl url(typed.contains(QStringLiteral("://")) ? typed : QStringLiteral("https://") + typed, QUrl::StrictMode);
    const bool web = url.scheme() == u"https" || url.scheme() == u"http";
    // A name in front of @ would hide which site the address really leads to.
    return url.isValid() && web && url.host().contains(u'.') && url.userInfo().isEmpty()
        ? QString::fromLatin1(url.toEncoded()) : QString();
}

bool Planner::joinEvent(const QString &id) const
{
    if (!validId(id))
        return false;
    const auto link = webLink(m_settings.value(eventGroup + id).toMap().value("link").toString());
    return !link.isEmpty() && QDesktopServices::openUrl(QUrl(link));
}

bool Planner::openInCalendar(const QString &id) const
{
    if (!validId(id))
        return false;
    const auto event = m_settings.value(eventGroup + id).toMap();
    if (event.isEmpty())
        return false;
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (cache.isEmpty())
        return false;
    QDir dir(cache + "/calendar");
    if (!dir.mkpath("."))
        return false;
    const QString path = dir.filePath(id + ".ics");
    QSaveFile file(path);
    QByteArray start;
    if (event.value("allDay").toBool())
        start = "DTSTART;VALUE=DATE:" + event.value("date").toString().remove(u'-').toLatin1();
    else if (event.contains("at"))
        start = "DTSTART:" + QDateTime::fromMSecsSinceEpoch(event.value("at").toLongLong(), QTimeZone::UTC)
            .toString("yyyyMMdd'T'HHmmss'Z'").toLatin1();
    else
        start = "DTSTART:" + event.value("date").toString().remove(u'-').toLatin1()
            + 'T' + event.value("time").toString().remove(u':').toLatin1() + "00";
    QByteArray end;
    if (event.value("allDay").toBool() && event.contains("endDate"))
        end = "DTEND;VALUE=DATE:" + event.value("endDate").toString().remove(u'-').toLatin1() + "\r\n";
    else if (event.contains("endsAt")) end = "DTEND:" + QDateTime::fromMSecsSinceEpoch(event.value("endsAt").toLongLong(), QTimeZone::UTC)
        .toString("yyyyMMdd'T'HHmmss'Z'").toLatin1() + "\r\n";
    const QByteArray data = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Prizma//Calendar//TR\r\n"
        "BEGIN:VEVENT\r\nUID:" + id.toLatin1() + "@prizma\r\nDTSTAMP:"
        + QDateTime::currentDateTimeUtc().toString("yyyyMMdd'T'HHmmss'Z'").toLatin1()
        + "\r\n" + start + "\r\n" + end + summaryLine(event.value("title").toString())
        + (event.contains("link") ? foldedLine("URL:" + event.value("link").toString().toLatin1()) : QByteArray())
        + "END:VEVENT\r\nEND:VCALENDAR\r\n";
    return file.open(QIODevice::WriteOnly) && file.write(data) == data.size() && file.commit()
        && QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}
