#pragma once

#include <QObject>
#include <QVariantList>

// Emoji with their names in Turkish and English, read from Plasma's own dictionaries, and a few useful signs.
class EmojiBook final : public QObject
{
    Q_OBJECT

public:
    explicit EmojiBook(const QStringList &dictionaries, QObject *parent = nullptr);
    // Each { text, name }. Group is 0 for all, 1 to 9 for the usual groups and 10 for signs.
    Q_INVOKABLE QVariantList find(const QString &query, int group);
    struct Entry { QString text, name, words; int group = 0; };
    static QList<Entry> read(const QByteArray &file);
    static QString fold(const QString &text);

private:
    void load();
    QStringList m_dictionaries;
    QList<Entry> m_entries;
    bool m_loaded = false;
};
