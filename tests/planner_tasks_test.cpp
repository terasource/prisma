#include "planner.h"
#include <QCoreApplication>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QUuid>

class PlannerTasksTest : public QObject {
    Q_OBJECT
private Q_SLOTS:
    void legacyAndProjectTaskChecklist();
    void boundedAndMalformedChecklist();
    void undoDeletionExactAndOneUse();
    void staleUndoDoesNotOverwrite();
};
namespace {
const QString group = "planner/tasks/";
QString id() { return QUuid::createUuid().toString(QUuid::WithoutBraces); }
void settingsAt(const QTemporaryDir &dir)
{
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,dir.path());
    QCoreApplication::setOrganizationName("PrizmaChecklistFixture");
    QCoreApplication::setApplicationName("Planner");
}
QVariantMap taskById(const Planner &planner, const QString &taskId)
{
    for (const auto &entry : planner.tasks()) {
        auto row = entry.toMap();
        if (row.value("id").toString()==taskId) return row;
    }
    return {};
}
QVariantList checklist(const Planner &planner, const QString &taskId)
{
    return taskById(planner,taskId).value("checklist").toList();
}
QString itemId(const QVariant &item) { return item.toMap().value("id").toString(); }
QString token(const Planner &planner) { return planner.taskUndo().value("token").toString(); }
}

void PlannerTasksTest::legacyAndProjectTaskChecklist()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    settingsAt(dir);
    const auto legacyId = id();
    const QVariantMap legacy{{"id",legacyId},{"title","Old task"},{"completed",false},
        {"created",qint64(100)},{"customLegacy","preserve-me"}};
    {
        QSettings settings;
        settings.setValue(group+legacyId,legacy);
        settings.sync();
    }
    Planner planner;
    QCOMPARE(taskById(planner,legacyId),legacy);
    QVERIFY(planner.addProjectTask("Project task",dir.filePath("project")));
    const auto projectId = planner.tasks().last().toMap().value("id").toString();
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    QVERIFY(planner.addChecklistItem(legacyId,"  First step  "));
    QVERIFY(planner.addChecklistItem(legacyId,"Second step"));
    QVERIFY(planner.addChecklistItem(projectId,"Project subtask"));
    QCOMPARE(changed.size(),3);
    QCOMPARE(checklist(planner,legacyId).size(),2);
    QCOMPARE(checklist(planner,legacyId).first().toMap().value("title").toString(),QString("First step"));
    QVERIFY(itemId(checklist(planner,legacyId).first()) != itemId(checklist(planner,legacyId).last()));
    QVERIFY(planner.setChecklistItemCompleted(legacyId,itemId(checklist(planner,legacyId).first()),true));
    QVERIFY(planner.setChecklistItemCompleted(legacyId,itemId(checklist(planner,legacyId).last()),true));
    QVERIFY(!taskById(planner,legacyId).value("completed").toBool());
    QCOMPARE(taskById(planner,legacyId).value("customLegacy"),legacy.value("customLegacy"));
    QVERIFY(planner.setCompleted(legacyId,true));
    QVERIFY(planner.setCompleted(legacyId,false));
    QVERIFY(checklist(planner,legacyId).first().toMap().value("completed").toBool());
    QVERIFY(checklist(planner,legacyId).last().toMap().value("completed").toBool());
    QCOMPARE(taskById(planner,projectId).value("projectPath").toString(),dir.filePath("project"));
    QVERIFY(planner.events().isEmpty());
    Planner reopened;
    QCOMPARE(reopened.tasks(),planner.tasks());
}

void PlannerTasksTest::boundedAndMalformedChecklist()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    settingsAt(dir);
    Planner planner;
    QVERIFY(planner.addTask("Task"));
    const auto taskId = planner.tasks().first().toMap().value("id").toString();
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    QVERIFY(!planner.addChecklistItem("../other","bad"));
    QVERIFY(!planner.addChecklistItem(id(),"missing"));
    QVERIFY(!planner.addChecklistItem(taskId,"   "));
    QVERIFY(!planner.addChecklistItem(taskId,QString(161,u'x')));
    QVERIFY(!planner.addChecklistItem(taskId,QStringLiteral("Line\nBreak")));
    QCOMPARE(changed.size(),0);
    QCOMPARE(planner.checklistLimit(),24);
    for (int i=0;i<planner.checklistLimit();++i) QVERIFY(planner.addChecklistItem(taskId,QString("Step %1").arg(i)));
    QVERIFY(!planner.addChecklistItem(taskId,"Beyond limit"));
    QVERIFY(!planner.setChecklistItemCompleted(taskId,id(),true));
    QVERIFY(!planner.removeChecklistItem(taskId,id()));
    QVERIFY(planner.addTask("Other"));
    const auto otherTask=planner.tasks().last().toMap().value("id").toString();
    QVERIFY(!planner.setChecklistItemCompleted(otherTask,itemId(checklist(planner,taskId).first()),true));
    QCOMPARE(checklist(planner,taskId).size(),24);
    QCOMPARE(checklist(planner,otherTask).size(),0);

    auto corrupt = taskById(planner,otherTask);
    corrupt.insert("checklist",QVariantList{QVariantMap{{"id",id()},{"title","ambiguous"},{"completed","not a bool"}}});
    QSettings store;
    store.setValue(group+otherTask,corrupt); store.sync();
    QVERIFY(taskById(planner,otherTask).value("checklistUnavailable").toBool());
    QVERIFY(!taskById(planner,otherTask).contains("checklist"));
    QVERIFY(!planner.addChecklistItem(otherTask,"Do not overwrite malformed data"));
    QCOMPARE(store.value(group+otherTask).toMap(),corrupt);
}

