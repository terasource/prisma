#include "process_monitor.h"
#include "native/windows_process_scope.h"
#include "native/mac_process_scope.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTest>
#include <unistd.h>
#include <limits>

namespace {
bool write(const QDir &root, const QString &path, const QByteArray &data)
{
    QFile file(root.filePath(path));
    return QDir().mkpath(QFileInfo(file.fileName()).absolutePath())
        && file.open(QIODevice::WriteOnly) && file.write(data) == data.size();
}

bool process(const QDir &root, uint pid, uint uid, const QByteArray &name, quint64 ticks, quint64 start, qint64 rss)
{
    const auto prefix = QString::number(pid) + '/';
    const auto owner = QByteArray::number(uid);
    QList<QByteArray> fields(22, QByteArray("0"));
    fields[0] = "S";
    fields[11] = QByteArray::number(ticks);
    fields[19] = QByteArray::number(start);
    fields[21] = QByteArray::number(rss);
    return write(root, prefix + "status", "Name: fixture\nUid:\t" + owner + '\t' + owner + '\t' + owner + '\t' + owner + '\n')
        && write(root, prefix + "stat", QByteArray::number(pid) + " (" + name + ") " + fields.join(' ') + '\n');
}

QVariantMap row(const QVariantList &rows, uint pid)
{
    for (const auto &value : rows) if (value.toMap().value("pid").toUInt() == pid) return value.toMap();
    return {};
}
}

class ProcessMiniTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void userScopeAndValidatedDeltas()
    {
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        QDir root(fixture.path());
        const uint uid = getuid();
        QVERIFY(write(root, "stat", "cpu 100 0 0 100 0 0 0 0 999 999\n"));
        QVERIFY(process(root, 101, uid, "name ) with spaces", 20, 1, 4));
        QVERIFY(process(root, 102, uid, "other", 5, 2, -1));
        QVERIFY(process(root, 103, uid + 1, "other-user", 50, 3, 7));
        QVERIFY(write(root, "104/status", "Name: unverified\n"));
        QVERIFY(write(root, "104/stat", "broken"));
        ProcessDelta delta;
        auto rows = delta.apply(readProcessFrame(root.path(), uid, 4096));
        QCOMPARE(rows.size(), 2);
        const auto first = row(rows, 101);
        QCOMPARE(first.value("name").toString(), QString("name ) with spaces"));
        QCOMPARE(first.value("ramBytes").toLongLong(), qint64(16384));
        QCOMPARE(first.value("cpu").toDouble(), -1.0);
        QCOMPARE(row(rows, 102).value("ramBytes").toLongLong(), qint64(-1));
        QCOMPARE(first.size(), 4); // no command/path/UID/start-time fields
        QVERIFY(row(rows, 103).isEmpty());
        QVERIFY(write(root, "stat", "cpu 150 0 0 150 0 0 0 0 999 999\n"));
        QVERIFY(process(root, 101, uid, "name ) with spaces", 40, 1, 4));
        QVERIFY(process(root, 102, uid, "reused", 50, 99, 2));
        rows = delta.apply(readProcessFrame(root.path(), uid, 4096));
        QCOMPARE(row(rows, 101).value("cpu").toDouble(), 20.0); // share of all CPU capacity
        QCOMPARE(row(rows, 102).value("cpu").toDouble(), -1.0); // PID reuse
        QVERIFY(write(root, "stat", "cpu 150 0 0 150\n")); // truncated aggregate fields
        QCOMPARE(row(delta.apply(readProcessFrame(root.path(), uid, 4096)), 101).value("cpu").toDouble(), -1.0);
        delta.clear();
        QCOMPARE(row(delta.apply(readProcessFrame(root.path(), uid, 4096)), 101).value("cpu").toDouble(), -1.0);
    }

    void readCapAndSymlinkRejection()
    {
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        QDir root(fixture.path());
        const uint uid = getuid();
        QVERIFY(write(root, "stat", "cpu 100 0 0 100 0 0 0 0\n"));
        QVERIFY(process(root, 101, uid, "valid", 1, 1, 4));
        QVERIFY(QFile::link(root.filePath("101"), root.filePath("102")));
        ProcessDelta delta;
        QCOMPARE(delta.apply(readProcessFrame(root.path(), uid, 4096)).size(), 1);
        for (uint id = 200; id < 335; ++id)
            QVERIFY(process(root, id, uid, "cap fixture", 1, id, 4));
        const auto capped = readProcessFrame(root.path(), uid, 4096);
        QVERIFY(capped.available);
        QVERIFY(capped.partial);
        QVERIFY(capped.processes.size() <= 128);
        std::atomic_bool cancelled(true);
        QVERIFY(!readProcessFrame(root.path(), uid, 4096, &cancelled).available);
    }

    void windowsScopePolicyFailsClosed()
    {
        const WindowsProcessScope own{QByteArray("synthetic-sid"), 7, true, false, true, false};
        QVERIFY(sameWindowsProcessScope(own, own));
        auto other = own;
        other.sid = "another"; QVERIFY(!sameWindowsProcessScope(own, other));
        other = own; other.session = 8; QVERIFY(!sameWindowsProcessScope(own, other));
        other = own; other.elevated = true; QVERIFY(!sameWindowsProcessScope(own, other));
        other = own; other.lowOrMediumIntegrity = false; QVERIFY(!sameWindowsProcessScope(own, other));
        other = own; other.uiAccess = true; QVERIFY(!sameWindowsProcessScope(own, other));
        other = own; other.verified = false; QVERIFY(!sameWindowsProcessScope(own, other));
        other = own; other.session = 0; QVERIFY(!sameWindowsProcessScope(other, other));
        other = own; other.sid.clear(); QVERIFY(!sameWindowsProcessScope(other, other));
        other = own; other.elevated = true; QVERIFY(!sameWindowsProcessScope(other, own));
    }

    void macScopeRequiresExactIdentityAndInteractiveOwner()
    {
        const MacProcessScope own{501, 20, 42, true};
        const MacProcessIdentity same{123, 501, 501, 501, 20, 20, 20, 42, 1700000000, 123456, false};
        QVERIFY(macProcessAllowed(own, same));
        QCOMPARE(macProcessStart(same), quint64(1700000000123456));
        auto changed = same;
        changed.effective = 0; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.real = 502; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.saved = 0; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.savedGroup = 0; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.privileged = true; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.session = 43; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.startMicros = 1000000; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.startSeconds = 0; QVERIFY(!macProcessAllowed(own, changed));
        changed = same; changed.startSeconds = std::numeric_limits<quint64>::max(); QVERIFY(!macProcessAllowed(own, changed));
        changed = same; ++changed.startMicros; QVERIFY(!sameMacProcess(own, same, changed));
        changed = same; ++changed.pid; QVERIFY(!sameMacProcess(own, same, changed));
        QVERIFY(!macProcessAllowed(MacProcessScope{0,20,42,true}, same));
        QVERIFY(!macProcessAllowed(MacProcessScope{501,20,42,false}, same));
        QVERIFY(!macProcessAllowed(MacProcessScope{501,20,0,true}, same));
        QVERIFY(sameMacProcess(own, same, same));
    }

    void readerCanDeclareCpuUnavailableWithoutFabricatingValues()
    {
        ProcessMonitor monitor(true, [](const std::atomic_bool *) {
            ProcessFrame frame;
            frame.available = true;
            frame.processes.append(ProcessCounter{123, "fixture", 42, 0, 4096, false});
            return frame;
        }, 100, false);
        QVERIFY(!monitor.cpuSupported());
        monitor.watch(true);
        QTRY_COMPARE_WITH_TIMEOUT(monitor.rows().size(), 1, 3000);
        QCOMPARE(monitor.rows().constFirst().toMap().value("cpu").toDouble(), -1.0);
        QCOMPARE(monitor.rows().constFirst().toMap().value("ramBytes").toLongLong(), qint64(4096));
        monitor.watch(false);
    }

    void sharedReaderNeverSamplesHiddenOrBlocked()
    {
        std::atomic_int calls(0);
        ProcessMonitor monitor(true, [&](const std::atomic_bool *cancelled) {
            ++calls;
            ProcessFrame sample;
            if (!cancelled->load()) {
                sample.available = true;
                sample.processes.append(ProcessCounter{101, "synthetic", 1, 2, 4096, true});
            }
            return sample;
        }, 80);
        QTest::qWait(120);
        QCOMPARE(calls.load(), 0);
        monitor.watch(true);
        QTRY_COMPARE_WITH_TIMEOUT(monitor.rows().size(), 1, 3000);
        monitor.setBlocked(true);
        QTRY_VERIFY_WITH_TIMEOUT(!monitor.busy(), 3000);
        const auto stopped = calls.load();
        QTest::qWait(150);
        QCOMPARE(calls.load(), stopped);
        QVERIFY(monitor.rows().isEmpty());
        monitor.setBlocked(false);
        QVERIFY(!monitor.watching());
        QTest::qWait(100);
        QCOMPARE(calls.load(), stopped);
    }

    void watchIsExplicitAndPrivacyDropsStaleResults()
    {
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        QDir root(fixture.path());
        const uint uid = getuid();
        QVERIFY(write(root, "stat", "cpu 100 0 0 100 0 0 0 0\n"));
        QVERIFY(process(root, 101, uid, "fixture", 20, 1, 4));
        ProcessMonitor monitor(true, root.path(), uid, 4096, 80);
        QVERIFY(!monitor.watching());
        QVERIFY(monitor.rows().isEmpty());
        monitor.watch(true);
        QTRY_COMPARE_WITH_TIMEOUT(monitor.rows().size(), 1, 3000);
        monitor.watch(false);
        QVERIFY(monitor.rows().isEmpty());
        QVERIFY(!monitor.watching());
        QVERIFY(process(root, 102, uid, "new", 5, 2, 3));
        QTest::qWait(200);
        QVERIFY(monitor.rows().isEmpty());
        monitor.watch(true);
        monitor.setBlocked(true);
        monitor.setBlocked(false);
        QTRY_VERIFY_WITH_TIMEOUT(!monitor.busy(), 3000);
        QVERIFY(monitor.rows().isEmpty());
        QVERIFY(!monitor.watching());
        monitor.watch(true);
        QTRY_COMPARE_WITH_TIMEOUT(monitor.rows().size(), 2, 3000);
        monitor.setBlocked(true);
        QVERIFY(monitor.rows().isEmpty());
        QVERIFY(!monitor.watching());
    }
};
QTEST_GUILESS_MAIN(ProcessMiniTest)
#include "process_mini_test.moc"
