#include "output_meter.h"
#include <QFile>
#include <QTemporaryDir>
#include <QtTest>

class MeterTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void outputOnly() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QFile fake(dir.filePath("parec"));
        QVERIFY(fake.open(QIODevice::WriteOnly));
        // Left channel silent, right channel near full scale, followed by silence.
        fake.write(R"(#!/bin/sh
case " $* " in
    *" --device=@DEFAULT_MONITOR@ "*) ;;
    *) exit 1 ;;
esac
printf '\000\000\377\177'
)");
        fake.close();
        QVERIFY(fake.setPermissions(QFile::ReadOwner | QFile::ExeOwner));
        qputenv("PATH", dir.path().toUtf8());
        OutputMeter meter;
        QObject first, second;
        meter.listen(&first, true);
        meter.listen(&second, true);
        meter.listen(&first, false);
        QTRY_VERIFY_WITH_TIMEOUT(!meter.levels().isEmpty(), 1000);
        QVERIFY(meter.levels().first().toDouble() > 0.99);
        QTRY_VERIFY_WITH_TIMEOUT(meter.levels().isEmpty(), 1000);
        meter.outputChanged();
        QTRY_VERIFY_WITH_TIMEOUT(!meter.levels().isEmpty(), 1000);
        meter.listen(&second, false);
        QVERIFY(meter.levels().isEmpty());
        auto *view = new QObject;
        meter.listen(view, true);
        QTRY_VERIFY_WITH_TIMEOUT(!meter.levels().isEmpty(), 1000);
        delete view;
        QVERIFY(meter.levels().isEmpty());
    }
};
QTEST_GUILESS_MAIN(MeterTest)
#include "output_meter_test.moc"
