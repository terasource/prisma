#include "release_updates.h"
#include <QCoreApplication>
#include <QDesktopServices>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTimer>
#include <QEventLoop>
#include <cstring>
#include <cstdlib>

class UrlCapture final : public QObject {
    Q_OBJECT
public:
    QUrl received;
public Q_SLOTS:
    void capture(const QUrl &url) { received = url; }
};
namespace {
void require(bool condition, const char *message) { if (!condition) qFatal("%s", message); }
class Reply final : public QNetworkReply {
public:
    Reply(const QNetworkRequest &request, QByteArray bytes, int status, QObject *parent)
        : QNetworkReply(parent), payload(std::move(bytes)) {
        setRequest(request); setUrl(request.url()); setOperation(QNetworkAccessManager::GetOperation);
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, status);
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
        QTimer::singleShot(0, this, [this] { if (!isFinished()) { Q_EMIT readyRead(); complete(); } });
    }
    void abort() override { if (!isFinished()) { setError(OperationCanceledError, "cancelled"); complete(); } }
    qint64 bytesAvailable() const override { return payload.size() - offset + QNetworkReply::bytesAvailable(); }
protected:
    qint64 readData(char *target, qint64 max) override {
        const auto n = qMin(max, qint64(payload.size()) - offset);
        if (n <= 0) return -1;
        std::memcpy(target, payload.constData() + offset, size_t(n)); offset += n; return n;
    }
private:
    void complete() { if (!isFinished()) { setFinished(true); Q_EMIT finished(); } }
    QByteArray payload; qint64 offset = 0;
};
class FakeManager final : public QNetworkAccessManager {
public:
    QByteArray payload; int status = 200, requests = 0;
    QNetworkRequest last;
protected:
    QNetworkReply *createRequest(Operation operation, const QNetworkRequest &request, QIODevice *out) override {
        require(operation == GetOperation && !out, "only anonymous GET may be used");
        ++requests; last = request; return new Reply(request, payload, status, this);
    }
};
void settle(ReleaseUpdates &service) {
    QEventLoop loop;
    QObject::connect(&service, &ReleaseUpdates::changed, &loop, [&] { if (service.state() != "checking") loop.quit(); });
    QTimer::singleShot(1000, &loop, &QEventLoop::quit);
    if (service.state() == "checking") loop.exec();
    require(service.state() != "checking", "request did not finish");
}
}
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    FakeManager manager;
    UrlCapture browser;
    QDesktopServices::setUrlHandler("https", &browser, "capture");
    const QUrl manifest("https://release.example.invalid/channel.json"), page("https://release.example.invalid/releases");
    ReleaseUpdates disabled({}, &manager);
    disabled.check(); require(manager.requests == 0 && disabled.state() == "disabled", "default must never request");
    ReleaseUpdates invalid({"1.2.3", QUrl("http://release.example.invalid/channel.json"), page}, &manager);
    invalid.check(); require(manager.requests == 0 && invalid.state() == "disabled", "non-HTTPS source must be disabled");
    ReleaseUpdates secret({"1.2.3", QUrl("https://user:pass@release.example.invalid/channel.json"), page}, &manager);
    secret.check(); require(manager.requests == 0 && secret.state() == "disabled", "credentialed source must be disabled");
    ReleaseUpdates updates({"1.2.9", manifest, page}, &manager);
    require(updates.state() == "idle" && manager.requests == 0, "configured source must not be auto-fetched");
    manager.payload = R"({"schema":1,"version":"1.2.10","notes":"Bug fixes <b>plain</b>","url":"https://bad.invalid/exe"})";
    updates.check(); updates.check(); settle(updates);
    require(manager.requests == 1 && manager.last.url() == manifest, "at most one request to configured source");
    require(manager.last.attribute(QNetworkRequest::RedirectPolicyAttribute).toInt() == QNetworkRequest::ManualRedirectPolicy, "redirect policy must be manual");
    require(manager.last.attribute(QNetworkRequest::CookieLoadControlAttribute).toInt() == QNetworkRequest::Manual, "cookies must not be loaded");
    require(manager.last.attribute(QNetworkRequest::CookieSaveControlAttribute).toInt() == QNetworkRequest::Manual, "cookies must not be saved");
    require(!manager.last.hasRawHeader("Authorization") && !manager.last.hasRawHeader("Cookie"), "no identity headers");
    require(updates.state() == "available" && updates.latestVersion() == "1.2.10", "numeric compare, not lexical");
    require(updates.notes() == "Bug fixes <b>plain</b>" && updates.releasePage() == page, "manifest must not control release URL");
    require(browser.received.isEmpty(), "checking must not open browser");
    require(updates.openRelease() && browser.received == page, "explicit click opens only configured page via captured URL handler");
    browser.received.clear();
    manager.payload = R"({"schema":1,"version":"1.2.9"})";
    updates.check(); settle(updates); require(updates.state() == "current" && updates.notes().isEmpty(), "equal version must clear previous info");
    require(!updates.openRelease() && browser.received.isEmpty(), "no release cannot open page");
    manager.payload = R"({"schema":1,"version":"1.1.99"})";
    updates.check(); settle(updates); require(updates.state() == "current", "older version must not notify");
    manager.payload = R"({"schema":1,"version":"9.0.0-beta"})";
    updates.check(); settle(updates); require(updates.state() == "error", "unrecognized channel must fail closed");
    manager.payload = QByteArray(70000, 'x');
    updates.check(); settle(updates); require(updates.state() == "error" && updates.latestVersion().isEmpty(), "oversized data must fail closed");
    manager.status = 302; manager.payload = R"({"schema":1,"version":"9.0.0"})";
    updates.check(); settle(updates); require(updates.state() == "error", "redirect body cannot become release info");
    manager.status = 200; manager.payload = R"({"schema":1,"version":"9.0.0","notes":"\u001bhidden"})";
    updates.check(); settle(updates); require(updates.state() == "error", "control characters rejected");
    manager.payload = R"({"schema":2,"version":"9.0.0"})";
    updates.check(); settle(updates); require(updates.state() == "error", "unknown schema must fail closed");
    QDesktopServices::unsetUrlHandler("https");
    qInfo("Release metadata fixtures passed; no real network or browser opened.");
}

#include "release_updates_test.moc"
