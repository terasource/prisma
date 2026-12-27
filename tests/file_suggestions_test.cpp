#include "file_suggestions.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTest>

class FileSuggestionsTest final : public QObject
{
    Q_OBJECT

    static QVariantList rules()
    {
        return {QVariantMap{{"id", "papers"}, {"label", "Papers"}, {"extensions", QVariantList{"pdf"}}},
                QVariantMap{{"id", "images"}, {"label", "Images"}, {"extensions", QVariantList{"png", "jpg"}}}};
    }
    static QUrl folder(const QTemporaryDir &dir)
    {
        // macOS temp directories may be reached through an OS-owned symlink.
        return QUrl::fromLocalFile(QFileInfo(dir.path()).canonicalFilePath());
    }
    static QString put(const QTemporaryDir &dir, const QString &name, const QByteArray &bytes = "test", bool append = false)
    {
        const auto path = QDir(dir.path()).filePath(name);
        QFile file(path);
        if (!file.open(QIODevice::WriteOnly | (append ? QIODevice::Append : QIODevice::Truncate)))
            return {};
        if (file.write(bytes) != bytes.size())
            return {};
        return path;
    }
    static QVariantMap only(const FileSuggestions &watcher)
    {
        return watcher.suggestions().value(0).toMap();
    }

private Q_SLOTS:
    void baselineAndSettledFreshRegularFile()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QVERIFY(!put(dir, "old.pdf").isEmpty());
        FileSuggestions watcher;
        QVERIFY(watcher.start(folder(dir), rules()));
        QVERIFY(watcher.active());
        QVERIFY(watcher.suggestions().isEmpty());
        QVERIFY(!put(dir, "ignore.txt").isEmpty());
        QVERIFY(QDir(dir.path()).mkdir("nested"));
        QFile hidden(QDir(dir.path()).filePath("nested/child.pdf"));
        QVERIFY(hidden.open(QIODevice::WriteOnly));
        hidden.close();
#if !defined(Q_OS_WIN)
        QVERIFY(QFile::link(QDir(dir.path()).filePath("old.pdf"), QDir(dir.path()).filePath("linked.pdf")));
#endif
        const auto created = put(dir, "fresh.PDF", "a");
        QVERIFY(!created.isEmpty());
        QTest::qWait(350);
        QVERIFY(only(watcher).isEmpty());
        QVERIFY(!put(dir, "fresh.PDF", QByteArray(10, 'b'), true).isEmpty());
        QTest::qWait(250);
        QVERIFY(watcher.suggestions().isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(watcher.suggestions().size(), 1, 4000);
        const auto row = only(watcher);
        QCOMPARE(row.value("name").toString(), "fresh.PDF");
        QCOMPARE(row.value("ruleId").toString(), "papers");
        QCOMPARE(row.value("label").toString(), "Papers");
        QVERIFY(!row.contains("path"));
        QCOMPARE(watcher.reference(row.value("id").toString()).toLocalFile(), QFileInfo(created).canonicalFilePath());
        QVERIFY(QFileInfo::exists(created));
        watcher.dismiss(row.value("id").toString());
        QVERIFY(watcher.suggestions().isEmpty());
        QVERIFY(!put(dir, "ignore.txt", "more", true).isEmpty());
        QTest::qWait(1100);
        QVERIFY(watcher.suggestions().isEmpty());
        QVERIFY(QFileInfo::exists(created));
    }