void PlannerTasksTest::undoDeletionExactAndOneUse()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    settingsAt(dir);
    Planner planner;
    QVERIFY(planner.addProjectTask("Project",dir.path()));
    const auto taskId=planner.tasks().first().toMap().value("id").toString();
    QVERIFY(planner.addChecklistItem(taskId,"First"));
    QVERIFY(planner.addChecklistItem(taskId,"Second"));
    const auto before=taskById(planner,taskId);
    const auto first=itemId(checklist(planner,taskId).first());
    QVERIFY(planner.removeChecklistItem(taskId,first));
    const auto lineToken=token(planner);
    QVERIFY(!lineToken.isEmpty());
    QCOMPARE(planner.taskUndo().value("kind").toString(),QString("checklist"));
    QVERIFY(!planner.undoTaskDeletion("forged"));
    QCOMPARE(token(planner),lineToken);
    QVERIFY(planner.undoTaskDeletion(lineToken));
    QCOMPARE(taskById(planner,taskId),before);
    QVERIFY(!planner.undoTaskDeletion(lineToken));
    QVERIFY(planner.removeTask(taskId));
    const auto taskToken=token(planner);
    QVERIFY(taskToken != lineToken && !taskToken.isEmpty());
    QCOMPARE(planner.taskUndo().value("kind").toString(),QString("task"));
    QVERIFY(planner.tasks().isEmpty());
    QVERIFY(planner.addTask("Untouched"));
    QVERIFY(planner.undoTaskDeletion(taskToken));
    QCOMPARE(taskById(planner,taskId),before);
    QCOMPARE(planner.tasks().size(),2);
    QVERIFY(!planner.undoTaskDeletion(taskToken));
    Planner reopened;
    QVERIFY(reopened.taskUndo().isEmpty());
    QVERIFY(reopened.events().isEmpty());
}

void PlannerTasksTest::staleUndoDoesNotOverwrite()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    settingsAt(dir);
    Planner planner;
    QVERIFY(planner.addTask("First"));
    auto taskId=planner.tasks().first().toMap().value("id").toString();
    QVERIFY(planner.addChecklistItem(taskId,"A"));
    QVERIFY(planner.addChecklistItem(taskId,"B"));
    QVERIFY(planner.removeChecklistItem(taskId,itemId(checklist(planner,taskId).first())));
    const auto stale=token(planner);
    QVERIFY(!stale.isEmpty());
    QVERIFY(planner.setCompleted(taskId,true));
    QVERIFY(planner.setCompleted(taskId,false)); // even returning to same state may not revive the old undo.
    QVERIFY(planner.taskUndo().isEmpty());
    QVERIFY(!planner.undoTaskDeletion(stale));

    QVERIFY(planner.addChecklistItem(taskId,"C"));
    QVERIFY(planner.removeChecklistItem(taskId,itemId(checklist(planner,taskId).last())));
    const auto another=token(planner);
    Planner second;
    QVERIFY(second.addChecklistItem(taskId,"External change"));
    const auto updated=taskById(second,taskId);
    QVERIFY(!planner.undoTaskDeletion(another));
    QCOMPARE(taskById(second,taskId),updated);

    QVERIFY(planner.removeTask(taskId));
    const auto whole=token(planner);
    // An exact ID recreated outside the first planner cannot be overwritten.
    auto replacement=updated;
    replacement.insert("title","Different record");
    QSettings store; store.setValue(group+taskId,replacement); store.sync();
    QVERIFY(!planner.undoTaskDeletion(whole));
    QCOMPARE(taskById(planner,taskId),replacement);
}
QTEST_GUILESS_MAIN(PlannerTasksTest)
#include "planner_tasks_test.moc"
