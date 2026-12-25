#include "planner.h"

#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>
#include <algorithm>

namespace {
const QString taskGroup = QStringLiteral("planner/tasks/");
const QString eventGroup = QStringLiteral("planner/events/");

QString newId()
{
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}

bool validId(const QString &id)
{
    return !QUuid(id).isNull() && QUuid(id).toString(QUuid::WithoutBraces) == id;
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
    std::stable_sort(result.begin(), result.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("created").toLongLong() < b.toMap().value("created").toLongLong();
    });
    return result;
}

QVariantList Planner::events() const
{
    auto result = records(eventGroup);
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

bool Planner::addProjectTask(const QString &title, const QString &projectPath)
{
    if (projectPath.isEmpty() || !QDir::isAbsolutePath(projectPath))
        return false;
    return saveTask(title, QDir::cleanPath(projectPath));
}

bool Planner::saveTask(const QString &title, const QString &projectPath)
{
    const auto name = title.trimmed();
    if (name.isEmpty())
        return false;
    QVariantMap record{{"id", newId()}, {"title", name}, {"completed", false},
                       {"created", QDateTime::currentMSecsSinceEpoch()}};
    if (!projectPath.isEmpty())
        record.insert("projectPath", projectPath);
    if (!save(taskGroup, record))
        return false;
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::setCompleted(const QString &id, bool completed)
{
    if (!validId(id))
        return false;
    auto record = m_settings.value(taskGroup + id).toMap();
    if (record.isEmpty())
        return false;
    record.insert("completed", completed);
    if (!save(taskGroup, record))
        return false;
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::removeTask(const QString &id)
{
    if (!remove(taskGroup, id))
        return false;
    Q_EMIT tasksChanged();
    return true;
}

bool Planner::addEvent(const QString &date, const QString &time, const QString &title, const QString &link)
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
    const QByteArray start = event.value("date").toString().remove(u'-').toLatin1()
        + 'T' + event.value("time").toString().remove(u':').toLatin1() + "00";
    const QByteArray data = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Prizma//Calendar//TR\r\n"
        "BEGIN:VEVENT\r\nUID:" + id.toLatin1() + "@prizma\r\nDTSTAMP:"
        + QDateTime::currentDateTimeUtc().toString("yyyyMMdd'T'HHmmss'Z'").toLatin1()
        + "\r\nDTSTART:" + start + "\r\n" + summaryLine(event.value("title").toString())
        + (event.contains("link") ? foldedLine("URL:" + event.value("link").toString().toLatin1()) : QByteArray())
        + "END:VEVENT\r\nEND:VCALENDAR\r\n";
    return file.open(QIODevice::WriteOnly) && file.write(data) == data.size() && file.commit()
        && QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}
