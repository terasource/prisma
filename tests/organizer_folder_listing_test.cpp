#include "organizer_folder_listing.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QVariantMap>

class OrganizerFolderListingTest final : public QObject
{
    Q_OBJECT
    static QUrl folder(const QTemporaryDir &dir)
    {
        return QUrl::fromLocalFile(QFileInfo(dir.path()).canonicalFilePath());
    }
    static QString put(const QTemporaryDir &dir, const QString &name, const QByteArray &bytes = "fixture")
    {
        const auto path = QDir(dir.path()).filePath(name);
        QFile file(path);
        if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size()) return {};
        return path;
    }
    static QVariantMap result(const QSignalSpy &spy)
    {
        return spy.constLast().at(1).toMap();
    }

private Q_SLOTS:
    void immediateOnlyAndRejectsExecutableSymlink()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const auto report = put(dir, "Report & notes.pdf");
        QVERIFY(!report.isEmpty());
        QVERIFY(QDir(dir.path()).mkdir("Project"));
        QVERIFY(!put(dir, "Project/nested.txt").isEmpty());
        QVERIFY(!put(dir, "script.sh").isEmpty());
        QVERIFY(!put(dir, "pretend.exe").isEmpty());
        QVERIFY(!put(dir, ".private.txt").isEmpty());
