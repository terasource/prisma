#include "notch_tools.h"
#include "stash_preview.h"
#include <QPdfWriter>
#include <QPainter>
#include "capture_transaction.h"
#include <QImage>

#include <QClipboard>
#include <QCryptographicHash>
#include <QGuiApplication>
#include <QFile>
#include <QMimeData>
#include <QSettings>
#include <QTemporaryDir>
#include <QThreadPool>
#include <QSaveFile>
#include <QTest>
#include <QVariantMap>

class NotchPrivacyShelfTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_settings.isValid());
        QCoreApplication::setOrganizationName("PrizmaTests");
        QCoreApplication::setApplicationName("NotchPrivacyShelf");
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, m_settings.path());
    }

    void captureTransactionsInvalidateAcrossPrivacyTransitions()
    {
        CaptureEpoch guard;
        const auto first = guard.begin();
        QVERIFY(guard.allows(first, true));
        QVERIFY(!guard.allows(first, false));
        guard.invalidate(); // private or presentation mode entered
        QVERIFY(!guard.allows(first, true)); // later exit must not revive queued start/finish
        const auto second = guard.begin();
        QVERIFY(guard.allows(second, true));
        QVERIFY(!guard.allows(first, true));
        guard.invalidate();
        QVERIFY(!guard.allows(second, true)); // same gate is used for deferred recording
    }

    void screenshotStagePromotesOnlyFreshOwnedFiles()
    {
        QTemporaryDir output;
        QVERIFY(output.isValid());
        ScreenshotStage stage;
        QVERIFY(stage.isValid());
        const auto pending = stage.path();
        QImage fixture(12, 8, QImage::Format_ARGB32);
        fixture.fill(Qt::blue);
        QVERIFY(fixture.save(pending, "PNG"));
        const auto existing = output.filePath("Prizma_fixture.png");
        QFile original(existing);
        QVERIFY(original.open(QIODevice::WriteOnly));
        QCOMPARE(original.write("preserve"), qint64(8));
        original.close();
        CaptureEpoch guard;
        const auto rejected = guard.begin();
        guard.invalidate();
        QVERIFY(stage.promote(guard, rejected, true, output.path(), "Prizma_fixture.png").isEmpty());
        QCOMPARE(QDir(output.path()).entryList(QDir::Files).size(), 1);
        QVERIFY(stage.discard());
        QVERIFY(!QFile::exists(pending));

        ScreenshotStage accepted;
        QVERIFY(accepted.isValid());
        QVERIFY(fixture.save(accepted.path(), "PNG"));
        const auto next = guard.begin();
        QVERIFY(guard.allows(next, true));
        const auto promoted = accepted.promote(guard, next, true, output.path(), "Prizma_fixture.png");
        QVERIFY(promoted.isLocalFile());
        QVERIFY(promoted.toLocalFile() != existing);
        QCOMPARE(QImage(promoted.toLocalFile()).convertToFormat(fixture.format()), fixture);
        QVERIFY(original.open(QIODevice::ReadOnly));
        QCOMPARE(original.readAll(), QByteArray("preserve"));
        QVERIFY(accepted.discard());
        QVERIFY(QFile::exists(promoted.toLocalFile()));
    }

    void expiresAndRespectsCutoff()
    {
        qint64 now = 0;
        NotchTools tools(nullptr, [&] { return now; });
        tools.setClipboardRetentionMinutes(1);
        tools.setClipboardEnabled(true);
        auto *clipboard = QGuiApplication::clipboard();
        clipboard->setText("temporary secret");
        QCOMPARE(tools.clipboardEntries().size(), 1);
        const auto id = tools.clipboardEntries().first().toMap().value("id").toString();
        now = 59999;
        QCOMPARE(tools.clipboardEntries().size(), 1);
        now = 60000;
        QVERIFY(tools.clipboardEntries().isEmpty());
        clipboard->setText("replacement");
        QVERIFY(!tools.restoreClipboard(id));
        QCOMPARE(clipboard->text(), QString("replacement"));
        tools.setClipboardPrivate(true);
        QVERIFY(tools.clipboardEntries().isEmpty());
        clipboard->setText("private");
        tools.collectClipboard();
        QVERIFY(tools.clipboardEntries().isEmpty());
        tools.setClipboardPrivate(false);
        QVERIFY(tools.clipboardEntries().isEmpty());
        QCOMPARE(clipboard->text(), QString("private"));
    }

    void projectShelvesAreSeparatedAndPrivate()
    {
        const QString first = "/one/prizma", second = "/two/prizma";
        QString id;
        {
            NotchTools tools;
            QVERIFY(tools.addProjectShelfItem(first, "command", "printf never-executed"));
            QVERIFY(!tools.addProjectShelfItem(first, "link", "file:///etc/passwd"));
            QVERIFY(!tools.addProjectShelfItem(first, "link", "https://user:secret@example.com"));
            QVERIFY(!tools.addProjectShelfItem(first, "file", "relative.txt"));
            QVERIFY(!tools.addProjectShelfItem("relative", "note", "foo"));
            QVERIFY(tools.projectShelf(second).isEmpty());
            QVERIFY(tools.shelfEntries().isEmpty());

            const auto rows = tools.projectShelf(first);
            QCOMPARE(rows.size(), 1);
            id = rows.first().toMap().value("id").toString();
            QVERIFY(tools.useProjectShelfItem(first, id));
            QCOMPARE(QGuiApplication::clipboard()->text(), QString("printf never-executed"));
            QVERIFY(tools.saveSnippet("<b>literal</b>"));
            tools.setPresentationMode(true);
            QVERIFY(tools.projectShelf(first).isEmpty());
            QVERIFY(tools.snippets().isEmpty());
            QVERIFY(!tools.useProjectShelfItem(first, id));
            QVERIFY(!tools.addProjectShelfItem(first, "note", "hidden"));
            tools.setPresentationMode(false);
            QCOMPARE(tools.projectShelf(first).size(), 1);
        }
        NotchTools tools;
        QCOMPARE(tools.projectShelf(first).size(), 1);
        QVERIFY(tools.projectShelf(second).isEmpty());
        tools.removeProjectShelfItem(first, id);
        QVERIFY(tools.projectShelf(first).isEmpty());
    }

    void stashBatchCopiesOnlyValidatedReferencesAtomically()
    {
        QTemporaryDir files;
        QVERIFY(files.isValid());
        const auto create = [&](const QString &name) {
            QFile file(files.filePath(name));
            if (!file.open(QIODevice::WriteOnly)) return QUrl();
            file.write("synthetic bytes"); file.close();
            return QUrl::fromLocalFile(file.fileName());
        };
        const auto first = create("first.txt");
        const auto second = create("second with spaces.txt");
        QVERIFY(!first.isEmpty() && !second.isEmpty());
        qint64 now = 0;
        NotchTools tools(nullptr, [&] { return now; });
        QCOMPARE(tools.addStashFiles({first, second}), 2);
        const auto rows = tools.stashEntries();
        const auto one = rows.at(0).toMap().value("id").toString();
        const auto two = rows.at(1).toMap().value("id").toString();
        auto *clipboard = QGuiApplication::clipboard();
        clipboard->setText("sentinel");
        QVERIFY(!tools.copyStashEntries({}));
        QVERIFY(!tools.copyStashEntries({one, one}));
        QVERIFY(!tools.copyStashEntries({one, "unknown"}));
        QVERIFY(!tools.copyStashEntries(QList<QString>(25, one)));
        QCOMPARE(clipboard->text(), QString("sentinel"));
        QVERIFY(tools.copyStashEntries({two, one}));
        QCOMPARE(clipboard->mimeData()->urls(), QList<QUrl>({second, first}));
        QVERIFY(!clipboard->mimeData()->hasImage());
        QVERIFY(QFile::exists(first.toLocalFile()) && QFile::exists(second.toLocalFile()));

        // A pinned item remains eligible, but an expired member invalidates the entire package.
        QVERIFY(tools.keepStashEntry(one, true));
        now = 600000;
        QVERIFY(!tools.copyStashEntries({one, two}));
        QCOMPARE(clipboard->mimeData()->urls(), QList<QUrl>({second, first}));
        QVERIFY(tools.copyStashEntry(one));
        QCOMPARE(clipboard->mimeData()->urls(), QList<QUrl>{first});
        tools.setClipboardPrivate(true);
        QVERIFY(!tools.copyStashEntries({one}));
        tools.setClipboardPrivate(false);
        QCOMPARE(clipboard->mimeData()->urls(), QList<QUrl>{first});
        QCOMPARE(tools.addStashFiles({first, second}), 2);
        const auto fresh = tools.stashEntries().first().toMap().value("id").toString();
        tools.setPresentationMode(true);
        QVERIFY(!tools.copyStashEntries({fresh}));
        QCOMPARE(clipboard->mimeData()->urls(), QList<QUrl>{first});
    }

    void stashMetadataAndPreviewAreExplicitBoundedAndPrivate()
    {
        QTemporaryDir files;
        QVERIFY(files.isValid());
        const auto imagePath = files.filePath("fixture.png");
        QImage original(640, 400, QImage::Format_ARGB32);
        original.fill(Qt::blue);
        QVERIFY(original.save(imagePath, "PNG"));
        QFile source(imagePath);
        QVERIFY(source.open(QIODevice::ReadOnly));
        const auto originalBytes = source.readAll();
        source.close();
        QFile fake(files.filePath("fake.png"));
        QVERIFY(fake.open(QIODevice::WriteOnly));
        fake.write("not an image"); fake.close();
        QFile pdf(files.filePath("fixture.pdf"));
        QVERIFY(pdf.open(QIODevice::WriteOnly));
        pdf.write("%PDF-1.7 synthetic fixture"); pdf.close();
        const auto jpegPath = files.filePath("fixture.jpg");
        QVERIFY(original.save(jpegPath, "JPEG"));
        QFile oversized(files.filePath("large.jpg"));
        QVERIFY(oversized.open(QIODevice::WriteOnly));
        QVERIFY(oversized.resize(4 * 1024 * 1024 + 1)); oversized.close();

        NotchTools tools;
        QCOMPARE(tools.addStashFiles({QUrl::fromLocalFile(imagePath), QUrl::fromLocalFile(fake.fileName()),
                                     QUrl::fromLocalFile(pdf.fileName()), QUrl::fromLocalFile(oversized.fileName()),
                                     QUrl::fromLocalFile(jpegPath)}), 5);
        const auto entries = tools.stashEntries();
        const auto id = entries.at(0).toMap().value("id").toString();
        const auto fakeId = entries.at(1).toMap().value("id").toString();
        const auto pdfId = entries.at(2).toMap().value("id").toString();
        const auto largeId = entries.at(3).toMap().value("id").toString();
        const auto jpegId = entries.at(4).toMap().value("id").toString();
        QVERIFY(tools.stashPreview().isEmpty());
        const auto metadata = tools.stashMetadata(id);
        QCOMPARE(metadata.value("name").toString(), QString("fixture.png"));
        QCOMPARE(metadata.value("bytes").toLongLong(), qint64(originalBytes.size()));
        QVERIFY(metadata.value("previewEligible").toBool());
        QVERIFY(!metadata.contains("path"));
        QVERIFY(tools.stashMetadata("unknown").isEmpty());
        QCOMPARE(tools.stashMetadata(pdfId).value("previewEligible").toBool(), StashPreview::pdfAvailable());
        QVERIFY(!tools.stashMetadata(largeId).value("previewEligible").toBool());
        QVERIFY(tools.stashPreview().isEmpty()); // metadata alone never decodes
        if (StashPreview::pdfAvailable()) {
            QVERIFY(tools.requestStashPreview(pdfId));
            QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
            QCOMPARE(tools.stashPreview().value("state").toString(), QString("unsupported"));
        } else {
            QVERIFY(!tools.requestStashPreview(pdfId));
        }
        QVERIFY(!tools.requestStashPreview(largeId));
        QVERIFY(tools.requestStashPreview(fakeId));
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QCOMPARE(tools.stashPreview().value("state").toString(), QString("unsupported"));
        QVERIFY(!tools.stashPreview().contains("image"));

        QVERIFY(tools.requestStashPreview(id));
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QCOMPARE(tools.stashPreview().value("state").toString(), QString("ready"));
        QVERIFY(tools.stashPreview().value("image").toString().startsWith("data:image/png;base64,"));
        QVERIFY(tools.stashPreview().value("width").toInt() <= 320);
        QVERIFY(tools.stashPreview().value("height").toInt() <= 200);
        QVERIFY(source.open(QIODevice::ReadOnly));
        QCOMPARE(source.readAll(), originalBytes);
        source.close();
        QVERIFY(tools.requestStashPreview(jpegId));
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QCOMPARE(tools.stashPreview().value("state").toString(), QString("ready"));
        QCOMPARE(tools.stashPreview().value("originalWidth").toInt(), 640);

        // Enter and leave privacy before the asynchronous completion arrives.
        tools.clearStashPreview();
        QVERIFY(tools.requestStashPreview(id));
        tools.setClipboardPrivate(true);
        QVERIFY(tools.stashPreview().isEmpty());
        QVERIFY(tools.stashMetadata(id).isEmpty());
        tools.setClipboardPrivate(false);
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QVERIFY(tools.stashPreview().isEmpty());
        QVERIFY(!tools.requestStashPreview(id)); // private transition removed the reference
        QCOMPARE(tools.addStashFiles({QUrl::fromLocalFile(imagePath)}), 1);
        const auto nextId = tools.stashEntries().first().toMap().value("id").toString();
        QVERIFY(tools.requestStashPreview(nextId));
        tools.setPresentationMode(true);
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QVERIFY(tools.stashPreview().isEmpty());
        QVERIFY(QFile::exists(imagePath));
    }

    void staleStashPreviewCannotPublishReplacedSource()
    {
        QTemporaryDir files;
        QVERIFY(files.isValid());
        const auto path = files.filePath("replace.png");
        QImage first(32, 24, QImage::Format_ARGB32);
        first.fill(Qt::blue);
        QVERIFY(first.save(path, "PNG"));
        NotchTools tools;
        QCOMPARE(tools.addStashFiles({QUrl::fromLocalFile(path)}), 1);
        const auto id = tools.stashEntries().first().toMap().value("id").toString();
        QVERIFY(tools.requestStashPreview(id));
        // Keep GUI callback pending, but ensure the tiny synthetic decode finished.
        QVERIFY(QThreadPool::globalInstance()->waitForDone(3000));
        QVERIFY(tools.stashPreviewBusy());
        QImage second(49, 31, QImage::Format_ARGB32);
        second.fill(Qt::red);
        QSaveFile replacement(path);
        QVERIFY(replacement.open(QIODevice::WriteOnly));
        QVERIFY(second.save(&replacement, "PNG"));
        QVERIFY(replacement.commit());
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QCOMPARE(tools.stashPreview().value("state").toString(), QString("changed"));
        QVERIFY(!tools.stashPreview().contains("image"));
        QVERIFY(tools.requestStashPreview(id));
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QCOMPARE(tools.stashPreview().value("state").toString(), QString("ready"));
        QCOMPARE(tools.stashPreview().value("originalWidth").toInt(), 49);
        QCOMPARE(QImage(path), second);
    }

    void stashPdfFirstPageIsOptionalAndPrivate()
    {
        // The opt-in verification path must not mistake an unavailable QtPdf
        // installation (quiet CMake fallback) for real decoder coverage.
        const auto expected = qEnvironmentVariable("PRIZMA_VERIFY_EXPECT_PDF");
        if (!expected.isEmpty()) {
            QVERIFY(expected == QStringLiteral("0") || expected == QStringLiteral("1"));
            QCOMPARE(StashPreview::pdfAvailable(), expected == QStringLiteral("1"));
        }
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        const auto path = fixture.filePath("test.pdf");
        {
            QPdfWriter writer(path);
            writer.setResolution(72);
            QPainter painter(&writer);
            QVERIFY(painter.isActive());
            painter.fillRect(QRect(10, 10, 80, 80), Qt::blue);
            QVERIFY(writer.newPage());
            painter.fillRect(QRect(10, 10, 80, 80), Qt::red);
        }
        QFile original(path);
        QVERIFY(original.open(QIODevice::ReadOnly));
        const auto contents = original.readAll();
        original.close();

        NotchTools tools;
        QCOMPARE(tools.addStashFiles({QUrl::fromLocalFile(path)}), 1);
        const auto id = tools.stashEntries().first().toMap().value("id").toString();
        const auto metadata = tools.stashMetadata(id);
        QCOMPARE(metadata.value("suffix").toString(), QString("PDF"));
        QCOMPARE(metadata.value("pdfAvailable").toBool(), StashPreview::pdfAvailable());
        QVERIFY(tools.stashPreview().isEmpty());
        if (!StashPreview::pdfAvailable()) {
            QVERIFY(!metadata.value("previewEligible").toBool());
            QVERIFY(!tools.requestStashPreview(id));
            return;
        }
        QVERIFY(metadata.value("previewEligible").toBool());
        QVERIFY(tools.requestStashPreview(id));
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        const auto result = tools.stashPreview();
        QCOMPARE(result.value("state").toString(), QString("ready"));
        QCOMPARE(result.value("kind").toString(), QString("pdf"));
        QCOMPARE(result.value("pageCount").toInt(), 2);
        QVERIFY(result.value("width").toInt() <= 320 && result.value("height").toInt() <= 200);
        const auto png = QByteArray::fromBase64(result.value("image").toString().section(',', 1).toLatin1());
        const auto thumbnail = QImage::fromData(png, "PNG");
        QVERIFY(!thumbnail.isNull());
        int blue = 0, red = 0;
        for (int y = 0; y < thumbnail.height(); ++y)
            for (int x = 0; x < thumbnail.width(); ++x) {
                const auto c = thumbnail.pixelColor(x, y);
                if (c.blue() > 180 && c.red() < 100) ++blue;
                if (c.red() > 180 && c.blue() < 100) ++red;
            }
        QVERIFY(blue > 0 && red == 0); // Only the first (blue) page is rendered.
        QVERIFY(original.open(QIODevice::ReadOnly));
        QCOMPARE(original.readAll(), contents);
        original.close();

        QVERIFY(tools.requestStashPreview(id));
        tools.setPresentationMode(true);
        tools.setPresentationMode(false);
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QVERIFY(tools.stashPreview().isEmpty());
        QVERIFY(QFile::exists(path));
    }

    void stashProtectedPdfNeverRequestsPassword()
    {
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        // Synthetic PDF 1.4 standard security fixture; known test password
        // fixture-user. No real document or external fixture generator needed.
        const auto protectedPdf = QByteArray::fromBase64(
            "JVBERi0xLjQKJeLjz9MKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMC"
            "BvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5"
            "cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAxMDAgMTAwXSAvUmVzb3VyY2VzIDw8Pj4gL0Nvbn"
            "RlbnRzIDQgMCBSID4+CmVuZG9iago0IDAgb2JqCjw8IC9MZW5ndGggMjYgPj4Kc3RyZWFtCtnLZoxhH56CwpVPaJzd"
            "s60YA2pmvAULGrojCmVuZHN0cmVhbQplbmRvYmoKNSAwIG9iago8PCAvRmlsdGVyIC9TdGFuZGFyZCAvViAxIC9SID"
            "IgL08gPGI4MDhlZWMxYWY0ZjUwNWQyNjc3MTJmNzU2YWUxMDgzNWE2MTUwZjVhMTE3Mjk2ZDU0OWIyZDA3ZWMyZDJj"
            "MDA+IC9VIDw1MzI5MTAzMGRmY2FmZjFlM2IwODBhYTc2YjU2ZjFkMTM0YTE1NDIxNzFmZWRjNjc1MDBjNjNiZDI3Mz"
            "ZhMWIzPiAvUCAtNCA+PgplbmRvYmoKeHJlZgowIDYKMDAwMDAwMDAwMCA2NTUzNSBmIAowMDAwMDAwMDE1IDAwMDAw"
            "IG4gCjAwMDAwMDAwNjQgMDAwMDAgbiAKMDAwMDAwMDEyMSAwMDAwMCBuIAowMDAwMDAwMjI0IDAwMDAwIG4gCjAwMD"
            "AwMDAzMDAgMDAwMDAgbiAKdHJhaWxlcgo8PCAvU2l6ZSA2IC9Sb290IDEgMCBSIC9FbmNyeXB0IDUgMCBSIC9JRCBb"
            "PDcwNzI2OTdhNmQ2MTJkNzQ2NTczNzQyZDcwNjQ2NjIxPjw3MDcyNjk3YTZkNjEyZDc0NjU3Mzc0MmQ3MDY0NjYyMT"
            "5dID4+CnN0YXJ0eHJlZgo0OTUKJSVFT0YK");
        QVERIFY(StashPreview::encryptionMarker(protectedPdf));
        QVERIFY(StashPreview::encryptionMarker("%PDF-1.4\n/Encr#79pt 5 0 R"));
        QVERIFY(!StashPreview::encryptionMarker("%PDF-1.4\n/EncryptedValue"));
        QFile file(fixture.filePath("protected.pdf"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        QCOMPARE(file.write(protectedPdf), qint64(protectedPdf.size()));
        file.close();
        NotchTools tools;
        QCOMPARE(tools.addStashFiles({QUrl::fromLocalFile(file.fileName())}), 1);
        const auto id = tools.stashEntries().first().toMap().value("id").toString();
        if (!StashPreview::pdfAvailable()) {
            QVERIFY(!tools.requestStashPreview(id));
            return;
        }
#ifdef PRIZMA_STASH_PDF
        // Confirm that the fixture is genuinely password-protected, not just
        // a malformed PDF with an encryption-like marker.
        QBuffer verify;
        verify.setData(protectedPdf);
        QVERIFY(verify.open(QIODevice::ReadOnly));
        QPdfDocument protectedDocument;
        protectedDocument.load(&verify);
        QCOMPARE(protectedDocument.error(), QPdfDocument::Error::IncorrectPassword);
#endif
        QVERIFY(tools.requestStashPreview(id));
        QTRY_VERIFY_WITH_TIMEOUT(!tools.stashPreviewBusy(), 3000);
        QCOMPARE(tools.stashPreview().value("state").toString(), QString("protected"));
        QVERIFY(!tools.stashPreview().contains("image"));
    }

    void temporaryStashIsBoundedPrivateAndExpires()
    {
        QTemporaryDir files;
        QVERIFY(files.isValid());
        const auto create = [&](const QString &name) {
            QFile file(files.filePath(name));
            if (!file.open(QIODevice::WriteOnly)) return QUrl();
            file.write("test fixture"); file.close();
            return QUrl::fromLocalFile(file.fileName());
        };
        const QUrl one = create("one with spaces.txt"), two = create("two.txt");
        qint64 now = 0;
        NotchTools tools(nullptr, [&] { return now; });
        QVERIFY(tools.stashEntries().isEmpty());
        QCOMPARE(tools.addStashFiles({one, one, two, QUrl("https://example.com/private.txt"), QUrl::fromLocalFile(files.path())}), 2);
        QCOMPARE(tools.stashEntries().size(), 2);
        const auto rows = tools.stashEntries();
        const auto first = rows.at(0).toMap().value("id").toString();
        const auto second = rows.at(1).toMap().value("id").toString();
        QVERIFY(tools.keepStashEntry(first, true));
        now = 599999;
        QCOMPARE(tools.stashEntries().size(), 2);
        now = 600000;
        QCOMPARE(tools.stashEntries().size(), 1);
        QVERIFY(tools.stashDragUrl(second).isEmpty());
        QCOMPARE(tools.stashDragUrl(first), one);
        QVERIFY(tools.stashDragUri(first).contains("%20"));
        QVERIFY(tools.copyStashEntry(first));
        QCOMPARE(QGuiApplication::clipboard()->mimeData()->urls(), QList<QUrl>{one});
        QVERIFY(tools.keepStashEntry(first, false));
        now += 600000;
        QVERIFY(tools.stashEntries().isEmpty());
        QCOMPARE(tools.addStashFiles({one}), 1);
        tools.setClipboardPrivate(true);
        QVERIFY(tools.stashEntries().isEmpty());
        QCOMPARE(tools.addStashFiles({two}), 0);
        tools.setClipboardPrivate(false);
        QVERIFY(tools.stashEntries().isEmpty());
        QCOMPARE(tools.addStashFiles({two}), 1);
        const auto id = tools.stashEntries().first().toMap().value("id").toString();
        tools.setPresentationMode(true);
        QVERIFY(tools.stashDragUrl(id).isEmpty());
        QVERIFY(!tools.copyStashEntry(id));
        QCOMPARE(tools.addStashFiles({one}), 0);
        tools.setPresentationMode(false);
        QVERIFY(tools.stashEntries().isEmpty());
        QList<QUrl> many;
        for (int i = 0; i < 30; ++i) many.append(create(QString::number(i)));
        QCOMPARE(tools.addStashFiles(many), 24);
        QCOMPARE(tools.stashEntries().size(), 24);
        NotchTools nextRun;
        QVERIFY(nextRun.stashEntries().isEmpty());
        QVERIFY(QFile::exists(one.toLocalFile()));
        tools.clearStash();
        QVERIFY(tools.stashEntries().isEmpty());
        QVERIFY(QFile::exists(two.toLocalFile()));
    }

    void removingHistoryNeverAltersLiveClipboard()
    {
        qint64 now = 0;
        NotchTools tools(nullptr, [&] { return now; });
        tools.setClipboardRetentionMinutes(1);
        tools.setClipboardEnabled(true);
        auto *clipboard = QGuiApplication::clipboard();
        clipboard->setText("pinned fixture");
        const auto pinned = tools.clipboardEntries().first().toMap().value("id").toString();
        QVERIFY(tools.keepClipboardEntry(pinned, true));
        clipboard->setText("live fixture");
        const auto live = tools.clipboardEntries().first().toMap().value("id").toString();
        QVERIFY(tools.removeClipboardEntry(live));
        QCOMPARE(clipboard->text(), QString("live fixture"));
        QCOMPARE(tools.clipboardEntries().size(), 1);
        QVERIFY(!tools.restoreClipboard(live));
        QVERIFY(!tools.removeClipboardEntry(live));
        QVERIFY(tools.removeClipboardEntry(pinned));
        QVERIFY(tools.clipboardEntries().isEmpty());
        QCOMPARE(clipboard->text(), QString("live fixture"));
        clipboard->setText("expiring fixture");
        const auto expiring = tools.clipboardEntries().first().toMap().value("id").toString();
        now = 60000;
        QVERIFY(!tools.removeClipboardEntry(expiring));
        QCOMPARE(clipboard->text(), QString("expiring fixture"));
        clipboard->setText("privacy fixture");
        const auto privacy = tools.clipboardEntries().first().toMap().value("id").toString();
        tools.setClipboardPrivate(true);
        QVERIFY(!tools.removeClipboardEntry(privacy));
        QCOMPARE(clipboard->text(), QString("privacy fixture"));
        tools.setClipboardPrivate(false);
        QVERIFY(tools.clipboardEntries().isEmpty());
    }

    void portableClipboardKeepsTypedFileMimeAndSessionPins()
    {
        qint64 now = 0;
        NotchTools tools(nullptr, [&] { return now; });
        tools.setClipboardRetentionMinutes(1);
        tools.setClipboardEnabled(true);
        auto *clipboard = QGuiApplication::clipboard();
        clipboard->setText("#00aabb");
        QCOMPARE(tools.clipboardEntries().first().toMap().value("kind").toString(), QString("color"));
        clipboard->setText("https://example.com/");
        QCOMPARE(tools.clipboardEntries().first().toMap().value("kind").toString(), QString("link"));
        const QList<QUrl> urls{QUrl::fromLocalFile("/synthetic/first example.txt"), QUrl::fromLocalFile("/synthetic/second.txt")};
        auto *files = new QMimeData; files->setUrls(urls);
        clipboard->setMimeData(files);
        auto row = tools.clipboardEntries().first().toMap();
        QCOMPARE(row.value("kind").toString(), QString("path"));
        QCOMPARE(row.value("fileCount").toInt(), 2);
        const auto fileId = row.value("id").toString();
        QVERIFY(tools.keepClipboardEntry(fileId, true));
        QVERIFY(tools.clipboardEntries().first().toMap().value("kept").toBool());
        now = 60000;
        QCOMPARE(tools.clipboardEntries().size(), 1);
        QVERIFY(tools.restoreClipboard(fileId));
        QCOMPARE(clipboard->mimeData()->urls(), urls);
        QVERIFY(tools.keepClipboardEntry(fileId, false));
        now = 120000;
        QVERIFY(tools.clipboardEntries().isEmpty());
        clipboard->setText("#ff00ff");
        const auto colorId = tools.clipboardEntries().first().toMap().value("id").toString();
        QVERIFY(tools.keepClipboardEntry(colorId, true));
        tools.setClipboardPrivate(true);
        QVERIFY(tools.clipboardEntries().isEmpty());
        QVERIFY(!tools.keepClipboardEntry(colorId, true));
        QVERIFY(!tools.restoreClipboard(colorId));
        tools.setClipboardPrivate(false);
        QVERIFY(tools.clipboardEntries().isEmpty());
        auto *secret = new QMimeData;
        secret->setText("fixture credential");
        secret->setData("x-kde-passwordManagerHint", "secret");
        clipboard->setMimeData(secret);
        QVERIFY(tools.clipboardEntries().isEmpty());
        for (int i = 0; i < 30; ++i) {
            clipboard->setText("pinned fixture " + QString::number(i));
            QVERIFY(tools.keepClipboardEntry(tools.clipboardEntries().first().toMap().value("id").toString(), true));
        }
        clipboard->setText("overflow fixture");
        QCOMPARE(tools.clipboardEntries().size(), 30);
        for (const auto &item : tools.clipboardEntries()) QVERIFY(item.toMap().value("kept").toBool());
    }

    void malformedStoredShelfRowsAreSkipped()
    {
        const QString project = "/malformed/prizma";
        const auto key = QStringLiteral("notchTools/projectShelves/") +
            QString::fromLatin1(QCryptographicHash::hash(project.toUtf8(), QCryptographicHash::Sha256).toHex());
        const QString id = "{2a1dcd81-2fbd-4a64-b826-ef1392d33187}";
        QSettings().setValue(key, QVariantList{
            QVariantMap{{"id", id}, {"kind", "link"}, {"path", "javascript:alert(1)"}},
            QVariantMap{{"id", id}, {"kind", "file"}, {"path", "relative"}},
            QVariantMap{{"id", "bad"}, {"kind", "note"}, {"path", "hidden"}}
        });
        NotchTools tools;
        QVERIFY(tools.projectShelf(project).isEmpty());
        QVERIFY(!tools.useProjectShelfItem(project, id));
    }

private:
    QTemporaryDir m_settings;
};

QTEST_MAIN(NotchPrivacyShelfTest)
#include "notch_privacy_shelf_test.moc"
