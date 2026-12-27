#include "screen_tools.h"

#include <QClipboard>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>

class ScreenToolsPrivacyTest final : public QObject
{
    Q_OBJECT

private:
    QTemporaryDir m_fixture;
    QByteArray m_originalPath, m_originalRuntime;

    QString path(const QString &name) const { return QDir(m_fixture.path()).filePath(name); }
    bool script(const QString &name, const QByteArray &body)
    {
        QFile file(path(name));
        if (!file.open(QIODevice::WriteOnly) || file.write(body) != body.size()) return false;
        file.close();
        return file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    }

private Q_SLOTS:
    void initTestCase()
    {
        // Never interact with desktop capture tools or the real system clipboard.
        QCOMPARE(QGuiApplication::platformName(), QStringLiteral("offscreen"));
        QVERIFY(m_fixture.isValid());
        QVERIFY(QDir(m_fixture.path()).mkdir(QStringLiteral("runtime")));
        QVERIFY(QFile::setPermissions(path(QStringLiteral("runtime")), QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        m_originalPath = qgetenv("PATH");
        m_originalRuntime = qgetenv("XDG_RUNTIME_DIR");
        qputenv("PATH", m_fixture.path().toUtf8());
        qputenv("XDG_RUNTIME_DIR", path(QStringLiteral("runtime")).toUtf8());
        qputenv("PRIZMA_TEST_DRAW_STARTED", path(QStringLiteral("draw-started")).toUtf8());
        qputenv("PRIZMA_TEST_DECODE_STARTED", path(QStringLiteral("decode-started")).toUtf8());
        QVERIFY(script(QStringLiteral("spectacle"), "#!/bin/sh\nwhile [ \"$1\" != --output ]; do shift; done\nshift\nprintf fixture > \"$1\"\n"));
    }

    void blockedCallsDoNotAccessClipboardOrLaunchCapture()
    {
        QGuiApplication::clipboard()->setText(QStringLiteral("fixture-sentinel"));
        ScreenTools tools(true);
        tools.setBlocked(true);
        QSignalSpy drawn(&tools, &ScreenTools::codeDrawn), read(&tools, &ScreenTools::codeRead), failed(&tools, &ScreenTools::failed);
        QCOMPARE(tools.clipboardText(), QString());
        tools.copyPlain(QStringLiteral("blocked-copy"));
        tools.readCode(QStringLiteral("blocked-read"));
        tools.drawCode(QStringLiteral("blocked-render"), QStringLiteral("blocked-text"));
        QTest::qWait(100);
        QCOMPARE(QGuiApplication::clipboard()->text(), QStringLiteral("fixture-sentinel"));
        QCOMPARE(drawn.size(), 0);
        QCOMPARE(read.size(), 0);
        QCOMPARE(failed.size(), 0);
        QVERIFY(!tools.busy());
    }

    void renderCannotResurfaceWhenPrivacyEnds()
    {
        QVERIFY(script(QStringLiteral("qrencode"), "#!/bin/sh\n: > \"$PRIZMA_TEST_DRAW_STARTED\"\n/usr/bin/sleep 0.3\nprintf fixture-png\n"));
        ScreenTools tools(true);
        QSignalSpy drawn(&tools, &ScreenTools::codeDrawn);
        tools.drawCode(QStringLiteral("old"), QStringLiteral("same-text"));
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(path(QStringLiteral("draw-started"))), 2000);
        tools.setBlocked(true);
        tools.setBlocked(false);
        QTest::qWait(450);
        QCOMPARE(drawn.size(), 0);
        QVERIFY(script(QStringLiteral("qrencode"), "#!/bin/sh\nprintf fixture-png\n"));
        tools.drawCode(QStringLiteral("fresh"), QStringLiteral("same-text"));
        QTRY_COMPARE_WITH_TIMEOUT(drawn.size(), 1, 2000);
        QCOMPARE(drawn.first().at(0).toString(), QStringLiteral("fresh"));
        QCOMPARE(drawn.first().at(1).toString(), QStringLiteral("same-text"));
        QVERIFY(drawn.first().at(2).toString().startsWith(QStringLiteral("data:image/png;base64,")));
    }

    void decoderCannotCopyAfterPrivacyOrExactCancellation()
    {
        QVERIFY(script(QStringLiteral("zbarimg"), "#!/bin/sh\n: > \"$PRIZMA_TEST_DECODE_STARTED\"\n/usr/bin/sleep 0.3\nprintf fixture-stale\n"));
        ScreenTools tools(true);
        QSignalSpy read(&tools, &ScreenTools::codeRead), failed(&tools, &ScreenTools::failed);
        QGuiApplication::clipboard()->setText(QStringLiteral("fixture-sentinel"));
        tools.readCode(QStringLiteral("old"));
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(path(QStringLiteral("decode-started"))), 2000);
        QVERIFY(tools.busy());
        tools.setBlocked(true);
        tools.setBlocked(false);
        QVERIFY(!tools.busy());
        QTest::qWait(450);
        QCOMPARE(read.size(), 0);
        QCOMPARE(failed.size(), 0);
        QCOMPARE(QGuiApplication::clipboard()->text(), QStringLiteral("fixture-sentinel"));

        QVERIFY(QFile::remove(path(QStringLiteral("decode-started"))));
        tools.readCode(QStringLiteral("cancelled"));
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(path(QStringLiteral("decode-started"))), 2000);
        tools.cancelCodeRead(QStringLiteral("unrelated"));
        QVERIFY(tools.busy());
        tools.cancelCodeRead(QStringLiteral("cancelled"));
        QVERIFY(!tools.busy());
        QTest::qWait(450);
        QCOMPARE(read.size(), 0);
        QCOMPARE(failed.size(), 0);
        QCOMPARE(QGuiApplication::clipboard()->text(), QStringLiteral("fixture-sentinel"));

        QVERIFY(script(QStringLiteral("zbarimg"), "#!/bin/sh\nprintf fixture-current\n"));
        tools.readCode(QStringLiteral("fresh"));
        QTRY_COMPARE_WITH_TIMEOUT(read.size(), 1, 2000);
        QCOMPARE(read.first().at(0).toString(), QStringLiteral("fresh"));
        QCOMPARE(read.first().at(1).toString(), QStringLiteral("fixture-current"));
        QCOMPARE(QGuiApplication::clipboard()->text(), QStringLiteral("fixture-current"));
        QVERIFY(!tools.busy());
    }

    void cleanupTestCase()
    {
        qunsetenv("PRIZMA_TEST_DRAW_STARTED");
        qunsetenv("PRIZMA_TEST_DECODE_STARTED");
        qputenv("PATH", m_originalPath);
        if (m_originalRuntime.isEmpty()) qunsetenv("XDG_RUNTIME_DIR");
        else qputenv("XDG_RUNTIME_DIR", m_originalRuntime);
    }
};

QTEST_MAIN(ScreenToolsPrivacyTest)
#include "screen_tools_privacy_test.moc"
