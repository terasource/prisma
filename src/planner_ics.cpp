#include "planner_ics.h"
#include "planner.h"
#include "planner_local_time.h"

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
struct PendingEvent {
    QMap<QString, Property> fields;
    QList<Property> exclusions;
    bool invalid = false;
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
    const QTimeZone tz = utc ? QTimeZone(QTimeZone::UTC) : zone.isEmpty() ? QTimeZone(QTimeZone::LocalTime) : QTimeZone(zone.toUtf8());
    // Do not guess what a repeated or nonexistent wall-clock time means at a DST transition.
    const auto instant = PlannerLocalTime::exactWallTime(date, time, tz);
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
QString occurrenceKey(const Start &occurrence)
{
    return occurrence.allDay ? occurrence.date.toString(Qt::ISODate)
                             : QString::number(occurrence.instant.toMSecsSinceEpoch());
}

QString recurrenceHash(const QString &uid, const QString &key)
{
    return QString::fromLatin1(QCryptographicHash::hash(uid.toUtf8() + '\0' + key.toUtf8(),
                                                        QCryptographicHash::Sha256).toHex());
}

struct Exception {
    bool cancelled = false;
    QVariantMap replacement;
};

bool sameReferenceForm(const Property &master, const Property &reference)
{
    // RFC 5545 3.8.4.4 requires the original value/type of DTSTART (not
    // the moved start) and the same local-vs-UTC form. Our bounded subset
    // additionally requires the same explicit TZID, never a guessed zone.
    for (auto it = reference.params.cbegin(); it != reference.params.cend(); ++it)
        if (it.key() != "VALUE" && it.key() != "TZID") return false; // including RANGE
    return master.params.value("TZID") == reference.params.value("TZID")
        && master.value.endsWith('Z') == reference.value.endsWith('Z');
}

std::optional<QMap<QString, Exception>> exceptionsFor(const QMap<QString, Property> &master,
    const Start &masterStart, const QList<PendingEvent> &detached)
{
    QMap<QString, Exception> result;
    const auto uid = master.value("UID").value.trimmed();
    const auto masterField = master.value("DTSTART");
    for (const auto &entry : detached) {
        const auto &fields = entry.fields;
        if (entry.invalid || !entry.exclusions.isEmpty() || fields.value("UID").value.trimmed() != uid
            || !fields.contains("RECURRENCE-ID")) return std::nullopt;
        // No new recurring set inside a detached instance, no durations we
        // cannot interpret, and no range/group scheduling action.
        for (const auto &key : {"RRULE", "RDATE", "EXRULE", "DURATION"})
            if (fields.contains(key)) return std::nullopt;
        const auto reference = fields.value("RECURRENCE-ID");
        const auto original = startOf(reference);
        if (!original || original->allDay != masterStart.allDay || !sameReferenceForm(masterField, reference))
            return std::nullopt;
        const auto key = occurrenceKey(*original);
        if (result.contains(key)) return std::nullopt; // no version/SEQUENCE guessing

        const auto status = fields.value("STATUS").value.toUpper();
        if (status == "CANCELLED") {
            // The exact occurrence reference alone establishes cancellation.
            // No replacement title, date, URL or other metadata is imported.
            result.insert(key, Exception{true, {}});
            continue;
        }
        if (fields.contains("STATUS") && status != "CONFIRMED" && status != "TENTATIVE")
            return std::nullopt;

        // A replacement is a complete detached event: require its explicit
        // title/start and, when the master has an end, its own explicit end.
        // We never infer inherited fields or change date-vs-time semantics.
        auto replacement = fields;
        replacement.remove("RECURRENCE-ID");
        const auto changedStart = startOf(replacement.value("DTSTART"));
        if (!changedStart || changedStart->allDay != masterStart.allDay
            || (master.contains("DTEND") && !replacement.contains("DTEND"))) return std::nullopt;
        auto record = eventRecord(replacement);
        if (!record) return std::nullopt;
        record->insert("icsKey", recurrenceHash(uid, key));
        result.insert(key, Exception{false, *record});
    }
    return result;
}

// Bounded one-time materialization, never ongoing recurrence evaluation.
std::optional<QVariantList> expand(const QMap<QString, Property> &fields, const QList<Property> &exdates,
    const QList<PendingEvent> &detached = {})
{
    if (!fields.contains("RRULE")) {
        if (!exdates.isEmpty() || !detached.isEmpty()) return std::nullopt;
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
    const auto exceptions = exceptionsFor(base, *start, detached);
    if (!exceptions) return std::nullopt;
    QSet<QString> unmatched;
    for (auto it = exceptions->cbegin(); it != exceptions->cend(); ++it)
        unmatched.insert(it.key());
    const auto uid = fields.value("UID").value.trimmed();
    const auto rule = fields.value("RRULE");
    if (!rule.params.isEmpty()) return std::nullopt;
    QMap<QString, QString> parts;
    for (const auto &part : rule.value.toUpper().split(';')) {
        const auto eq = part.indexOf('=');
        const auto key = part.left(eq);
        if (eq <= 0 || eq == part.size()-1 || parts.contains(key)
            || !QSet<QString>{"FREQ", "INTERVAL", "COUNT", "UNTIL", "BYDAY", "BYMONTHDAY", "BYMONTH", "WKST"}.contains(key)) return std::nullopt;
        parts.insert(key, part.mid(eq+1));
    }
    const bool weekly = parts.value("FREQ") == "WEEKLY";
    const bool monthly = parts.value("FREQ") == "MONTHLY";
    const bool yearly = parts.value("FREQ") == "YEARLY";
    if (!weekly && !monthly && !yearly && parts.value("FREQ") != "DAILY") return std::nullopt;
    if (parts.contains("COUNT") == parts.contains("UNTIL") || (!weekly && parts.contains("BYDAY"))
        || (!yearly && parts.contains("BYMONTH"))
        || (!monthly && !(yearly && parts.contains("BYMONTH")) && parts.contains("BYMONTHDAY"))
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
    const int monthDay = start->date.day();
    const int yearMonth = start->date.month();
    // Support only single positive matching date selectors. An unsynchronized
    // DTSTART has undefined recurrence semantics (RFC 5545). A YEARLY
    // BYMONTHDAY without BYMONTH expands across months, not just DTSTART's
    // month; reject that form above rather than guess a monthly selection.
    if (parts.contains("BYMONTH") && integer(parts.value("BYMONTH"), 12) != yearMonth)
        return std::nullopt;
    if (parts.contains("BYMONTHDAY") && integer(parts.value("BYMONTHDAY"), 31) != monthDay)
        return std::nullopt;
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
    // Do not return any partial recurrence if an exception points outside the
    // generated finite set or there is an unresolved conflict.
    const auto finish = [&]() -> std::optional<QVariantList> {
        return unmatched.isEmpty() ? std::optional<QVariantList>(expanded) : std::nullopt;
    };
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
        if (until && date > until->date.addDays(start->allDay ? 0 : 1)) return finish();
        if (yearly) {
            const int elapsedYears = date.year() - start->date.year();
            // Like monthly recurrence, walk real civil dates: a leap-day
            // anniversary exists only in leap years, and absent dates do
            // not consume COUNT. INTERVAL remains anchored to DTSTART.
            if (elapsedYears % interval != 0 || date.month() != yearMonth || date.day() != monthDay) continue;
        } else if (monthly) {
            const int elapsedMonths = (date.year() - start->date.year()) * 12 + date.month() - start->date.month();
            // Walking actual calendar dates (not QDate::addMonths, which can
            // clamp invalid days) skips absent month-days before COUNT.
            if (elapsedMonths % interval != 0 || date.day() != monthDay) continue;
        } else if (weekly) {
            if (((delta + offset) / 7) % interval != 0 || !days.contains(date.dayOfWeek())) continue;
        } else if (delta % interval != 0) continue;
        auto occurrenceField = startField;
        occurrenceField.value = date.toString("yyyyMMdd") + startField.value.mid(8);
        const auto occurrence = startOf(occurrenceField);
        // Reject the whole series rather than silently guess at ambiguous DST times.
        if (!occurrence) return std::nullopt;
        if (until && (start->allDay ? date > until->date : occurrence->instant > until->instant)) return finish();
        if (++generated > maxEvents) return std::nullopt;
        const auto key = occurrenceKey(*occurrence);
        const auto exception = exceptions->constFind(key);
        if (exception != exceptions->cend()) {
            unmatched.remove(key);
            if (!exception->cancelled) {
                // EXDATE excludes an original occurrence. Do not choose a
                // conflicting replacement over an explicit exclusion.
                if (excluded.contains(key)) return std::nullopt;
                expanded.append(exception->replacement);
            }
        } else if (!excluded.contains(key)) {
            auto record = *original;
            const auto local = occurrence->instant.toLocalTime();
            record["date"] = (start->allDay ? date : local.date()).toString(Qt::ISODate);
            if (!start->allDay) {
                record["time"] = local.time().toString("HH:mm");
                record["at"] = occurrence->instant.toMSecsSinceEpoch();
                if (record.contains("endsAt")) record["endsAt"] = occurrence->instant.toMSecsSinceEpoch() + duration;
            } else if (daySpan) record["endDate"] = date.addDays(daySpan).toString(Qt::ISODate);
            record["icsKey"] = recurrenceHash(uid, key);
            expanded.append(record);
        }
        if (count && generated == count) return finish();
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
    QList<PendingEvent> pending;
    QList<Property> exclusions;
    QSet<QString> withExceptions;
    bool rootStarted = false, rootEnded = false, version = false, cancelled = false, eventInvalid = false, ambiguousUid = false;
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
                if (fields.contains("RECURRENCE-ID")) {
                    const auto uid = fields.value("UID").value.trimmed();
                    // A missing/invalid detached UID cannot be matched to any
                    // specific master. Fail the file, not an arbitrary subset.
                    if (uid.isEmpty() || uid.size() > 1024) return {{}, 0, "format"};
                    withExceptions.insert(uid);
                }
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
                else if (fields.contains(p.name)) {
                    eventInvalid = true;
                    if (p.name == "UID" && fields.value("UID").value.trimmed() != p.value.trimmed())
                        ambiguousUid = true;
                } else fields.insert(p.name, p);
            }
        } else if (components.isEmpty()) return {{}, 0, "format"};
        // VALARM, attendees, attachments, description and timezone definitions
        // never become executable actions or stored private metadata.
    }
    if (!rootStarted || !rootEnded || !components.isEmpty() || !version || cancelled
        || (ambiguousUid && !withExceptions.isEmpty()))
        return {{}, 0, "format"};
    // Group detached events before expansion so file order is irrelevant.
    // Only UID groups that actually contain an exception use this stricter
    // path; ordinary duplicate snapshot handling remains unchanged.
    QMap<QString, QList<PendingEvent>> groups;
    for (const auto &entry : pending) {
        const auto uid = entry.fields.value("UID").value.trimmed();
        if (withExceptions.contains(uid)) groups[uid].append(entry);
    }
    QSet<QString> handled;
    for (const auto &entry : pending) {
        const auto uid = entry.fields.value("UID").value.trimmed();
        std::optional<QVariantList> records;
        int groupSize = 1;
        if (withExceptions.contains(uid)) {
            if (handled.contains(uid)) continue;
            handled.insert(uid);
            const auto &group = groups[uid];
            groupSize = group.size();
            QList<PendingEvent> masters, exceptions;
            for (const auto &part : group) {
                if (part.fields.contains("RECURRENCE-ID")) exceptions.append(part);
                else masters.append(part);
            }
            if (masters.size() == 1 && !masters.first().invalid)
                records = expand(masters.first().fields, masters.first().exclusions, exceptions);
        } else if (!entry.invalid) {
            records = expand(entry.fields, entry.exclusions);
        }
        // Invalid/orphan/ambiguous exceptions discard the entire affected UID,
        // including the master, instead of resurrecting canceled instances.
        if (!records) { result.skipped += groupSize; continue; }
        // Valid exclusions/cancellations may intentionally yield no events.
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