    void presentationDisablesAndReactivationRebaselines()
    {
        QTemporaryDir dir;
        FileSuggestions watcher;
        QVERIFY(watcher.start(folder(dir), rules()));
        QVERIFY(!put(dir, "ready.png").isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(watcher.suggestions().size(), 1, 3000);
        const auto id = only(watcher).value("id").toString();
        QVERIFY(!put(dir, "pending.jpg").isEmpty());
        watcher.setPresentationMode(true);
        QVERIFY(!watcher.active());
        QVERIFY(watcher.suggestions().isEmpty());
        QVERIFY(watcher.reference(id).isEmpty());
        QVERIFY(!watcher.start(folder(dir), rules()));
        QVERIFY(!put(dir, "while-paused.png").isEmpty());
        watcher.setPresentationMode(false);
        QVERIFY(!watcher.active());
        QVERIFY(watcher.start(folder(dir), rules()));
        QTest::qWait(1000);
        QVERIFY(watcher.suggestions().isEmpty());
        QVERIFY(!put(dir, "after.jpg").isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(watcher.suggestions().size(), 1, 3000);
        QCOMPARE(only(watcher).value("name").toString(), "after.jpg");
        watcher.stop();
        QVERIFY(!watcher.active());
        QVERIFY(watcher.suggestions().isEmpty());
    }

    void staleReferenceNeverResolvesChangedOrRemovedFile()
    {
        QTemporaryDir dir;
        FileSuggestions watcher;
        QVERIFY(watcher.start(folder(dir), rules()));
        QVERIFY(!put(dir, "paper.pdf").isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(watcher.suggestions().size(), 1, 3000);
        const auto id = only(watcher).value("id").toString();
        QVERIFY(!put(dir, "paper.pdf", "changed", true).isEmpty());
        QVERIFY(watcher.reference(id).isEmpty());
        QTest::qWait(1000);
        QVERIFY(watcher.suggestions().isEmpty());
        QVERIFY(!put(dir, "remove.pdf").isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(watcher.suggestions().size(), 1, 3000);
        const auto nextId = only(watcher).value("id").toString();
        QVERIFY(QFile::remove(QDir(dir.path()).filePath("remove.pdf")));
        QVERIFY(watcher.reference(nextId).isEmpty());
        QTRY_VERIFY_WITH_TIMEOUT(watcher.suggestions().isEmpty(), 2000);
    }

    void removedFolderDisablesAndRejectsSymlinkFolder()
    {
        QTemporaryDir base;
        QVERIFY(base.isValid());
        const auto root = QFileInfo(base.path()).canonicalFilePath();
        QVERIFY(QDir(root).mkdir("watched"));
        const auto watched = QDir(root).filePath("watched");
        FileSuggestions watcher;
#if !defined(Q_OS_WIN)
        const auto link = QDir(root).filePath("link");
        QVERIFY(QFile::link(watched, link));
        QVERIFY(!watcher.start(QUrl::fromLocalFile(link), rules()));
        QVERIFY(!watcher.active());
#endif
        QVERIFY(!watcher.start(QUrl::fromLocalFile(watched + "/../watched"), rules()));
        QVERIFY(watcher.start(QUrl::fromLocalFile(watched), rules()));
        QVERIFY(QDir(root).rename("watched", "moved"));
        QTRY_VERIFY_WITH_TIMEOUT(!watcher.active(), 3000);
        QVERIFY(watcher.suggestions().isEmpty());
        // Recreating the old path does not silently resume watching it.
        QVERIFY(QDir(root).mkdir("watched"));
        QTest::qWait(250);
        QVERIFY(!watcher.active());
    }

    void capsAndInvalidConfigurationFailClosed()
    {
        QTemporaryDir dir;
        FileSuggestions watcher;
        QVERIFY(!watcher.start(QUrl("https://example.invalid/files"), rules()));
        QVERIFY(!watcher.start(QUrl("file://server/share"), rules()));
        QVERIFY(!watcher.start(folder(dir), {}));
        QVERIFY(!watcher.start(folder(dir), {QVariantMap{{"id", "bad"}, {"label", "Bad"}, {"extensions", QVariantList{"../pdf"}}}}));
        QVERIFY(!watcher.active());
        QVERIFY(watcher.start(folder(dir), rules()));
        for (int i = 0; i < FileSuggestions::MaxSuggestions + 12; ++i)
            QVERIFY(!put(dir, QString("new-%1.pdf").arg(i)).isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(watcher.suggestions().size(), FileSuggestions::MaxSuggestions, 4000);
        watcher.stop();
        QVERIFY(watcher.suggestions().isEmpty());

        QTemporaryDir huge;
        for (int i = 0; i <= FileSuggestions::MaxEntries; ++i)
            QVERIFY(!put(huge, QString::number(i)).isEmpty());
        QVERIFY(!watcher.start(folder(huge), rules()));
        QVERIFY(!watcher.active());
        QCOMPARE(watcher.status(), "folder-limit");
    }
};

QTEST_GUILESS_MAIN(FileSuggestionsTest)
#include "file_suggestions_test.moc"
