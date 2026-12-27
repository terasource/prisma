#include "agent/panel_agent_control.h"
#include "agent/mcp_bridge_command.h"
#include <QFile>
#include <QDir>
#include <QElapsedTimer>
#include <QJsonDocument>
#include <QJsonArray>
#include <QLocalSocket>
#include <QTemporaryDir>
#include <QTest>

namespace {
QJsonObject request(const QString &endpoint, const QByteArray &bytes)
{
    QLocalSocket socket;
    socket.connectToServer(endpoint);
    QElapsedTimer timer; timer.start();
    while (socket.state() == QLocalSocket::ConnectingState && timer.elapsed() < 1000) QTest::qWait(1);
    if (socket.state() != QLocalSocket::ConnectedState) return {};
    socket.write(bytes + '\n');
    QByteArray data;
    while (timer.elapsed() < 2000) {
        QTest::qWait(1);
        data += socket.readAll();
        if (socket.state() == QLocalSocket::UnconnectedState) break;
    }
    return QJsonDocument::fromJson(data).object();
}
QByteArray theme(const QByteArray &id)
{
    return R"({"version":1,"id":"request","method":"preview","params":{"action":"theme.select","arguments":{"themeId":")" + id + R"("}}})";
}
}
class PanelAgentControlTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void bridgeDiscovery() {
        // File metadata only: does not call enable(), execute Node or open a listener.
        QTemporaryDir root;
        QVERIFY(root.isValid());
        const auto appBin = root.filePath("app bin");
        const auto nodeBin = root.filePath("node's bin");
        QVERIFY(QDir().mkpath(appBin));
        QVERIFY(QDir().mkpath(nodeBin));
        const auto node = QDir(nodeBin).filePath("node");
        const auto helper = QDir(appBin).filePath("prizma-local-mcp");
        const auto fakeExecutable = [](const QString &path) {
            QFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write("not executed") == 12
                && file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
        };
        QCOMPARE(McpBridgeCommand::discover(appBin, {nodeBin}).status(), QString("missing-node"));
        QVERIFY(fakeExecutable(node));
        QCOMPARE(McpBridgeCommand::discover(appBin, {nodeBin}).status(), QString("missing-helper"));
        QVERIFY(fakeExecutable(helper));
        const auto discovered = McpBridgeCommand::discover(appBin, {nodeBin});
        QCOMPARE(discovered.status(), QString("available"));
        const auto endpoint = root.filePath("control's.sock");
        QCOMPARE(discovered.command(endpoint), McpBridgeCommand::quoted(node) + " "
                 + McpBridgeCommand::quoted(helper) + " --socket " + McpBridgeCommand::quoted(endpoint));
        QVERIFY(discovered.command("bad\npath").isEmpty());
        QVERIFY(discovered.command("relative.sock").isEmpty());
        QVERIFY(discovered.command("//server/path").isEmpty());
        QVERIFY(QFile::setPermissions(helper, QFileDevice::ReadOwner | QFileDevice::WriteOwner));
        QCOMPARE(McpBridgeCommand::discover(appBin, {nodeBin}).status(), QString("missing-helper"));
    }
    void sessionLifecycle() {
        QTemporaryDir root;
        QVERIFY(root.isValid());
        PanelAgentControl unsupported(false, root.path());
        QVERIFY(!unsupported.enable());
        QVERIFY(!unsupported.enabled());
        PanelAgentControl control(true, root.path());
        QVERIFY(!control.enabled());
        QVERIFY(control.command().isEmpty());
        control.setBlocked(true);
        QVERIFY(!control.enable());
        control.setBlocked(false);
        QVERIFY(!control.enabled()); // Leaving privacy does not opt in again.
        QVERIFY(control.enable());
        const auto first = control.endpointForTest();
        QVERIFY(!first.isEmpty());
        QCOMPARE(control.socketPath(), first);
        if (control.bridgeStatus() == "available") QVERIFY(control.command().contains(first));
        else QVERIFY(control.command().isEmpty()); // source trees still expose endpoint only after opt-in.
        control.setBlocked(true);
        QVERIFY(!control.enabled());
        QVERIFY(control.command().isEmpty());
        QVERIFY(control.socketPath().isEmpty());
        QVERIFY(request(first, theme("aksam")).isEmpty());
        control.setBlocked(false);
        QVERIFY(!control.enabled());
        QVERIFY(control.enable());
        QVERIFY(control.endpointForTest() != first);
        control.disable();
        QVERIFY(!control.enabled());
    }
    void fileRuleReviewCannotCrossAcknowledge() {
        QTemporaryDir root;
        PanelAgentControl control(true, root.path());
        QVERIFY(control.enable());
        const auto endpoint = control.endpointForTest();
        const QByteArray rule = R"({"version":1,"id":"request","method":"preview","params":{"action":"file-rule.prepare","arguments":{"extension":"pdf"}}})";
        int count = 0;
        bool correct = false;
        connect(&control, &PanelAgentControl::fileRulePreviewRequested, this, [&](const QString &extension) {
            ++count;
            QCOMPARE(extension, QString("pdf"));
            control.acknowledgePreview(extension);
            control.acknowledgeTodayPreview(extension);
            control.acknowledgeFileRulePreview("png");
            if (correct) control.acknowledgeFileRulePreview(extension);
        });
        QCOMPARE(request(endpoint, rule).value("error").toString(), QString("preview_unsupported"));
        correct = true;
        QCOMPARE(request(endpoint, rule).value("result").toObject().value("status").toString(), QString("review-prepared"));
        auto inject = rule; inject.replace("\"pdf\"", "\"pdf\",\"groupId\":\"g1\"");
        QCOMPARE(request(endpoint, inject).value("error").toString(), QString("invalid_request"));
        QCOMPARE(count, 2);
    }
    void todayReviewCannotCrossAcknowledge() {
        QTemporaryDir root;
        PanelAgentControl control(true, root.path());
        QVERIFY(control.enable());
        const auto endpoint = control.endpointForTest();
        QByteArray today = R"({"version":1,"id":"request","method":"preview","params":{"action":"today.place","arguments":{"side":"off"}}})";
        int requested = 0;
        bool correct = false;
        connect(&control, &PanelAgentControl::todayPreviewRequested, this, [&](const QString &side) {
            ++requested;
            QCOMPARE(side, QString("off"));
            control.acknowledgePreview(side);
            control.acknowledgeTodayPreview("right");
            if (correct) control.acknowledgeTodayPreview(side);
        });
        QCOMPARE(request(endpoint, today).value("error").toString(), QString("preview_unsupported"));
        correct = true;
        QCOMPARE(request(endpoint, today).value("result").toObject().value("status").toString(), QString("review-prepared"));
        QCOMPARE(requested, 2);
        auto bad = today; bad.replace("off","/private/path");
        QCOMPARE(request(endpoint, bad).value("error").toString(), QString("invalid_request"));
        QCOMPARE(requested, 2);
    }
    void dockClockReviewExactAndCannotCrossAcknowledge() {
        QTemporaryDir root;
        PanelAgentControl control(true, root.path());
        QVERIFY(!control.enabled());
        QVERIFY(control.enable());
        const auto endpoint = control.endpointForTest();
        const QByteArray clock = R"({"version":1,"id":"request","method":"preview","params":{"action":"dock-clock.prepare","arguments":{"side":"left"}}})";
        const auto caps = request(endpoint, R"({"version":1,"id":"request","method":"capabilities","params":{}})").value("result").toObject();
        QVERIFY(caps.value("actions").toArray().contains("dock-clock.prepare"));
        QCOMPARE(caps.value("apply").toBool(), false);
        QCOMPARE(caps.value("undo").toBool(), false);
        int requests = 0;
        bool accept = false;
        connect(&control, &PanelAgentControl::dockClockPreviewRequested, this, [&](const QString &side) {
            ++requests;
            QCOMPARE(side, QString("left"));
            control.acknowledgeTodayPreview(side);
            control.acknowledgePreview(side);
            control.acknowledgeFileRulePreview(side);
            control.acknowledgeDockClockPreview("right");
            if (accept) control.acknowledgeDockClockPreview(side);
        });
        control.acknowledgeDockClockPreview("left");
        QCOMPARE(request(endpoint, clock).value("error").toString(), QString("preview_unsupported"));
        accept = true;
        const auto result = request(endpoint, clock).value("result").toObject();
        QCOMPARE(result.value("status").toString(), QString("review-prepared"));
        QCOMPARE(result.value("executable").toBool(), false);
        QCOMPARE(result.size(), 4);
        auto bad = clock; bad.replace("left", "off");
        QCOMPARE(request(endpoint, bad).value("error").toString(), QString("invalid_request"));
        bad = clock; bad.replace("\"left\"", "\"left\",\"outputId\":\"screen\"");
        QCOMPARE(request(endpoint, bad).value("error").toString(), QString("invalid_request"));
        QCOMPARE(request(endpoint, R"({"version":1,"id":"request","method":"undo","params":{"token":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}})").value("error").toString(), QString("unsupported_method"));
        QCOMPARE(requests, 2);
        control.setBlocked(true);
        QVERIFY(!control.enabled());
        QVERIFY(request(endpoint, clock).isEmpty());
    }
    void onlyTrustedUiCanAcknowledge() {
        QTemporaryDir root;
        PanelAgentControl control(true, root.path());
        QVERIFY(control.enable());
        const auto endpoint = control.endpointForTest();
        bool busy = false;
        int requested = 0;
        QString candidate;
        connect(&control, &PanelAgentControl::previewRequested, this, [&](const QString &id) {
            ++requested;
            if (!busy && id == "aksam") { candidate = id; control.acknowledgePreview(id); busy = true; }
        });
        auto caps = request(endpoint, R"({"version":1,"id":"request","method":"capabilities","params":{}})").value("result").toObject();
        QCOMPARE(caps.value("mode").toString(), QString("local-preview"));
        QCOMPARE(caps.value("apply").toBool(), false);
        control.acknowledgePreview("unknown"); // Unsolicited acknowledgement is ignored.
        QCOMPARE(request(endpoint, theme("unknown")).value("error").toString(), QString("preview_unsupported"));
        QCOMPARE(request(endpoint, theme("aksam")).value("result").toObject().value("status").toString(), QString("review-prepared"));
        QCOMPARE(candidate, QString("aksam"));
        QCOMPARE(request(endpoint, theme("aksam")).value("error").toString(), QString("preview_unsupported"));
        QCOMPARE(requested, 3);
        QCOMPARE(request(endpoint, R"({"version":1,"id":"request","method":"preview","params":{"action":"group.create","arguments":{"name":"Work"}}})").value("error").toString(), QString("preview_unsupported"));
        QCOMPARE(request(endpoint, R"({"version":1,"id":"request","method":"apply","params":{"token":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}})").value("error").toString(), QString("unsupported_method"));
        QCOMPARE(requested, 3); // Neither writes nor other actions reach UI.
    }
};
QTEST_GUILESS_MAIN(PanelAgentControlTest)
#include "panel_agent_control_test.moc"
