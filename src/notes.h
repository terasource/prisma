#pragma once

#include <QObject>
#include <QVariantList>

// Short notes, kept in one local file: {id, text, pinned, updated, optional tags and projectKey}, pinned ones first, then the latest.
class Notes final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList entries READ entries NOTIFY changed)
    Q_PROPERTY(bool canRestore READ canRestore NOTIFY changed)

public:
    explicit Notes(const QString &file, QObject *parent = nullptr);
    QVariantList entries() const { return m_entries; }
    bool canRestore() const { return !m_removed.isEmpty(); }
    // Each returns false, leaving everything as it was, when the file cannot be written.
    Q_INVOKABLE bool add(const QString &text);
    Q_INVOKABLE bool edit(const QString &id, const QString &text);
    // Tags and note text are committed together; legacy rows without tags remain valid.
    Q_INVOKABLE bool addTagged(const QString &text, const QVariantList &tags);
    Q_INVOKABLE bool editTagged(const QString &id, const QString &text, const QVariantList &tags);
    // Only an existing, canonical directory may establish an opaque local key.
    // Raw paths are never added to note metadata. No automatic reassignment.
    Q_INVOKABLE QString projectKey(const QString &path) const;
    Q_INVOKABLE bool linkProject(const QString &id, const QString &path, const QString &expectedKey);
    Q_INVOKABLE bool unlinkProject(const QString &id, const QString &expectedKey);
    Q_INVOKABLE bool pin(const QString &id, bool pinned);
    Q_INVOKABLE bool remove(const QString &id);
    Q_INVOKABLE bool restore();

Q_SIGNALS:
    void changed();

private:
    bool store(QVariantList next);
    QString m_file;
    QVariantList m_entries;
    QVariantMap m_removed;
};
