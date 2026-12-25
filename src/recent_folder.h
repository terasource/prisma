#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantList>

// The newest files of one folder, here the downloads. The folder is read only while its page is open.
class RecentFolder final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged)
    Q_PROPERTY(bool watching READ watching WRITE setWatching NOTIFY entriesChanged)

public:
    explicit RecentFolder(const QString &folder, QObject *parent = nullptr);
    QVariantList entries() const { return m_entries; }
    bool watching() const { return m_watching; }
    void setWatching(bool watching);
    Q_INVOKABLE bool open(const QString &path) const;
    Q_INVOKABLE bool openFolder() const;
    // To the desktop's trash, from where it can be restored.
    Q_INVOKABLE bool trash(const QString &path);
    static QVariantList read(const QString &folder, int most);

Q_SIGNALS:
    void entriesChanged();

private:
    void refresh();
    bool offered(const QString &path) const;
    QString m_folder;
    QVariantList m_entries;
    QFileSystemWatcher m_watcher;
    QTimer m_settle;
    bool m_watching = false;
};
