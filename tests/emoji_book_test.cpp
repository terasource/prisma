#include "emoji_book.h"
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QtEndian>

class EmojiBookTest final : public QObject
{
    Q_OBJECT
private Q_SLOTS:
    void exactCatalogIdentity()
    {
        QTemporaryDir folder;
        QVERIFY(folder.isValid());
        QByteArray raw;
        const auto number = [&raw](quint32 value) {
            char bytes[4];
            qToLittleEndian(value,bytes);
            raw.append(bytes,4);
        };
        const auto word = [&](const QString &text) {
            const auto bytes=text.toUtf8();
            number(bytes.size());
            raw.append(bytes);
        };
        number(3);
        word(QStringLiteral("😀")); word(QStringLiteral("sırıtan yüz")); number(1);number(1);word(QStringLiteral("gülen"));
        word(QStringLiteral("👨‍👩‍👧"));word(QStringLiteral("aile"));number(2);number(0);
        word(QStringLiteral("👋🏽"));word(QStringLiteral("orta ten"));number(2);number(0);
        QFile dict(folder.filePath("tr.dict"));
        QVERIFY(dict.open(QIODevice::WriteOnly));
        const auto compressed=qCompress(raw);
        QCOMPARE(dict.write(compressed),compressed.size());
        dict.close();
        EmojiBook book({dict.fileName()});
        // Exact lookup initializes the same lazy catalog as search.
        QCOMPARE(book.exact(QStringLiteral("😀")).value("name").toString(),QStringLiteral("sırıtan yüz"));
        QCOMPARE(book.exact(QStringLiteral("👨‍👩‍👧")).value("text").toString(),QStringLiteral("👨‍👩‍👧"));
        QCOMPARE(book.exact(QStringLiteral("→")).value("text").toString(),QStringLiteral("→"));
        QVERIFY(book.exact(QStringLiteral("→→")).isEmpty());
        QVERIFY(book.exact(QStringLiteral("👋🏽")).isEmpty());
        QVERIFY(book.exact(QStringLiteral("gülen")).isEmpty());
        QVERIFY(book.exact(QStringLiteral("arbitrary note")).isEmpty());
        QVERIFY(book.exact(QString(65,'a')).isEmpty());
        QCOMPARE(book.find(QStringLiteral("gulen"),0).size(),1);
        QVERIFY(!book.find(QString(),10).isEmpty());
    }
};

QTEST_GUILESS_MAIN(EmojiBookTest)
#include "emoji_book_test.moc"
