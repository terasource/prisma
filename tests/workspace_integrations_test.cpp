#include "notch_overview.h"
#include "workspace_content.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QDir>
#include <QLocalServer>
#include <QLocalSocket>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

class FakeKate final : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "app.prizma.Kate")
public Q_SLOTS:
    Q_SCRIPTABLE QStringList files() const { return {}; }
};

class WorkspaceIntegrationsTest final : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase();
    void statusTracksBrowserListenerAndKateInterface();
    void browserRestorePlanOnlySelectsNewExplicitRows();
    void buildResultsNeverFallBackToAnotherProject();
    void tabCheckReturnsOnlyExactPublicMatchesWithoutSensitiveUrlDetails();

private:
    QString endpoint() const { return runtime.path() + QStringLiteral("/prizma-tabs/chrome.12345.ffeeddcc.sock"); }
    QTemporaryDir runtime;
};


#ifndef Q_MOC_RUN
void WorkspaceIntegrationsTest::initTestCase()
{
    QVERIFY(runtime.isValid());
    qputenv("XDG_RUNTIME_DIR", QFile::encodeName(runtime.path()));
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(runtime.path() + QStringLiteral("/config")));
    qputenv("XDG_DATA_HOME", QFile::encodeName(runtime.path() + QStringLiteral("/data")));
    QVERIFY(QDir(runtime.path()).mkpath(QStringLiteral("prizma-tabs")));
}

void WorkspaceIntegrationsTest::statusTracksBrowserListenerAndKateInterface()
{
    const auto bus = QDBusConnection::sessionBus();
    QVERIFY(bus.isConnected());
    FakeKate editor;
    auto connection = bus;
    QVERIFY(connection.registerService(QStringLiteral("org.kde.kate-prizma_test")));
    QVERIFY(connection.registerObject(QStringLiteral("/PrizmaDocuments"), &editor, QDBusConnection::ExportScriptableSlots));

    QLocalServer host;
    QVERIFY(host.listen(endpoint()));
    NotchOverview overview;
    overview.refreshIntegrationChecks();
    QCOMPARE(overview.integrationChecks().value("chromiumHost").toString(), QStringLiteral("listening"));
    QVERIFY(overview.integrationObservations().value("staticAt").toLongLong() > 0);
    QTRY_COMPARE(overview.integrationChecks().value("kateConnection").toString(), QStringLiteral("connected"));
    QTRY_VERIFY(overview.integrationObservations().value("kateAt").toLongLong() > 0);
    QVERIFY(!host.hasPendingConnections());

    host.close();
    overview.refreshIntegrationChecks();
    QCOMPARE(overview.integrationChecks().value("chromiumHost").toString(), QStringLiteral("stopped"));
    connection.unregisterObject(QStringLiteral("/PrizmaDocuments"));
    connection.unregisterService(QStringLiteral("org.kde.kate-prizma_test"));
    const auto editorClosed = [&overview] {
        overview.refreshIntegrationChecks();
        return overview.integrationChecks().value("kateConnection").toString() == u"no-editor";
    };
    QTRY_VERIFY_WITH_TIMEOUT(editorClosed(), 2500);
}

void WorkspaceIntegrationsTest::browserRestorePlanOnlySelectsNewExplicitRows()
{
    const QString open = QStringLiteral("https://one.example/path?secret=1");
    const QString target = QStringLiteral("https://two.example/work?secret=2");
    const QString other = QStringLiteral("https://other.example/");
    const QJsonArray windows{
        QJsonObject{{"app", "google-chrome"}, {"content", QJsonObject{{"kind", "chrome"}, {"items", QJsonArray{open, target, target, "file:///private"}}}}},
        QJsonObject{{"app", "firefox"}, {"content", QJsonObject{{"kind", "firefox"}, {"items", QJsonArray{other}}}}},
        QJsonObject{{"app", "kate"}, {"content", QJsonObject{{"kind", "kate"}, {"items", QJsonArray{"/private"}}}}}
    };
    const auto plan = makeBrowserRestorePlan(windows, {{QStringLiteral("chrome"), {open}}}, {QStringLiteral("chrome")});
    QCOMPARE(plan.rows.size(), 3);
    QCOMPARE(plan.rows.at(0).toMap().value("state").toString(), QStringLiteral("open"));
    QCOMPARE(plan.rows.at(1).toMap().value("state").toString(), QStringLiteral("new"));
    QCOMPARE(plan.rows.at(2).toMap().value("state").toString(), QStringLiteral("unknown"));
    QVERIFY(!plan.rows.at(1).toMap().value("label").toString().contains("secret"));
    const auto selected = selectedBrowserRestoreWindows(plan, {0, 1, 1, 99});
    QCOMPARE(selected.size(), 1);
    QCOMPARE(selected.at(0).toObject().value("content").toObject().value("items").toArray(), QJsonArray{target});
    const auto manuallyOpened = makeBrowserRestorePlan(windows, {{QStringLiteral("chrome"), {open, target}}}, {QStringLiteral("chrome")});
    QVERIFY(selectedBrowserRestoreWindows(plan, {1}, &manuallyOpened).isEmpty());
    const auto lostBridge = makeBrowserRestorePlan(windows, {}, {});
    QVERIFY(selectedBrowserRestoreWindows(plan, {1}, &lostBridge).isEmpty());
    QCOMPARE(selectedBrowserRestoreWindows(plan, {2}, &lostBridge).size(), 1);
    auto scoped = windows[0].toObject();
    auto content = scoped.value("content").toObject();
    content.insert("profile", "Profile 2");
    scoped.insert("content", content);
    const auto ambiguous = makeBrowserRestorePlan({scoped}, {}, {QStringLiteral("chrome")},
        {{QStringLiteral("chrome"), QStringLiteral("Default")}});
    QCOMPARE(ambiguous.rows.at(0).toMap().value("state").toString(), QStringLiteral("unknown"));


}

