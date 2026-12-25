#pragma once

#include <QHash>
#include <QObject>
#include <QProcess>
#include <QSet>
#include <QTimer>
#include <QVariantList>

// Long-running work from other programs: file copies and downloads that report to the desktop, renders and
// exports found among the user's processes, and Blender renders and Godot exports announced by the bundled add-ons.
class LiveJobs final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    // Unread counts that programs announce themselves, by desktop file name in lower case.
    Q_PROPERTY(QVariantMap counts READ counts NOTIFY countsChanged)

public:
    explicit LiveJobs(bool live, QObject *parent = nullptr);
    ~LiveJobs() override;
    QVariantList jobs() const;
    QVariantMap counts() const { return m_counts; }

    // One line of `busctl monitor --json=short`.
    void readMessage(const QByteArray &line);
    // A title when the command line is a render, export or conversion worth following.
    static QString describeCommand(const QStringList &arguments);
    void readAddonStates(const QString &directory);

Q_SIGNALS:
    void jobsChanged();
    void countsChanged();
    void finished(const QVariantMap &job);

private:
    struct Job {
        QString title, detail, icon;
        int progress = -1;
        qint64 started = 0;
        bool shown = true;
    };
    Job &touch(const QString &id, const QString &icon);
    void end(const QString &id, bool success, const QString &error = {});
    void scanProcesses();
    void startMonitor();

    QHash<QString, Job> m_jobs;
    QHash<QString, int> m_announced;
    QSet<QString> m_silent;
    QVariantMap m_counts;
    QProcess m_monitor;
    QTimer m_scan, m_blender;
    QByteArray m_partial;
    bool m_stopping = false;
};
