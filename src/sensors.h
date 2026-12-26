#pragma once

#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <memory>

// Everything the machine tells about itself without a password: loads, clocks, temperatures, fans, disks and
// their wear. Read on another thread, and only while a page is looking.
class Sensors final : public QObject
{
    Q_OBJECT
    // { cpu, gpus, memory, disks, fans, others, network }. What a machine does not tell is left out.
    Q_PROPERTY(QVariantMap readings READ readings NOTIFY readingsChanged)

public:
    // What has to be remembered to turn counters into speeds.
    struct Memory {
        QHash<QString, QList<quint64>> counters;
        qint64 at = 0;
        QVariantMap health; // by disk
        qint64 healthAt = 0;
        QVariantList sticks;
        bool sticksKnown = false;
        QString cpuName;
        // Time each process has had so far: { processor ticks, graphics nanoseconds }.
        QHash<QString, std::pair<quint64, quint64>> spent;
        qint64 spentAt = 0;
    };

    explicit Sensors(bool live, QObject *parent = nullptr);
    QVariantMap readings() const { return m_readings; }
    Q_INVOKABLE void watch(bool wanted);

    // The parts, each from a file tree that starts at root, so that they can be tried on a made up machine.
    static QVariantMap processor(const QString &root, Memory &memory, qint64 now);
    static QVariantList chips(const QString &root);
    static QVariantList cards(const QString &root, const QString &cpuName);
    static QVariantList disks(const QString &root, Memory &memory, qint64 now);
    // Which programs work the machine hardest: [{ name, cpu, gpu, processes }], both in percent of the whole. Heat
    // itself cannot be told apart by program; these two are what makes nearly all of it.
    static QVariantList heaviest(const QString &root, Memory &memory, qint64 now, const QHash<QString, double> &nvidia = {});
    static QHash<QString, double> nvidiaShares(const QString &lines);
    static QVariantMap nvidia(const QString &line);
    static QVariantList modules(const QString &properties);
    static QVariantMap wear(const QVariantMap &attributes);

Q_SIGNALS:
    void readingsChanged();

private:
    void look();
    static QVariantMap readAll(Memory &memory);
    bool m_live, m_busy = false;
    int m_watchers = 0;
    QTimer m_timer;
    std::shared_ptr<Memory> m_memory = std::make_shared<Memory>();
    QVariantMap m_readings;
};