#ifndef Q_OS_WIN
        const auto exe = put(dir, "executable.txt");
        QVERIFY(QFile::setPermissions(exe, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        QVERIFY(QFile::link(report, QDir(dir.path()).filePath("linked.pdf")));
        QVERIFY(QFile::link(QDir(dir.path()).filePath("Project"), QDir(dir.path()).filePath("linked-dir")));
#endif
        OrganizerFolderListing listing;
        QSignalSpy completed(&listing, &OrganizerFolderListing::completed);
        const auto token = listing.request(folder(dir));
        QVERIFY(!token.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 1, 4000);
        const auto rows = result(completed).value("items").toList();
        QCOMPARE(rows.size(), 2);
        QCOMPARE(result(completed).value("status").toString(), "ok");
        const auto project = rows.first().toMap();
        QCOMPARE(project.value("kind").toString(), "folder");
        QCOMPARE(project.value("name").toString(), "Project");
        QCOMPARE(project.value("size").toLongLong(), -1); // Never enumerate directory sizes.
        const auto file = rows.last().toMap();
        QCOMPARE(file.value("kind").toString(), "file");
        QCOMPARE(file.value("name").toString(), "Report & notes.pdf");
        QCOMPARE(file.value("size").toLongLong(), 7);
        QVERIFY(listing.verify(token, rows));
        // Organizer's canonical encoder escapes characters QUrl may retain.
        auto canonical = file;
        // The review lists canonical folder paths, not the original lexical
        // QTemporaryDir path (e.g. macOS /var vs /private/var).
        canonical["ref"] = file.value("ref").toString().replace("&", "%26");
        QVERIFY(listing.verify(token, {project, canonical}));
        // Preview is not durable authority: any selected entry changed afterwards is stale.
        QVERIFY(!put(dir, "Report & notes.pdf", "changed contents").isEmpty());
        QVERIFY(!listing.verify(token, rows));
        QVERIFY(QFileInfo::exists(report));
        listing.cancel();
        QVERIFY(!listing.verify(token, {project}));
    }

    void explicitOpenRejectsUnknownTypesAndStaleEntries()
    {
        QTemporaryDir dir;
        QVERIFY(!put(dir, "document.PDF").isEmpty());
        QVERIFY(!put(dir, "shortcut.website").isEmpty());
        QVERIFY(!put(dir, "run.desktop").isEmpty());
        QVERIFY(QDir(dir.path()).mkdir("folder.pdf"));
        OrganizerFolderListing listing;
        QSignalSpy completed(&listing, &OrganizerFolderListing::completed);
        const auto token = listing.request(folder(dir));
        QVERIFY(!token.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 1, 4000);
        const auto rows = result(completed).value("items").toList();
        QCOMPARE(rows.size(), 3);
        for (const auto &value : rows) {
            const auto item = value.toMap();
            QCOMPARE(item.value("openable").toBool(), item.value("name").toString() == u"document.PDF");
        }
        const auto ref = [&](const char *name) {
            return QUrl::fromLocalFile(QDir(folder(dir).toLocalFile()).filePath(QString::fromLatin1(name)))
                .toString(QUrl::FullyEncoded);
        };
        QVERIFY(listing.verifyOpen(token, ref("document.PDF")));
        QVERIFY(!listing.verifyOpen(token, ref("shortcut.website")));
        QVERIFY(!listing.verifyOpen(token, ref("run.desktop")));
        QVERIFY(!listing.verifyOpen(token, ref("folder.pdf")));
        QVERIFY(!listing.verifyOpen("stale", ref("document.PDF")));
        QVERIFY(!listing.verifyOpen(token, "file://server/document.PDF"));
#ifndef Q_OS_WIN
        QVERIFY(QFile::setPermissions(QDir(dir.path()).filePath("document.PDF"), QFileDevice::ReadOwner | QFileDevice::ExeOwner));
        QVERIFY(!listing.verifyOpen(token, ref("document.PDF")));
        QVERIFY(QFile::setPermissions(QDir(dir.path()).filePath("document.PDF"), QFileDevice::ReadOwner | QFileDevice::WriteOwner));
#endif
        QVERIFY(!put(dir, "document.PDF", "changed data").isEmpty());
        QVERIFY(!listing.verifyOpen(token, ref("document.PDF")));
        listing.setBlocked(true);
        QVERIFY(!listing.verifyOpen(token, ref("document.PDF")));
    }

    void canonicalReviewRejectsSymlinkParentAliases()
    {
#ifndef Q_OS_WIN
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QDir root(folder(dir).toLocalFile());
        QVERIFY(root.mkdir("real"));
        const auto selected = root.filePath("real");
        const auto alias = root.filePath("alias");
        QVERIFY(QFile::link(selected, alias));
        QVERIFY(QFileInfo(alias).isSymLink());
        {
            QFile file(QDir(selected).filePath("document.pdf"));
            QVERIFY(file.open(QIODevice::WriteOnly));
            QCOMPARE(file.write("fixture"), 7);
        }
        OrganizerFolderListing listing;
        QSignalSpy completed(&listing, &OrganizerFolderListing::completed);
        // An alias is never authorized merely because it resolves to a local
        // directory. Only an explicitly selected canonical path may be listed.
        const auto aliasToken = listing.request(QUrl::fromLocalFile(alias));
        QVERIFY(!aliasToken.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 1, 4000);
        QCOMPARE(result(completed).value("status").toString(), "invalid-folder");
        QVERIFY(result(completed).value("items").toList().isEmpty());

        const auto token = listing.request(QUrl::fromLocalFile(selected));
        QVERIFY(!token.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 2, 4000);
        const auto rows = result(completed).value("items").toList();
        QCOMPARE(rows.size(), 1);
        const auto reviewed = rows.first().toMap();
        const auto ref = reviewed.value("ref").toString();
        QVERIFY(listing.verify(token, rows));
        QVERIFY(listing.verifyOpen(token, ref));

        auto aliased = reviewed;
        const auto aliasRef = QUrl::fromLocalFile(QDir(alias).filePath("document.pdf"))
            .toString(QUrl::FullyEncoded);
        aliased["ref"] = aliasRef;
        QVERIFY(!listing.verify(token, {aliased}));
        QVERIFY(!listing.verifyOpen(token, aliasRef));
#else
        QSKIP("POSIX directory symlink fixture; QFile::link uses shortcuts on Windows");
#endif
    }

    void previouslyVisitedChildIsRevalidatedBeforeForwardRead()
    {
#ifndef Q_OS_WIN
        QTemporaryDir dir, outside;
        QVERIFY(dir.isValid() && outside.isValid());
        QDir root(folder(dir).toLocalFile());
        QVERIFY(root.mkdir("Child"));
        const auto child = root.filePath("Child");
        const auto outsideFile = put(outside, "outside.pdf");
        QVERIFY(!outsideFile.isEmpty());
        OrganizerFolderListing listing;
        QSignalSpy completed(&listing, &OrganizerFolderListing::completed);
        const auto first = listing.request(folder(dir));
        QVERIFY(!first.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 1, 4000);
        const auto rows = result(completed).value("items").toList();
        QCOMPARE(rows.size(), 1);
        QVERIFY(listing.verify(first, rows));
        const auto visit = listing.request(QUrl::fromLocalFile(child));
        QVERIFY(!visit.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 2, 4000);
        QCOMPARE(result(completed).value("status").toString(), "ok");
        QVERIFY(result(completed).value("items").toList().isEmpty());
        const auto back = listing.request(folder(dir));
        QVERIFY(!back.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 3, 4000);
        const auto reviewed = result(completed).value("items").toList();
        QCOMPARE(reviewed.size(), 1);
        QVERIFY(listing.verify(back, reviewed));
        QVERIFY(!listing.verify(first, rows)); // Previous review token is revoked.
        QVERIFY(root.rename("Child", "Archived"));
        QVERIFY(QFile::link(folder(outside).toLocalFile(), child));
        QVERIFY(QFileInfo(child).isSymLink());
        QVERIFY(!listing.verify(back, reviewed)); // Forward must fail before requesting.
        const auto rejected = listing.request(QUrl::fromLocalFile(child));
        QVERIFY(!rejected.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 4, 4000);
        QCOMPARE(result(completed).value("status").toString(), "invalid-folder");
        QVERIFY(result(completed).value("items").toList().isEmpty());
        QVERIFY(QFileInfo::exists(outsideFile));
#else
        QSKIP("POSIX directory symlink fixture; QFile::link uses shortcuts on Windows");
#endif
    }

    void boundedListingAndInvalidUrls()
    {
        OrganizerFolderListing listing;
        QVERIFY(listing.request(QUrl("https://example.invalid/files")).isEmpty());
        QVERIFY(listing.request(QUrl("file://server/share")).isEmpty());
        QTemporaryDir dir;
        for (int i = 0; i < OrganizerFolderListing::MaxItems + 5; ++i)
            QVERIFY(!put(dir, QString("%1.pdf").arg(i, 3, 10, QChar('0'))).isEmpty());
        QSignalSpy completed(&listing, &OrganizerFolderListing::completed);
        QVERIFY(!listing.request(folder(dir)).isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 1, 4000);
        QCOMPARE(result(completed).value("items").toList().size(), OrganizerFolderListing::MaxItems);
        QVERIFY(result(completed).value("truncated").toBool());
        listing.cancel();
        QTemporaryDir huge;
        for (int i = 0; i <= OrganizerFolderListing::MaxEntries; ++i)
            QVERIFY(!put(huge, QString::number(i)).isEmpty());
        QVERIFY(!listing.request(folder(huge)).isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 2, 4000);
        QCOMPARE(result(completed).value("status").toString(), "folder-limit");
        QVERIFY(result(completed).value("items").toList().isEmpty());
    }

    void blockingCancelsPendingAndRevokesResult()
    {
        QTemporaryDir dir;
        QVERIFY(!put(dir, "doc.pdf").isEmpty());
        OrganizerFolderListing listing;
        QSignalSpy completed(&listing, &OrganizerFolderListing::completed);
        const auto token = listing.request(folder(dir));
        QVERIFY(!token.isEmpty());
        listing.setBlocked(true);
        QVERIFY(!listing.busy());
        QVERIFY(listing.request(folder(dir)).isEmpty());
        QTest::qWait(300);
        QCOMPARE(completed.size(), 0);
        listing.setBlocked(false);
        const auto fresh = listing.request(folder(dir));
        QVERIFY(!fresh.isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(completed.size(), 1, 4000);
        const auto rows = result(completed).value("items").toList();
        QVERIFY(listing.verify(fresh, rows));
        QVERIFY(!listing.verify(token, rows));
        listing.setBlocked(true);
        QVERIFY(!listing.verify(fresh, rows));
    }
};

QTEST_GUILESS_MAIN(OrganizerFolderListingTest)
#include "organizer_folder_listing_test.moc"
