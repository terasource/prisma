#include "workspace_content.h"

#include <QDir>
#include <QFutureWatcher>
#include <QLocalServer>
#include <QLocalSocket>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtConcurrentRun>
#include <QtTest>

class ProjectTabHealthTest final : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void reportsBrowserRepliesWithoutExposingUnmatchedTabs();
};

#ifndef Q_MOC_RUN
void ProjectTabHealthTest::reportsBrowserRepliesWithoutExposingUnmatchedTabs()
{
    QTemporaryDir runtime;
    QVERIFY(runtime.isValid());
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(runtime.path()));
    QVERIFY(QDir(runtime.path()).mkpath(QStringLiteral("prizma-tabs")));
    const QDir directory(runtime.path() + QStringLiteral("/prizma-tabs"));

    QLocalServer chrome, otherChrome, firefox;
    const auto open = [&directory](QLocalServer &server, const QString &endpoint, QByteArray payload) {
        QObject::connect(&server, &QLocalServer::newConnection, &server, [&server, payload] {
            auto *socket = server.nextPendingConnection();
            QObject::connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
            socket->write(payload);
            socket->disconnectFromServer();
        });
        return server.listen(directory.filePath(endpoint));
    };
    QVERIFY(open(chrome, QStringLiteral("chrome.123.af.sock"), R"({"ok":true,"kind":"chrome","windows":[
        {"urls":["https://example.test/project?view=one","https://example.test/project?view=two"]},
        {"incognito":true,"urls":["https://private.test/secret"]}]})"));
    QVERIFY(open(otherChrome, QStringLiteral("chrome.456.f0.sock"), R"({"ok":false,"kind":"chrome"})"));
    QVERIFY(open(firefox, QStringLiteral("firefox.123.00.sock"), R"({"ok":false,"kind":"firefox"})"));

    QFutureWatcher<QVariantMap> checked;
    QSignalSpy finished(&checked, &QFutureWatcher<QVariantMap>::finished);
    checked.setFuture(QtConcurrent::run([] {
        return liveProjectTabSummary({QStringLiteral("https://example.test/project?view=one"),
                                      QStringLiteral("https://private.test/secret")});
    }));
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 4500);
    const auto result = checked.result();
    QCOMPARE(result.value("state").toString(), QStringLiteral("partial"));
    QCOMPARE(result.value("count").toInt(), 1);
    QCOMPARE(result.value("hosts").toStringList(), QStringList{QStringLiteral("example.test")});
    const auto browsers = result.value("browsers").toMap();
    QCOMPARE(browsers.value("chrome").toString(), QStringLiteral("partial"));
    QCOMPARE(browsers.value("chromium").toString(), QStringLiteral("no-endpoint"));
    QCOMPARE(browsers.value("firefox").toString(), QStringLiteral("no-reply"));

    chrome.close();
    otherChrome.close();
    firefox.close();
    const auto missing = liveProjectTabSummary({QStringLiteral("https://example.test/project")});
    QCOMPARE(missing.value("state").toString(), QStringLiteral("unavailable"));
    QCOMPARE(missing.value("browsers").toMap().value("chrome").toString(), QStringLiteral("no-endpoint"));
}
#endif

QTEST_GUILESS_MAIN(ProjectTabHealthTest)
#include "project_tab_health_test.moc"
