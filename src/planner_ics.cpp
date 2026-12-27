#include "planner_ics.h"
#include "planner.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QMap>
#include <QSet>
#include <QStringConverter>
#include <QTimeZone>
#include <optional>

namespace PlannerIcs {
namespace {
constexpr qsizetype maxBytes = 1024 * 1024;
constexpr qsizetype maxLines = 20000;
constexpr qsizetype maxLine = 8192;
constexpr int maxEvents = 500;
constexpr int maxDepth = 12;

struct Property {
    QString name, value;
    QMap<QString, QString> params;
};
std::optional<Property> contentLine(const QString &line)
{
    // Parameter values may be quoted and contain ':' or ';'.
    qsizetype colon = -1;
    bool quoted = false;
    for (qsizetype i = 0; i < line.size(); ++i) {
        const auto c = line.at(i);
        if (c == '"') quoted = !quoted;
        else if (c == ':' && !quoted) { colon = i; break; }
    }
    if (colon <= 0) return std::nullopt;
    const auto header = line.left(colon);
    QStringList fields;
    qsizetype start = 0;
    quoted = false;
    for (qsizetype i = 0; i < header.size(); ++i) {
        if (header.at(i) == '"') quoted = !quoted;
        else if (header.at(i) == ';' && !quoted) {
            fields.append(header.mid(start, i - start));
            start = i + 1;
        }
    }
    fields.append(header.mid(start));
    Property property{fields.takeFirst().toUpper(), line.mid(colon + 1), {}};
    if (property.name.isEmpty() || quoted) return std::nullopt;
    for (const auto &field : fields) {
        const auto equal = field.indexOf('=');
        if (equal <= 0) return std::nullopt;
        const auto key = field.left(equal).toUpper();
        auto value = field.mid(equal + 1);
        if (value.startsWith('"') && value.endsWith('"')) value = value.mid(1, value.size() - 2);
        if (property.params.contains(key)) return std::nullopt;
        property.params.insert(key, value);
    }
    return property;
}

QString decodeTitle(const QString &raw)
{
    QString text;
    for (qsizetype i = 0; i < raw.size(); ++i) {
        const auto c = raw.at(i);
        if (c == '\\' && i + 1 < raw.size()) {
            const auto next = raw.at(++i);
            if (next == 'n' || next == 'N') text.append(' ');
            else if (next == '\\' || next == ',' || next == ';') text.append(next);
            else return {};
        } else {
            if (c.category() == QChar::Other_Control || c.category() == QChar::Other_Format) return {};
            text.append(c);
        }
    }
    text = text.simplified();
    return text.size() <= 300 ? text : QString();
}

struct Start {
    QDate date;
    QDateTime instant;
    bool allDay = false;
};
std::optional<Start> startOf(const Property &property)
{
    const auto raw = property.value;
    const auto type = property.params.value("VALUE").toUpper();
    const auto zone = property.params.value("TZID");
    if (property.params.contains("TZID") && zone.isEmpty()) return std::nullopt;
    if (type == "DATE") {
        const auto date = QDate::fromString(raw, "yyyyMMdd");
        if (raw.size() != 8 || !date.isValid() || date.toString("yyyyMMdd") != raw || !zone.isEmpty())
            return std::nullopt;
        return Start{date, {}, true};
    }
    if (!type.isEmpty() && type != "DATE-TIME") return std::nullopt;
    const bool utc = raw.endsWith('Z');
    if (raw.size() != (utc ? 16 : 15) || raw.at(8) != 'T' || (utc && !zone.isEmpty()))
        return std::nullopt;
    const auto date = QDate::fromString(raw.left(8), "yyyyMMdd");
    const auto time = QTime::fromString(raw.mid(9, 6), "HHmmss");
    if (!date.isValid() || !time.isValid() || date.toString("yyyyMMdd") != raw.left(8)
        || time.toString("HHmmss") != raw.mid(9, 6)) return std::nullopt;
    const QTimeZone tz = utc ? QTimeZone(QTimeZone::UTC) : zone.isEmpty() ? QTimeZone::systemTimeZone() : QTimeZone(zone.toUtf8());
    if (!tz.isValid()) return std::nullopt;
    // Do not guess what a repeated or nonexistent wall-clock time means at a DST transition.
    const QDateTime instant(date, time, tz, QDateTime::TransitionResolution::Reject);
    if (!instant.isValid()) return std::nullopt;
    return Start{date, instant, false};
}

std::optional<QVariantMap> eventRecord(const QMap<QString, Property> &fields)
{
    const auto uid = fields.value("UID").value.trimmed();
    const auto title = decodeTitle(fields.value("SUMMARY").value);
    const auto start = startOf(fields.value("DTSTART"));
    if (uid.isEmpty() || uid.size() > 1024 || title.isEmpty() || !start) return std::nullopt;
    if (fields.value("STATUS").value.toUpper() == "CANCELLED") return std::nullopt;
    for (const auto &key : {"RRULE", "RDATE", "EXRULE", "EXDATE", "RECURRENCE-ID", "DURATION"})
        if (fields.contains(key)) return std::nullopt;

    std::optional<Start> end;
    if (fields.contains("DTEND")) {
        end = startOf(fields.value("DTEND"));
        if (!end || end->allDay != start->allDay) return std::nullopt;
        if (start->allDay ? end->date <= start->date : end->instant <= start->instant)
            return std::nullopt;
    }

    const auto id = QString::fromLatin1(QCryptographicHash::hash(uid.toUtf8(), QCryptographicHash::Sha256).toHex());
    const auto local = start->instant.toLocalTime();
    QVariantMap record{{"icsKey", id}, {"title", title},
        {"date", (start->allDay ? start->date : local.date()).toString(Qt::ISODate)},
        {"time", start->allDay ? QString() : local.time().toString("HH:mm")}, {"allDay", start->allDay}};
    if (!start->allDay) record.insert("at", start->instant.toMSecsSinceEpoch());
    if (end && !end->allDay) record.insert("endsAt", end->instant.toMSecsSinceEpoch());
    if (end && end->allDay) record.insert("endDate", end->date.toString(Qt::ISODate));
    // Links are passed through the ordinary explicit-click meeting link gate.
    const auto url = fields.value("URL").value;
    if (url.startsWith("https://", Qt::CaseInsensitive) || url.startsWith("http://", Qt::CaseInsensitive)) {
        const auto link = Planner::webLink(url);
        if (!link.isEmpty()) record.insert("link", link);
    }
    return record;
}
// Bounded one-time materialization, never ongoing recurrence evaluation.
std::optional<QVariantList> expand(const QMap<QString, Property> &fields, const QList<Property> &exdates)
{
    if (!fields.contains("RRULE")) {
        if (!exdates.isEmpty()) return std::nullopt;
        if (const auto record = eventRecord(fields)) return QVariantList{*record};
        return std::nullopt;
    }
    for (const auto &key : {"RDATE", "EXRULE", "RECURRENCE-ID", "DURATION"})
        if (fields.contains(key)) return std::nullopt;
    auto base = fields;
    base.remove("RRULE");
    const auto original = eventRecord(base);
    const auto start = startOf(fields.value("DTSTART"));
    if (!original || !start) return std::nullopt;
    const auto rule = fields.value("RRULE");
    if (!rule.params.isEmpty()) return std::nullopt;
    QMap<QString, QString> parts;
    for (const auto &part : rule.value.toUpper().split(';')) {
        const auto eq = part.indexOf('=');
        const auto key = part.left(eq);
        if (eq <= 0 || eq == part.size()-1 || parts.contains(key)
            || !QSet<QString>{"FREQ", "INTERVAL", "COUNT", "UNTIL", "BYDAY", "WKST"}.contains(key)) return std::nullopt;
        parts.insert(key, part.mid(eq+1));
    }
    const bool weekly = parts.value("FREQ") == "WEEKLY";
    if (!weekly && parts.value("FREQ") != "DAILY") return std::nullopt;
    if (parts.contains("COUNT") == parts.contains("UNTIL") || (!weekly && parts.contains("BYDAY"))
        || parts.value("WKST", "MO") != "MO") return std::nullopt;
    const auto integer = [](const QString &text, int max) {
        for (const auto c : text) if (c < '0' || c > '9') return 0;
        bool ok = false;
        const auto n = text.toInt(&ok);
        return ok && n > 0 && n <= max ? n : 0;
    };
    const int interval = integer(parts.value("INTERVAL", "1"), 366);
    const int count = parts.contains("COUNT") ? integer(parts.value("COUNT"), maxEvents) : 0;
    if (!interval || (parts.contains("COUNT") && !count)) return std::nullopt;
    std::optional<Start> until;
    if (parts.contains("UNTIL")) {
        auto boundary = fields.value("DTSTART");
        boundary.value = parts.value("UNTIL");
        // Zoned DTSTART requires UTC UNTIL. Floating DTSTART requires floating UNTIL.
        const bool zoned = boundary.params.contains("TZID") || fields.value("DTSTART").value.endsWith('Z');
        if (!start->allDay && zoned != boundary.value.endsWith('Z')) return std::nullopt;
        if (zoned) boundary.params.remove("TZID");
        until = startOf(boundary);
        if (!until || (start->allDay ? until->date < start->date : until->instant < start->instant)) return std::nullopt;
    }
    const QStringList weekdays{"MO", "TU", "WE", "TH", "FR", "SA", "SU"};
    QSet<int> days{start->date.dayOfWeek()};
    if (weekly && parts.contains("BYDAY")) {
        days.clear();
        for (const auto &day : parts.value("BYDAY").split(',')) {
            const int value = weekdays.indexOf(day) + 1;
            if (!value || days.contains(value)) return std::nullopt;
            days.insert(value);
        }
        if (!days.contains(start->date.dayOfWeek())) return std::nullopt;
    }
    QSet<QString> excluded;
    const auto occurrenceKey = [](const Start &occurrence) {
        return occurrence.allDay ? occurrence.date.toString(Qt::ISODate) : QString::number(occurrence.instant.toMSecsSinceEpoch());
    };
    for (const auto &property : exdates) {
        for (const auto &value : property.value.split(',')) {
            auto exclusion = property;
            exclusion.value = value;
            const auto date = startOf(exclusion);
            if (!date || date->allDay != start->allDay || excluded.size() >= maxEvents) return std::nullopt;
            excluded.insert(occurrenceKey(*date));
        }
    }
    QVariantList expanded;
    int generated = 0;
    constexpr int scanLimit = 5*366;
    const auto startField = base.value("DTSTART");
    const int offset = start->date.dayOfWeek() - 1;
    const auto duration = original->value("endsAt").toLongLong() - original->value("at").toLongLong();
    const auto daySpan = start->allDay && original->contains("endDate")
        ? start->date.daysTo(QDate::fromString(original->value("endDate").toString(), Qt::ISODate)) : 0;
    for (int delta = 0; delta <= scanLimit; ++delta) {
        const auto date = start->date.addDays(delta);
        if (!date.isValid()) return std::nullopt;
        if (until && date > until->date.addDays(start->allDay ? 0 : 1)) return expanded;
        if (weekly ? (((delta + offset) / 7) % interval != 0 || !days.contains(date.dayOfWeek())) : delta % interval != 0) continue;
        auto occurrenceField = startField;
        occurrenceField.value = date.toString("yyyyMMdd") + startField.value.mid(8);
        const auto occurrence = startOf(occurrenceField);
        // Reject the whole series rather than silently guess at ambiguous DST times.
        if (!occurrence) return std::nullopt;
        if (until && (start->allDay ? date > until->date : occurrence->instant > until->instant)) return expanded;
        if (++generated > maxEvents) return std::nullopt;
        if (!excluded.contains(occurrenceKey(*occurrence))) {
            auto record = *original;
            const auto local = occurrence->instant.toLocalTime();
            record["date"] = (start->allDay ? date : local.date()).toString(Qt::ISODate);
            if (!start->allDay) {
                record["time"] = local.time().toString("HH:mm");
                record["at"] = occurrence->instant.toMSecsSinceEpoch();
                if (record.contains("endsAt")) record["endsAt"] = occurrence->instant.toMSecsSinceEpoch() + duration;
            } else if (daySpan) record["endDate"] = date.addDays(daySpan).toString(Qt::ISODate);
            const auto raw = fields.value("UID").value.trimmed().toUtf8() + '\0' + occurrenceKey(*occurrence).toUtf8();
            record["icsKey"] = QString::fromLatin1(QCryptographicHash::hash(raw, QCryptographicHash::Sha256).toHex());
            expanded.append(record);
        }
        if (count && generated == count) return expanded;
    }
    return std::nullopt; // Series extends beyond the scan limit; no partial import.
}

}

Result parse(const QByteArray &bytes)
{
    if (bytes.isEmpty() || bytes.size() > maxBytes) return {{}, 0, "size"};
    auto normalized = bytes;
    normalized.replace("\r\n", "\n");
    if (normalized.contains('\r') || normalized.contains('\0')) return {{}, 0, "format"};
    const auto physical = normalized.split('\n');
    if (physical.size() > maxLines) return {{}, 0, "size"};
    QList<QByteArray> lines;
    for (const auto &line : physical) {
        // Unfold before decoding: a producer may fold between bytes of a UTF-8 codepoint.
        if (line.startsWith(' ') || line.startsWith('\t')) {
            if (lines.isEmpty()) return {{}, 0, "format"};
            lines.last().append(line.mid(1));
        } else lines.append(line);
        if (lines.last().size() > maxLine) return {{}, 0, "size"};
    }
    QStringList components;
    QMap<QString, Property> fields;
    QSet<QString> seen;
    Result result;
    struct Pending { QMap<QString, Property> fields; QList<Property> exclusions; bool invalid; };
    QList<Pending> pending;
    QList<Property> exclusions;
    QSet<QString> overridden;
    bool rootStarted = false, rootEnded = false, version = false, cancelled = false, eventInvalid = false;
    int eventCount = 0;
    for (const auto &line : lines) {
        if (line.isEmpty()) continue;
        QStringDecoder decoder(QStringDecoder::Utf8, QStringConverter::Flag::Stateless);
        const auto text = decoder.decode(line);
        if (decoder.hasError()) return {{}, 0, "format"};
        const auto property = contentLine(text);
        if (!property || rootEnded) return {{}, 0, "format"};
        const auto &p = *property;
        if (p.name == "BEGIN") {
            const auto component = p.value.toUpper();
            if (components.isEmpty()) {
                if (rootStarted || component != "VCALENDAR") return {{}, 0, "format"};
                rootStarted = true;
            } else if (component == "VCALENDAR") return {{}, 0, "format"};
            if (component == "VEVENT") {
                if (components != QStringList{"VCALENDAR"}) return {{}, 0, "format"};
                if (++eventCount > maxEvents) return {{}, 0, "size"};
                fields.clear();
                exclusions.clear();
                eventInvalid = false;
            }
            components.append(component);
            if (components.size() > maxDepth) return {{}, 0, "size"};
        } else if (p.name == "END") {
            if (components.isEmpty() || components.last() != p.value.toUpper()) return {{}, 0, "format"};
            if (components.last() == "VEVENT") {
                if (fields.contains("RECURRENCE-ID")) overridden.insert(fields.value("UID").value.trimmed());
                pending.append({fields, exclusions, eventInvalid});
            }
            components.removeLast();
            if (components.isEmpty()) rootEnded = true;
        } else if (components == QStringList{"VCALENDAR"}) {
            if (p.name == "VERSION") version = p.value == "2.0";
            if (p.name == "METHOD" && p.value.toUpper() == "CANCEL") cancelled = true;
        } else if (components == QStringList{"VCALENDAR", "VEVENT"}) {
            static const QSet<QString> supported{"UID", "SUMMARY", "DTSTART", "DTEND", "URL", "STATUS",
                "RRULE", "RDATE", "EXRULE", "EXDATE", "RECURRENCE-ID", "DURATION"};
            if (supported.contains(p.name)) {
                if (p.name == "EXDATE") exclusions.append(p);
                else if (fields.contains(p.name)) eventInvalid = true;
                else fields.insert(p.name, p);
            }
        } else if (components.isEmpty()) return {{}, 0, "format"};
        // VALARM, attendees, attachments, description and timezone definitions
        // never become executable actions or stored private metadata.
    }
    if (!rootStarted || !rootEnded || !components.isEmpty() || !version || cancelled)
        return {{}, 0, "format"};
    for (const auto &entry : pending) {
        if (entry.invalid || overridden.contains(entry.fields.value("UID").value.trimmed())) { ++result.skipped; continue; }
        const auto records = expand(entry.fields, entry.exclusions);
        if (!records || records->isEmpty()) { ++result.skipped; continue; }
        // Whole import is rejected if the total materialized event cap is exceeded.
        for (const auto &record : *records) {
            const auto key = record.toMap().value("icsKey").toString();
            if (seen.contains(key)) { ++result.skipped; continue; }
            if (result.events.size() >= maxEvents) return {{}, 0, "size"};
            seen.insert(key);
            result.events.append(record);
        }
    }
    return result;
}

Result readLocal(const QUrl &url)
{
    if (!url.isLocalFile() || !url.host().isEmpty()) return {{}, 0, "file"};
    const auto path = url.toLocalFile();
    const QFileInfo info(path);
    if (!info.isAbsolute() || path.startsWith("//") || path.startsWith("\\\\")
        || !info.isFile() || info.isSymLink() || !info.isReadable()
        || info.suffix().compare("ics", Qt::CaseInsensitive) != 0) return {{}, 0, "file"};
    if (info.size() > maxBytes) return {{}, 0, "size"};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {{}, 0, "file"};
    return parse(file.read(maxBytes + 1));
}
}
