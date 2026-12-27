#include "notes.h"

#include <QFile>
#include <QDir>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTest>
#include <QVariantMap>

class NotesTagsTest final : public QObject
{
    Q_OBJECT
    static QByteArray bytes(const QString &path)
    {
        QFile file(path);
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray{};
    }
    static QVariantMap byId(const Notes &notes, const QString &id)
    {
        for (const auto &value : notes.entries())
            if (value.toMap().value("id").toString() == id)
                return value.toMap();
        return {};
    }

private Q_SLOTS:
    void canonicalProjectKeysAreExactAndNeverExposePaths()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QDir root(dir.path());
        QVERIFY(root.mkpath("a/app"));
        QVERIFY(root.mkpath("b/app"));
        const auto a = QFileInfo(root.filePath("a/app")).canonicalFilePath();
        const auto b = QFileInfo(root.filePath("b/app")).canonicalFilePath();
        const auto file = root.filePath("notes-projects.json");
        Notes notes(file);
        QVERIFY(notes.addTagged("first note", QVariantList{"Research"}));
        const auto id = notes.entries().first().toMap().value("id").toString();
        QVERIFY(notes.add("another note"));
        const auto aKey = notes.projectKey(a);
        const auto bKey = notes.projectKey(b);
        QCOMPARE(aKey.size(), 64);
        QCOMPARE(bKey.size(), 64);
        QVERIFY(aKey != bKey); // Same basename isn't the identity.
        QVERIFY(notes.projectKey("a/app").isEmpty());
        QVERIFY(notes.projectKey(a + "/../app").isEmpty());
        QVERIFY(notes.projectKey(root.filePath("not-found")).isEmpty());
        QVERIFY(notes.projectKey(QDir(a).rootPath()).isEmpty());
        const auto before = bytes(file);
        QVERIFY(!notes.linkProject(id, a, bKey)); // stale target
        QVERIFY(!notes.linkProject("invalid", a, aKey));
        QCOMPARE(bytes(file), before);
        QVERIFY(notes.linkProject(id, a, aKey));
        QCOMPARE(byId(notes,id).value("projectKey").toString(), aKey);
        QVERIFY(!bytes(file).contains(a.toUtf8()));
        QVERIFY(!bytes(file).contains(b.toUtf8()));
        QVERIFY(!notes.linkProject(id, b, bKey)); // must unlink first
        QVERIFY(!notes.unlinkProject(id,bKey));
        QVERIFY(notes.editTagged(id,"reworded",QVariantList{"Sprint"}));
        QCOMPARE(byId(notes,id).value("projectKey").toString(),aKey);
        QVERIFY(notes.pin(id,true));
        QVERIFY(notes.remove(id));
        QVERIFY(notes.restore());
        Notes reopened(file);
        QCOMPARE(byId(reopened,id).value("projectKey").toString(),aKey);
        QCOMPARE(byId(reopened,id).value("tags").toList(),QVariantList{"Sprint"});
        // Canonical aliases, if supported on this host, never become alternate keys.
        const auto alias = root.filePath("alias");
        if (QFile::link(a,alias) && QFileInfo(alias).isSymLink())
            QVERIFY(notes.projectKey(alias).isEmpty());
        QVERIFY(reopened.unlinkProject(id,aKey));
        QVERIFY(!byId(reopened,id).contains("projectKey"));
        QVERIFY(root.rmdir("b/app"));
        QVERIFY(!reopened.linkProject(id,b,bKey));
        QVERIFY(!byId(reopened,id).contains("projectKey"));
    }

    void malformedOrDuplicateNoteIdentityCannotChangeLink()
    {
        QTemporaryDir dir;
        const auto folder = QFileInfo(dir.path()).canonicalFilePath();
        const auto file = dir.filePath("duplicates.json");
        QFile stored(file);
        QVERIFY(stored.open(QIODevice::WriteOnly));
        const QByteArray rows = R"([{"id":"same","text":"first"},{"id":"same","text":"second"},{"id":"bad","text":"bad","projectKey":"unknown"},{"id":42,"text":"numeric"},{"id":"42","text":"string"}])";
        QCOMPARE(stored.write(rows),rows.size());
        stored.close();
        Notes notes(file);
        const auto key=notes.projectKey(folder);
        QVERIFY(!key.isEmpty());
        QVERIFY(!notes.linkProject("same",folder,key));
        QVERIFY(!notes.linkProject("bad",folder,key));
        QVERIFY(!notes.linkProject("42",folder,key));
        QVERIFY(!notes.unlinkProject("bad",key));
        QCOMPARE(bytes(file),rows);
    }
    void oldRowsRemainIntactAndTaggedEditsAreAtomic()
    {
        QTemporaryDir dir;
        const auto file = dir.filePath("notes.json");
        QFile old(file);
        QVERIFY(old.open(QIODevice::WriteOnly));
        const QByteArray legacy = R"([{"id":"old","text":"legacy note","pinned":true,"updated":17,"legacyField":"kept"}])";
        QCOMPARE(old.write(legacy), legacy.size());
        old.close();
        QString newId;
        {
            Notes notes(file);
            QCOMPARE(bytes(file), legacy); // No eager schema migration or rewrite.
            QVERIFY(notes.addTagged("project note", QVariantList{QStringLiteral(" İş "), "IS", "Sprint 2"}));
            QCOMPARE(notes.entries().size(), 2);
            const auto original = byId(notes, "old");
            QCOMPARE(original.value("text").toString(), "legacy note");
            QCOMPARE(original.value("legacyField").toString(), "kept");
            QVERIFY(!original.contains("tags"));
            const auto added = notes.entries().last().toMap(); // Legacy pin stays first.
            newId = added.value("id").toString();
            QCOMPARE(added.value("tags").toList(), QVariantList({QStringLiteral("İş"), "Sprint 2"}));
            QVERIFY(notes.edit(newId, "legacy editor still works"));
            QCOMPARE(byId(notes, newId).value("tags").toList(), added.value("tags").toList());
            const auto before = bytes(file);
            QVERIFY(!notes.editTagged(newId, "must not replace", QVariantList{QString(25, 'a')}));
            QVERIFY(!notes.editTagged(newId, "must not replace", QVariantList{QStringLiteral("bad,tag")}));
            QVERIFY(!notes.addTagged("invalid", QVariantList{42}));
            QCOMPARE(bytes(file), before);
            QCOMPARE(byId(notes, newId).value("text").toString(), "legacy editor still works");
            QVERIFY(notes.editTagged(newId, "updated together", QVariantList{"Research"}));
            QVERIFY(notes.remove(newId));
            QVERIFY(notes.restore());
            QCOMPARE(byId(notes, newId).value("tags").toList(), QVariantList({"Research"}));
        }
        Notes reopened(file);
        QCOMPARE(byId(reopened, newId).value("text").toString(), "updated together");
        QCOMPARE(byId(reopened, newId).value("tags").toList(), QVariantList({"Research"}));
        QCOMPARE(byId(reopened, "old").value("legacyField").toString(), "kept");
    }
};
QTEST_GUILESS_MAIN(NotesTagsTest)
#include "notes_tags_test.moc"
