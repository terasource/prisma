#pragma once

#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <QVariantList>

// Explicitly selected local directory -> new-file reference suggestions only.
// Nothing is moved, opened, read for content, or persisted by this service.
class FileSuggestions final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QVariantList suggestions READ suggestions NOTIFY changed)
    Q_PROPERTY(bool presentationMode READ presentationMode WRITE setPresentationMode NOTIFY changed)

public:
    static constexpr int MaxEntries = 2048;
    static constexpr int MaxSuggestions = 32;
    static constexpr int MaxCandidates = 128;

    explicit FileSuggestions(QObject *parent = nullptr);
    bool active() const { return !m_folder.isEmpty(); }
    QString status() const { return m_status; }
    bool presentationMode() const { return m_presentation; }
    QVariantList suggestions() const;
    Q_INVOKABLE bool start(const QUrl &localFolder, const QVariantList &rules);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void dismiss(const QString &id);
    // Succeeds only while the same regular file metadata is still present.
    Q_INVOKABLE QUrl reference(const QString &id);
    void setPresentationMode(bool presenting);

Q_SIGNALS:
    void changed();

private:
    struct Rule { QString id, label; QSet<QString> extensions; };
    struct Stamp {
        qint64 size = -1, modified = -1, created = -1;
        bool operator==(const Stamp &other) const {
            return size == other.size && modified == other.modified && created == other.created;
        }
    };
    struct Candidate { Stamp stamp; qint64 first = 0, unchangedSince = 0; int rule = -1; };
    struct Suggestion { QString id, name; Stamp stamp; int rule = -1; };
    struct Snapshot { QSet<QString> names; QHash<QString, Stamp> regular; };

    static bool localFolder(const QString &path);
    bool folderUnchanged() const;
    static bool validName(const QString &name);
    static Stamp stamp(const QString &file);
    static QList<Rule> parseRules(const QVariantList &rules);
    static constexpr int MaxRules = 16;
    static constexpr int MaxExtensions = 16;
    int matchingRule(const QString &name) const;
    Snapshot snapshot(bool &ok, bool &limit, bool baseline = false) const;
    void reset(const QString &status);
    void schedule(int interval);
    void scan();

    QFileSystemWatcher m_watcher;
    QTimer m_scanTimer, m_folderHealth;
    QElapsedTimer m_clock;
    QString m_folder, m_status = QStringLiteral("idle");
    QList<Rule> m_rules;
    QSet<QString> m_seen;
    QHash<QString, Candidate> m_pending;
    QList<Suggestion> m_suggestions;
    qint64 m_folderBirth = -1;
    bool m_presentation = false;
};
