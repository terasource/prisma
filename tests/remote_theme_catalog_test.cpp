#include "remote_theme_catalog.h"
#include <QCoreApplication>
#include <QEventLoop>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTimer>
#include <cstring>

namespace {
void require(bool ok, const char *message) { if (!ok) qFatal("%s", message); }
class Reply final : public QNetworkReply {
public:
    Reply(const QNetworkRequest &request, QByteArray body, int status, int delay, QObject *parent)
        : QNetworkReply(parent), body(std::move(body)) {
        setRequest(request); setUrl(request.url()); setOperation(QNetworkAccessManager::GetOperation);
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, status);
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
        QTimer::singleShot(delay, this, [this] { if (!isFinished()) { Q_EMIT readyRead(); finish(); } });
    }
    void abort() override { if (!isFinished()) { setError(OperationCanceledError, "synthetic detail"); finish(); } }
    qint64 bytesAvailable() const override { return body.size() - offset + QNetworkReply::bytesAvailable(); }
protected:
    qint64 readData(char *target, qint64 count) override {
        const auto n = qMin(count, qint64(body.size()) - offset);
        if (n <= 0) return -1;
        std::memcpy(target, body.constData() + offset, size_t(n)); offset += n; return n;
    }
private:
    void finish() { if (!isFinished()) { setFinished(true); Q_EMIT finished(); } }
    QByteArray body; qint64 offset = 0;
};
class Transport final : public QNetworkAccessManager {
public:
    int requests = 0, status = 200, delay = 0;
    QByteArray body;
    QNetworkRequest last;
protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *out) override {
        require(op == GetOperation && !out, "only GET allowed");
        last = request; ++requests;
        return new Reply(request, body, status, delay, this);
    }
};
void settle(RemoteThemeCatalog &catalog) {
    QEventLoop loop;
    QObject::connect(&catalog, &RemoteThemeCatalog::changed, &loop, [&] { if (catalog.state() != "checking") loop.quit(); });
    QTimer::singleShot(1000, &loop, &QEventLoop::quit);
    if (catalog.state() == "checking") loop.exec();
    require(catalog.state() != "checking", "request must settle");
}
}
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    Transport fake;
    const QUrl source("https://catalog.example.invalid/v1/index.json");
    RemoteThemeCatalog disabled({}, &fake);
    disabled.check();
    require(disabled.state() == "disabled" && fake.requests == 0, "default disabled");
    for (const auto &url : {"http://catalog.example.invalid/index.json", "https://user@catalog.example.invalid/index.json",
                            "https://catalog.example.invalid/index.json?q=secret", "https://127.0.0.1/index.json"}) {
        RemoteThemeCatalog invalid({QUrl(url)}, &fake);
        invalid.check(); require(invalid.state() == "disabled" && fake.requests == 0, "invalid endpoint refused");
    }
    RemoteThemeCatalog catalog({source}, &fake);
    require(catalog.state() == "idle" && fake.requests == 0, "no automatic fetch");
    const QByteArray entry = R"({"id":"community.boreal","name":"Boreal","sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","manifest":"themes/boreal.prizmatheme"})";
    const QByteArray prefix = R"({"format":"prizma-theme-index","version":1,"entries":[)";
    const QByteArray good = prefix + entry + "]}";
    fake.body = good;
    catalog.check(); catalog.check(); settle(catalog);
    require(fake.requests == 1 && fake.last.url() == source && catalog.state() == "ready", "explicit one-shot index GET");
    require(fake.last.attribute(QNetworkRequest::RedirectPolicyAttribute).toInt() == QNetworkRequest::ManualRedirectPolicy
        && fake.last.attribute(QNetworkRequest::CookieLoadControlAttribute).toInt() == QNetworkRequest::Manual
        && fake.last.attribute(QNetworkRequest::CookieSaveControlAttribute).toInt() == QNetworkRequest::Manual
        && !fake.last.hasRawHeader("Authorization"), "anonymous request policy");
    auto preview = catalog.entries();
    require(preview.size() == 1 && preview[0].toMap().value("id") == "community.boreal"
        && preview[0].toMap().value("name") == "Boreal" && preview[0].toMap().size() == 2,
        "preview contains only inert ID and name, not fetched manifests or links");
    auto reject = [&](QByteArray body) {
        fake.body = body; catalog.check(); settle(catalog);
        require(catalog.state() == "error" && catalog.errorKind() == "metadata" && catalog.entries().isEmpty(), "invalid index must fail closed");
    };
    for (const auto &path : {"https://other.invalid/a.prizmatheme", "//other.invalid/a.prizmatheme", "../a.prizmatheme",
        "themes/../a.prizmatheme", "/a.prizmatheme", "themes/%2e%2e/a.prizmatheme", "a.prizmatheme?x=1",
        "a.prizmatheme#fragment", "themes//a.prizmatheme", "a.js"}) {
        auto changed = entry; changed.replace("themes/boreal.prizmatheme", path);
        reject(prefix + changed + "]}");
    }
    reject(prefix + entry + "," + entry + "]}");
    for (const auto &bad : {QByteArray("unknown"), QByteArray("community.Boreal"), QByteArray("community.")}) {
        auto changed = entry; changed.replace("community.boreal", bad); reject(prefix + changed + "]}");
    }
    auto badHash = entry; badHash.replace(QByteArray(64, 'a'), QByteArray(64, 'z')); reject(prefix + badHash + "]}");
    auto badName = entry; badName.replace("Boreal", "<b>bad</b>"); reject(prefix + badName + "]}");
    auto badVersion = good; badVersion.replace("\"version\":1", "\"version\":2"); reject(badVersion);
    auto extra = entry; extra.chop(1); extra += R"(,"code":"bad"})"; reject(prefix + extra + "]}");
    reject(QByteArray(65537, 'x'));
    QByteArray many = prefix;
    for (int i=0; i<65; ++i) { auto changed = entry; changed.replace("community.boreal", "community.boreal-" + QByteArray::number(i));
        changed.replace("boreal.prizmatheme", "boreal-" + QByteArray::number(i) + ".prizmatheme"); if (i) many += ','; many += changed; }
    reject(many + "]}");
    fake.body = good; fake.status = 302; catalog.check(); settle(catalog);
    require(catalog.errorKind() == "redirect" && catalog.entries().isEmpty(), "redirect refused");
    fake.status = 200; fake.delay = 500;
    RemoteThemeCatalog timeout({source, 25}, &fake); timeout.check(); settle(timeout);
    require(timeout.errorKind() == "timeout" && timeout.entries().isEmpty(), "deadline enforced");
    fake.delay = 500; catalog.check(); catalog.clear(); settle(catalog);
    require(catalog.state() == "idle" && catalog.entries().isEmpty(), "privacy clear aborts request");
    qInfo("Remote catalog metadata fixtures passed; no real network used.");
}
