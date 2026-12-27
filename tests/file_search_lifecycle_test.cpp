#include "file_search.h"
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

class FileSearchLifecycleTest : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void oldRowsAreRemovedBeforeNewQueryDebounce()
    {
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        const auto write = [](const QString &path, const QByteArray &contents) {
            QFile file(path);
            return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
        };
        QVERIFY(write(fixture.filePath("alpha.txt"), "fixture"));
        QVERIFY(write(fixture.filePath("beta.txt"), "fixture"));
        const auto finder = fixture.filePath("fd");
        QVERIFY(write(finder, "#!/bin/sh\nfor a in \"$@\"; do case \"$a\" in alpha|beta) name=$a;; esac; root=$a; done\n[ -n \"$name\" ] && printf '%s/%s.txt\\0' \"$root\" \"$name\"\n"));
        QVERIFY(QFile::setPermissions(finder, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        const auto pathBefore = qgetenv("PATH");
        qputenv("PATH", fixture.path().toUtf8());
        FileSearch search(fixture.path());
        qputenv("PATH", pathBefore);
        search.search("alpha");
        QTRY_COMPARE_WITH_TIMEOUT(search.results().size(), 1, 2000);
        QCOMPARE(search.results().first().toMap().value("name").toString(), QString("alpha.txt"));
        search.search("beta");
        QVERIFY(search.results().isEmpty());
        QVERIFY(!search.open(fixture.filePath("alpha.txt"), false));
        QTRY_COMPARE_WITH_TIMEOUT(search.results().size(), 1, 2000);
        QCOMPARE(search.results().first().toMap().value("name").toString(), QString("beta.txt"));
    }

    void cancelsInflightQueryAndDoesNotReplayAfterPrivacy()
    {
        QTemporaryDir fixture;
        QVERIFY(fixture.isValid());
        const auto finder = fixture.filePath("fd");
        QFile script(finder);
        QVERIFY(script.open(QIODevice::WriteOnly));
        const QByteArray program = R"SH(#!/bin/sh
for a in "$@"; do case "$a" in slow|beta) name=$a;; esac; root=$a; done
if [ "$name" = slow ]; then
  printf '%s/slow.txt\0' "$root"
  : > "$root/started"
  exec /bin/sleep 2
fi
printf '%s/beta.txt\0%s-outside/injected.txt\0%s/incomplete.txt' "$root" "$root" "$root"
)SH";
        QCOMPARE(script.write(program), program.size());
        script.close();
        QVERIFY(QFile::setPermissions(finder, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        const auto pathBefore = qgetenv("PATH");
        qputenv("PATH", fixture.path().toUtf8());
        FileSearch search(fixture.path());
        qputenv("PATH", pathBefore);
        QStringList seen;
        connect(&search, &FileSearch::resultsChanged, &search, [&] {
            for (const auto &row : search.results()) seen.append(row.toMap().value("name").toString());
        });
        search.search("slow");
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(fixture.filePath("started")), 2000);
        search.search("beta");
        QTRY_COMPARE_WITH_TIMEOUT(search.results().size(), 1, 2000);
        QCOMPARE(seen, QStringList{"beta.txt"}); // stale partial output and outside-root records never publish
        QVERIFY(QFile::remove(fixture.filePath("started")));
        search.search("slow");
        QTRY_VERIFY_WITH_TIMEOUT(QFile::exists(fixture.filePath("started")), 2000);
        search.setBlocked(true);
        QVERIFY(search.blocked());
        QVERIFY(search.results().isEmpty());
        search.search("slow");
        QVERIFY(QFile::remove(fixture.filePath("started")));
        search.setBlocked(false);
        QTest::qWait(350);
        QVERIFY(!QFile::exists(fixture.filePath("started")));
        QVERIFY(search.results().isEmpty());
        QCOMPARE(seen, QStringList{"beta.txt"});
        search.search("beta");
        QTRY_COMPARE_WITH_TIMEOUT(search.results().size(), 1, 2000);
        search.search("");
        QVERIFY(search.results().isEmpty());
    }
};
QTEST_GUILESS_MAIN(FileSearchLifecycleTest)
#include "file_search_lifecycle_test.moc"
