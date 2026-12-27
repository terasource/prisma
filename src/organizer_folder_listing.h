#pragma once

#include <QHash>
#include <QObject>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>
#include <memory>

// One explicit, bounded immediate-directory review. Never opens, moves,
// executes or reads file contents; nothing is written/persisted.
class OrganizerFolderListing final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(bool blocked READ blocked WRITE setBlocked NOTIFY changed)

public:
    static constexpr int MaxEntries = 512;
    static constexpr int MaxItems = 120;
    explicit OrganizerFolderListing(QObject *parent = nullptr);
    ~OrganizerFolderListing() override;
    bool busy() const { return !m_requestId.isEmpty(); }
    bool blocked() const { return m_blocked; }
    void setBlocked(bool blocked);
    Q_INVOKABLE QString request(const QUrl &folder);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE bool verifyOpen(const QString &token, const QString &ref) const;
    Q_INVOKABLE bool verify(const QString &token, const QVariantList &selected) const;

Q_SIGNALS:
    void changed();
    void completed(const QString &token, const QVariantMap &result);

private:
    struct Stamp {
        QString kind;
        qint64 size = -1, modified = -1, born = -1;
        bool operator==(const Stamp &other) const {
            return kind == other.kind && size == other.size && modified == other.modified && born == other.born;
        }
    };
    struct Review {
        QString folder;
        qint64 folderBirth = -1;
        QHash<QString, Stamp> stamps;
        QVariantMap result;
    };
    static Stamp stamp(const QString &path);
    static Review scan(const QString &folder, const std::atomic_bool &stopped);

    QString m_requestId, m_reviewId;
    Review m_review;
    bool m_blocked = false, m_inFlight = false;
    std::shared_ptr<std::atomic_bool> m_stop;
};
