#pragma once

#include <QObject>
#include <QHash>
#include <QVariantList>
#include <QVariantMap>

// Emoji with their names in Turkish and English, read from Plasma's own dictionaries, and a few useful signs.
class EmojiBook final : public QObject
{
    Q_OBJECT

public:
    explicit EmojiBook(const QStringList &dictionaries, QObject *parent = nullptr);
    // Each { text, name }. Group is 0 for all, 1 to 9 for the usual groups and 10 for signs.
    Q_INVOKABLE QVariantList find(const QString &query, int group);
    // Exact catalog identity, never a free-form user string or a search term.
    Q_INVOKABLE QVariantMap exact(const QString &text);
    struct Entry { QString text, name, words; int group = 0; };
    static QList<Entry> read(const QByteArray &file);
    static QString fold(const QString &text);

private:
    void load();
    QStringList m_dictionaries;
    QList<Entry> m_entries;
    QHash<QString, qsizetype> m_index;
    bool m_loaded = false;
};