void WorkspaceIntegrationsTest::buildResultsNeverFallBackToAnotherProject()
{
    const QDir folder(runtime.path());
    QVERIFY(folder.mkpath(QStringLiteral("one/game")));
    QVERIFY(folder.mkpath(QStringLiteral("two/game")));
    const auto one = folder.filePath(QStringLiteral("one/game"));
    const auto two = folder.filePath(QStringLiteral("two/game"));
    const QDir data(folder.filePath(QStringLiteral("data/prizma/build-status")));
    const auto key = QString::fromLatin1(QCryptographicHash::hash(QFile::encodeName(one), QCryptographicHash::Sha256).toHex());
    QVERIFY(QDir().mkpath(data.filePath(QStringLiteral("projects/") + key)));
    QJsonObject fake{{"version", 1}, {"kind", "build"}, {"project", "game"}, {"exitCode", 3},
        {"durationMs", 10}, {"finishedAt", 1234}, {"log", QString(32, u'a') + QStringLiteral(".log")}};
    QFile scoped(data.filePath(QStringLiteral("projects/") + key + QStringLiteral("/latest.json")));
    QVERIFY(scoped.open(QIODevice::WriteOnly));
    QVERIFY(scoped.write(QJsonDocument(fake).toJson()) > 0);
    scoped.close();
    fake.insert("exitCode", 9);
    QFile global(data.filePath(QStringLiteral("latest.json")));
    QVERIFY(global.open(QIODevice::WriteOnly));
    QVERIFY(global.write(QJsonDocument(fake).toJson()) > 0);
    global.close();

    NotchOverview overview;
    overview.refreshBuildResult(one);
    QCOMPARE(overview.buildResults().value(0).toMap().value("exitCode").toInt(), 3);
    overview.refreshBuildResult(two);
    QVERIFY(overview.buildResults().isEmpty());
    overview.refreshBuildResult(QStringLiteral("one/game"));
    QVERIFY(overview.buildResults().isEmpty());
    overview.refreshBuildResult();
    QCOMPARE(overview.buildResults().value(0).toMap().value("exitCode").toInt(), 9);
}

void WorkspaceIntegrationsTest::tabCheckReturnsOnlyExactPublicMatchesWithoutSensitiveUrlDetails()
{
    QLocalServer host;
    QVERIFY(host.listen(endpoint()));
    QObject::connect(&host, &QLocalServer::newConnection, &host, [&host] {
        auto *client = host.nextPendingConnection();
        QObject::connect(client, &QLocalSocket::disconnected, client, &QObject::deleteLater);
        client->write(R"({"ok":true,"kind":"chrome","windows":[
            {"incognito":false,"urls":["https://project.example/work?view=one","https://project.example/work?view=two"]},
            {"incognito":true,"urls":["https://private.example/hidden"]},
            {"incognito":false,"urls":["https://unrelated.example/other"]}]})");
        client->disconnectFromServer();
    });
    NotchOverview overview;
    QSignalSpy results(&overview, &NotchOverview::projectTabsChecked);
    const auto request = overview.checkProjectTabs({
        QStringLiteral("https://project.example/work?view=one"),
        QStringLiteral("https://private.example/hidden")});
    QVERIFY(results.wait(3500));
    QCOMPARE(results.count(), 1);
    const auto result = results.takeFirst();
    QCOMPARE(result[0].toString(), request);
    const auto summary = result[1].toMap();
    QCOMPARE(summary.value("state").toString(), QStringLiteral("ready"));
    QCOMPARE(summary.value("count").toInt(), 1);
    QCOMPARE(summary.value("hosts").toStringList(), QStringList{QStringLiteral("project.example")});
    const auto observations = overview.integrationObservations();
    QVERIFY(observations.value("browserReplyAt").toLongLong() > 0);
    const auto replies = observations.value("browserReplies").toMap();
    QCOMPARE(replies.value("chrome").toString(), QStringLiteral("replied"));
    QCOMPARE(replies.value("chromium").toString(), QStringLiteral("no-endpoint"));
    QCOMPARE(replies.value("firefox").toString(), QStringLiteral("no-endpoint"));
    QCOMPARE(replies.size(), 3);
    const auto projected = QJsonDocument::fromVariant(observations).toJson();
    QVERIFY(!projected.contains("project.example") && !projected.contains("private.example")
        && !projected.contains("unrelated.example") && !projected.contains("hosts") && !projected.contains("count")
        && !projected.contains(request.toUtf8()));
}
#endif

QTEST_GUILESS_MAIN(WorkspaceIntegrationsTest)
#include "workspace_integrations_test.moc"
