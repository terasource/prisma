#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>
#include <memory>

// What takes up room at home. Looks only when asked, and only ever moves single files to the trash.
class DiskSpace final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    // { total, free, trash, packages, large: [file], old: [file], caches: [folder] }, sizes in bytes.
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)

public:
    explicit DiskSpace(const QString &home, QObject *parent = nullptr);
    ~DiskSpace() override;
    bool busy() const { return m_busy; }
    QVariantMap state() const { return m_state; }
    Q_INVOKABLE void look();
    // Only what the last look has listed.
    Q_INVOKABLE bool discard(const QString &path);
    Q_INVOKABLE bool reveal(const QString &path) const;
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE bool cleanPackages();
    struct Places { QString home, downloads, cache, trash, packages; };
    static QVariantMap measure(const Places &places, const std::atomic_bool &stop, qint64 large = 500LL << 20);

Q_SIGNALS:
    void changed();
    void failed();

private:
    Places m_places;
    QVariantMap m_state;
    std::shared_ptr<std::atomic_bool> m_stop;
    bool m_busy = false, m_live;
};
