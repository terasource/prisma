#pragma once

#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QVariantList>

// Finds files and folders in the home folder by name while the user types.
class FileSearch final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList results READ results NOTIFY resultsChanged)
    Q_PROPERTY(bool blocked READ blocked NOTIFY blockedChanged)

public:
    explicit FileSearch(const QString &root, QObject *parent = nullptr);
    ~FileSearch() override;
    QVariantList results() const { return m_blocked ? QVariantList{} : m_results; }
    bool blocked() const { return m_blocked; }
    void setBlocked(bool blocked);
    Q_INVOKABLE void search(const QString &text);
    Q_INVOKABLE bool open(const QString &path, bool folder) const;
    static QVariantList rank(const QStringList &paths, const QString &text, const QString &home);

Q_SIGNALS:
    void resultsChanged();
    void blockedChanged();

private:
    void start();
    void invalidate();
    bool canSearch() const;
    void resumePending();
    void publish(const QVariantList &results);
    QString m_root, m_finder, m_text, m_runningText;
    quint64 m_generation = 0, m_runningGeneration = 0;
    bool m_blocked = false;
    QProcess m_process;
    QTimer m_typing, m_limit;
    QVariantList m_results;
};
