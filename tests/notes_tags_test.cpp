#include "notes.h"

#include <QFile>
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
