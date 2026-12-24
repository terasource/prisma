#include "notch_tools.h"

#include <QClipboard>
#include <QCryptographicHash>
#include <QGuiApplication>
#include <QSettings>
#include <QTemporaryDir>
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
