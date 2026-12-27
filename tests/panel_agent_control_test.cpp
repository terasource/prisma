#include "agent/panel_agent_control.h"
#include <QElapsedTimer>
#include <QJsonDocument>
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
        QVERIFY(control.command().contains(first));
        control.setBlocked(true);
        QVERIFY(!control.enabled());
        QVERIFY(control.command().isEmpty());
        QVERIFY(request(first, theme("aksam")).isEmpty());
        control.setBlocked(false);
        QVERIFY(!control.enabled());
        QVERIFY(control.enable());
        QVERIFY(control.endpointForTest() != first);
        control.disable();
        QVERIFY(!control.enabled());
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
