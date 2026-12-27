#include "native/mac_process_monitor.h"
#include "native/mac_process_scope.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QTest>
#include <unistd.h>

class MacProcessMonitorTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void policyRejectsPrivilegeAndIdentityDrift()
    {
        const MacProcessScope own{501,20,42,true};
        const MacProcessIdentity item{123,501,501,501,20,20,20,42,1700000000,123,false};
        QVERIFY(macProcessAllowed(own,item));
        auto changed = item;
        changed.saved = 0; QVERIFY(!macProcessAllowed(own,changed));
        changed = item; changed.session = 43; QVERIFY(!macProcessAllowed(own,changed));
        changed = item; changed.privileged = true; QVERIFY(!macProcessAllowed(own,changed));
        changed = item; ++changed.startMicros; QVERIFY(!sameMacProcess(own,item,changed));
        QVERIFY(!macProcessAllowed(MacProcessScope{501,20,42,false},item));
    }

    void selfOnlyOrExplicitRefusal()
    {
        // No process enumeration, only this test binary and invalid PID 0.
        const uint self = uint(getpid());
        const QList<uint> pids{self, 0};
        std::atomic_bool cancelled(true);
        QVERIFY(!readMacProcessFrameForPids(pids,&cancelled).available);
        cancelled.store(false);
        const auto first = readMacProcessFrameForPids(pids,&cancelled);
        if (!macProcessMonitorSupported()) {
            QVERIFY(!first.available);
            QVERIFY(first.processes.isEmpty());
            QSKIP("No verified non-root active console/POSIX session; refusal verified, positive native measurements not exercised.");
        }
        QVERIFY(first.available);
        QCOMPARE(first.processes.size(),1);
        const auto record = first.processes.constFirst();
        QCOMPARE(record.pid,self);
        QVERIFY(record.start > 0);
        QVERIFY(record.ramBytes > 0);
        const bool knownClock = macProcessCpuSupported();
        if (!knownClock) {
            QVERIFY(!record.ticksValid);
            QVERIFY(!first.totalValid);
            qInfo("CPU clock not source-audited or caller not native; verified unavailable.");
        } else {
            QVERIFY(first.totalValid);
            QVERIFY(record.ticksValid);
            QVERIFY(!first.aggregateCounters.isEmpty());
            QVERIFY(first.aggregateQuantum > 0);
        }
        QVERIFY(!record.name.isEmpty());
        QVERIFY(!record.name.contains(u'/') && !record.name.contains(u'\\') && !record.name.contains(u':'));
        QVERIFY(QFileInfo(QCoreApplication::applicationFilePath()).fileName().startsWith(record.name));
        ProcessDelta delta;
        const auto one = delta.apply(first).constFirst().toMap();
        QCOMPARE(one.size(),4);
        QCOMPARE(one.value("cpu").toDouble(),-1.0);
        QTest::qWait(150);
        const auto second = readMacProcessFrameForPids(pids,&cancelled);
        QVERIFY(second.available);
        QCOMPARE(second.processes.size(),1);
        QCOMPARE(second.processes.constFirst().start, record.start);
        const auto measured = delta.apply(second).constFirst().toMap().value("cpu").toDouble();
        if (!knownClock) QCOMPARE(measured,-1.0);
        else QVERIFY(measured >= 0.0 && measured <= 100.0);
    }
};
QTEST_GUILESS_MAIN(MacProcessMonitorTest)
#include "mac_process_monitor_test.moc"
