#include "native/windows_process_monitor.h"
#include "native/windows_process_scope.h"

#include <windows.h>
#include <QCoreApplication>
#include <QFileInfo>
#include <QTest>

class WindowsProcessMonitorTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void verifiedScopeOnly()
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
    }

    void selfOwnedFixtureOrExplicitRefusal()
    {
        // No whole-host scan: only the test executable's PID and impossible PID.
        const uint self = GetCurrentProcessId();
        const QList<uint> pids{self, 0u};
        std::atomic_bool cancelled(true);
        QVERIFY(!readWindowsProcessFrameForPids(pids, &cancelled).available);
        cancelled.store(false);
        const auto first = readWindowsProcessFrameForPids(pids, &cancelled);
        if (!windowsProcessMonitorSupported()) {
            // Hosted runners may be elevated or run in a service session.
            // Fail closed and report that positive owner coverage is unavailable.
            QVERIFY(!first.available);
            QVERIFY(first.processes.isEmpty());
            QSKIP("Non-elevated interactive same-user token unavailable; refusal verified, positive Windows process sample not exercised.");
        }
        QVERIFY(first.available);
        QCOMPARE(first.processes.size(), 1);
        const auto row = first.processes.constFirst();
        QCOMPARE(row.pid, self);
        QCOMPARE(row.name, QFileInfo(QCoreApplication::applicationFilePath()).fileName().left(32));
        QVERIFY(row.start > 0);
        QVERIFY(row.ramBytes > 0);
        QVERIFY(row.ticksValid);
        ProcessDelta delta;
        const auto a = delta.apply(first).constFirst().toMap();
        QCOMPARE(a.size(), 4);
        QCOMPARE(a.value("cpu").toDouble(), -1.0);
        QTest::qWait(100);
        const auto second = readWindowsProcessFrameForPids(pids, &cancelled);
        QVERIFY(second.available);
        QCOMPARE(second.processes.size(), 1);
        QCOMPARE(second.processes.constFirst().start, row.start);
        const auto b = delta.apply(second).constFirst().toMap();
        if (first.totalValid && second.totalValid && second.total > first.total)
            QVERIFY(b.value("cpu").toDouble() >= 0.0 && b.value("cpu").toDouble() <= 100.0);
        else
            QCOMPARE(b.value("cpu").toDouble(), -1.0);
    }
};
QTEST_GUILESS_MAIN(WindowsProcessMonitorTest)
#include "windows_process_monitor_test.moc"
