#include "video_download.h"
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTemporaryDir>
#include <QFile>
#include <QDir>
#include <QTest>
#include <QSslCertificate>
#include <QSslConfiguration>

class FakeReply final : public QNetworkReply {
public:
    FakeReply(const QNetworkRequest &request, QByteArray type, QByteArray payload, int status, qint64 advertised, QObject *parent)
        : QNetworkReply(parent), data(std::move(payload)) {
        setRequest(request);
        setUrl(request.url());
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, status);
        setHeader(QNetworkRequest::ContentTypeHeader, type);
        setHeader(QNetworkRequest::ContentLengthHeader, advertised < 0 ? data.size() : advertised);
        open(QIODevice::ReadOnly);
    }
    void abort() override { setError(OperationCanceledError, "cancelled"); setFinished(true); Q_EMIT finished(); }
    void deliver() { Q_EMIT metaDataChanged(); if (isFinished()) return; Q_EMIT readyRead(); if (isFinished()) return; setFinished(true); Q_EMIT finished(); }
    qint64 bytesAvailable() const override { return data.size() - pos + QNetworkReply::bytesAvailable(); }
protected:
    qint64 readData(char *out, qint64 max) override {
        const qint64 n = qMin(max, qint64(data.size()) - pos);
        if (!n) return -1;
        memcpy(out, data.constData() + pos, size_t(n)); pos += n; return n;
    }
private:
    QByteArray data; qint64 pos = 0;
};

class FakeNetwork final : public QNetworkAccessManager {
public:
    FakeReply *reply = nullptr;
    QNetworkRequest last;
    QByteArray type = "video/mp4", payload = QByteArray::fromHex("000000186674797069736f6d0000000069736f6d6d703432");
    int status = 200, calls = 0;
    qint64 advertised = -1;
protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *) override {
        Q_ASSERT(op == GetOperation);
        ++calls; last = request;
        return reply = new FakeReply(request, type, payload, status, advertised, this);
    }
};

class VideoDownloadTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void requiresExplicitConsentAndDirectHttps() {
        QTemporaryDir dir; FakeNetwork net; VideoDownload download(dir.path(), true, &net);
        QVERIFY(!download.start("https://example.com/clip.mp4", false));
        QVERIFY(!download.start("http://example.com/clip.mp4", true));
        QVERIFY(!download.start("https://example.com/watch?v=abc", true));
        QVERIFY(!download.start("https://user:password@example.com/clip.mp4", true));
        QVERIFY(!download.start("https://example.com/audio.mp3", true));
        QCOMPARE(net.calls, 0);
        QCOMPARE(QDir(dir.path()).entryList(QDir::Files | QDir::Hidden).size(), 0);
    }
    void downloadsOnlyExplicitVerifiedVideo() {
        QTemporaryDir dir; FakeNetwork net; VideoDownload download(dir.path(), true, &net);
        QVERIFY(download.start("https://example.com/clip.mp4", true));
        QVERIFY(download.busy());
        QCOMPARE(net.calls, 1);
        QCOMPARE(net.last.attribute(QNetworkRequest::RedirectPolicyAttribute).toInt(), int(QNetworkRequest::ManualRedirectPolicy));
        QCOMPARE(net.last.attribute(QNetworkRequest::CookieLoadControlAttribute).toInt(), int(QNetworkRequest::Manual));
        QVERIFY(!download.start("https://example.com/second.mp4", true));
        net.reply->deliver();
        QVERIFY(!download.busy());
        QCOMPARE(download.progress(), 1.0);
        QFile file(dir.filePath("clip.mp4")); QVERIFY(file.open(QIODevice::ReadOnly)); QCOMPARE(file.readAll(), net.payload);
        QVERIFY(!download.start("https://example.com/clip.mp4", true));
        QCOMPARE(net.calls, 1);
    }
    void refusesWrongResponseAndPartial() {
        QTemporaryDir dir; FakeNetwork net; VideoDownload download(dir.path(), true, &net);
        net.type = "text/html"; QVERIFY(download.start("https://example.com/clip.mp4", true)); net.reply->deliver();
        QVERIFY(!download.busy()); QVERIFY(!QFile::exists(dir.filePath("clip.mp4")));
        net.type = "video/mp4"; net.status = 302; QVERIFY(download.start("https://example.com/clip.mp4", true)); net.reply->deliver();
        QVERIFY(!download.busy()); QVERIFY(!QFile::exists(dir.filePath("clip.mp4")));
        net.status = 200; net.advertised = net.payload.size() + 1; QVERIFY(download.start("https://example.com/clip.mp4", true)); net.reply->deliver();
        QVERIFY(!download.busy()); QVERIFY(!QFile::exists(dir.filePath("clip.mp4")));
        net.advertised = -1; net.payload = "<html>not video</html>"; QVERIFY(download.start("https://example.com/clip.mp4", true)); net.reply->deliver();
        QVERIFY(!download.busy());
        QCOMPARE(QDir(dir.path()).entryList(QDir::Files | QDir::Hidden).size(), 0);
    }
    void cancellationPrivacyAndCollision() {
        QTemporaryDir dir; FakeNetwork net; VideoDownload download(dir.path(), true, &net);
        QVERIFY(download.start("https://example.com/clip.mp4", true));
        download.cancel(); QVERIFY(!download.busy());
        QCOMPARE(QDir(dir.path()).entryList(QDir::Files | QDir::Hidden).size(), 0);
        QVERIFY(download.start("https://example.com/clip.mp4", true));
        download.setBlocked(true); QVERIFY(!download.busy()); QVERIFY(!download.available());
        QVERIFY(!download.start("https://example.com/clip.mp4", true));
        download.setBlocked(false);
        QVERIFY(download.start("https://example.com/clip.mp4", true));
        QFile existing(dir.filePath("clip.mp4")); QVERIFY(existing.open(QIODevice::WriteOnly)); existing.write("existing"); existing.close();
        net.reply->deliver(); QVERIFY(!download.busy());
        QVERIFY(existing.open(QIODevice::ReadOnly)); QCOMPARE(existing.readAll(), QByteArray("existing"));
        QCOMPARE(QDir(dir.path()).entryList(QDir::Files | QDir::Hidden).size(), 1);
    }
    void localTlsVideo() {
        const auto port = qEnvironmentVariable("PRISMA_VIDEO_TLS_PORT");
        const auto certificate = qEnvironmentVariable("PRISMA_VIDEO_TLS_CERT");
        const auto fixture = qEnvironmentVariable("PRISMA_VIDEO_TLS_FIXTURE");
        if (port.isEmpty() || certificate.isEmpty() || fixture.isEmpty()) QSKIP("Optional local TLS fixture");
        const auto certs = QSslCertificate::fromPath(certificate);
        QVERIFY(!certs.isEmpty());
        auto config = QSslConfiguration::defaultConfiguration();
        config.setCaCertificates(certs);
        QSslConfiguration::setDefaultConfiguration(config); // process-local fixture trust, not OS trust
        QTemporaryDir dir;
        VideoDownload download(dir.path(), true);
        QVERIFY(download.start("https://localhost:" + port + "/fixture.mp4", true));
        QTRY_VERIFY_WITH_TIMEOUT(!download.busy(), 10000);
        QCOMPARE(download.progress(), 1.0);
        QFile original(fixture), saved(dir.filePath("fixture.mp4"));
        QVERIFY(original.open(QIODevice::ReadOnly)); QVERIFY(saved.open(QIODevice::ReadOnly));
        QCOMPARE(saved.readAll(), original.readAll());
    }
    void boundsAndDisabled() {
        QTemporaryDir dir; FakeNetwork net; VideoDownload off(dir.path(), false, &net);
        QVERIFY(!off.available()); QVERIFY(!off.start("https://example.com/clip.mp4", true)); QCOMPARE(net.calls, 0);
        VideoDownload on(dir.path(), true, &net); net.advertised = 513LL * 1024 * 1024;
        QVERIFY(on.start("https://example.com/clip.mp4", true)); net.reply->deliver();
        QVERIFY(!on.busy()); QCOMPARE(QDir(dir.path()).entryList(QDir::Files | QDir::Hidden).size(), 0);
    }
};
QTEST_GUILESS_MAIN(VideoDownloadTest)
#include "video_download_test.moc"
