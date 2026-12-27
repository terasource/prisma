#include "notes.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QUuid>
#include <QSet>
#include <optional>
#include <algorithm>

namespace {
constexpr int longest = 20000;
constexpr int most = 1000;
constexpr int maxTags = 8;
constexpr int tagLength = 24;

QString foldedTag(QString text)
{
    text = text.toLower().replace(QChar(0x0131), u'i').normalized(QString::NormalizationForm_D);
    text.removeIf([](QChar ch) { return ch.unicode() >= 0x0300 && ch.unicode() <= 0x036f; });
    return text;
}

std::optional<QVariantList> normalizedTags(const QVariantList &input)
{
    if (input.size() > maxTags)
        return std::nullopt;
    QVariantList tags;
    QSet<QString> seen;
    for (const auto &value : input) {
        if (value.metaType().id() != QMetaType::QString)
            return std::nullopt;
        const auto raw = value.toString();
        if (std::any_of(raw.cbegin(), raw.cend(), [](QChar ch) {
                return ch.category() == QChar::Other_Control || ch.category() == QChar::Other_Format;
            }))
            return std::nullopt;
        const auto tag = raw.simplified();
        if (tag.isEmpty() || tag.size() > tagLength || tag.contains(u','))
            return std::nullopt;
        const auto key = foldedTag(tag);
        if (key.isEmpty())
            return std::nullopt;
        if (!seen.contains(key)) {
            seen.insert(key);
            tags.append(tag);
        }
    }
    return tags;
}
}

Notes::Notes(const QString &file, QObject *parent) : QObject(parent), m_file(file)
{
    QFile stored(file);
    if (file.isEmpty() || !stored.open(QIODevice::ReadOnly))
        return;
    const auto document = QJsonDocument::fromJson(stored.readAll());
    if (!document.isArray()) {
        // Never write over notes that could not be read.
        stored.close();
        QFile::rename(file, file + QStringLiteral(".broken-") + QString::number(QDateTime::currentSecsSinceEpoch()));
        return;
    }
    for (const auto &value : document.array()) {
        const auto note = value.toObject().toVariantMap();
        if (!note.value("id").toString().isEmpty() && !note.value("text").toString().isEmpty())
            m_entries.append(note);
    }
}

bool Notes::store(QVariantList next)
{
    std::stable_sort(next.begin(), next.end(), [](const QVariant &a, const QVariant &b) {
        const auto left = a.toMap(), right = b.toMap();
        if (left.value("pinned").toBool() != right.value("pinned").toBool())
            return left.value("pinned").toBool();
        return left.value("updated").toLongLong() > right.value("updated").toLongLong();
    });
    if (!m_file.isEmpty()) {
        QDir().mkpath(QFileInfo(m_file).path());
        QSaveFile file(m_file);
        if (!file.open(QIODevice::WriteOnly))
            return false;
        file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
        const auto encoded = QJsonDocument(QJsonArray::fromVariantList(next)).toJson();
        if (file.write(encoded) != encoded.size()) {
            file.cancelWriting();
            return false;
        }
        if (!file.commit())
            return false;
    }
    m_entries = next;
    Q_EMIT changed();
    return true;
}

bool Notes::add(const QString &text)
{
    return addTagged(text, {});
}

bool Notes::addTagged(const QString &text, const QVariantList &input)
{
    const auto kept = text.trimmed().left(longest);
    const auto tags = normalizedTags(input);
    if (kept.isEmpty() || !tags || m_entries.size() >= most)
        return false;
    auto next = m_entries;
    QVariantMap note{{"id", QUuid::createUuid().toString(QUuid::WithoutBraces)}, {"text", kept}, {"pinned", false},
                     {"updated", QDateTime::currentMSecsSinceEpoch()}};
    if (!tags->isEmpty())
        note.insert("tags", *tags);
    next.prepend(note);
    return store(next);
}

bool Notes::edit(const QString &id, const QString &text)
{
    const auto kept = text.trimmed().left(longest);
    if (kept.isEmpty())
        return remove(id);
    auto next = m_entries;
    for (auto &value : next) {
        auto note = value.toMap();
        if (note.value("id") != id)
            continue;
        if (note.value("text") == kept)
            return true;
        note["text"] = kept;
        note["updated"] = QDateTime::currentMSecsSinceEpoch();
        value = note;
        return store(next);
    }
    return false;
}

bool Notes::editTagged(const QString &id, const QString &text, const QVariantList &input)
{
    const auto kept = text.trimmed().left(longest);
    const auto tags = normalizedTags(input);
    if (kept.isEmpty() || !tags)
        return false;
    auto next = m_entries;
    for (auto &value : next) {
        auto note = value.toMap();
        if (note.value("id") != id)
            continue;
        if (note.value("text") == kept && note.value("tags").toList() == *tags)
            return true;
        note["text"] = kept;
        note["updated"] = QDateTime::currentMSecsSinceEpoch();
        if (tags->isEmpty())
            note.remove("tags");
        else
            note.insert("tags", *tags);
        value = note;
        return store(next);
    }
    return false;
}

bool Notes::pin(const QString &id, bool pinned)
{
    auto next = m_entries;
    for (auto &value : next) {
        auto note = value.toMap();
        if (note.value("id") == id) {
            note["pinned"] = pinned;
            value = note;
            return store(next);
        }
    }
    return false;
}

bool Notes::remove(const QString &id)
{
    auto next = m_entries;
    for (int i = 0; i < next.size(); ++i) {
        const auto note = next.at(i).toMap();
        if (note.value("id") != id)
            continue;
        const auto before = m_removed;
        m_removed = note;
        next.removeAt(i);
        if (store(next))
            return true;
        m_removed = before;
        return false;
    }
    return false;
}

bool Notes::restore()
{
    if (m_removed.isEmpty())
        return false;
    const auto note = m_removed;
    m_removed.clear();
    auto next = m_entries;
    next.prepend(note);
    if (store(next))
        return true;
    m_removed = note;
    return false;
}
