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
    void dueDatesPreserveLegacyChecklistAndUndo();
    void invalidAndMalformedDueDatesAreNotOverwritten();
    void reorderPreservesExactItemsAndInvalidatesOnlySameTaskUndo();
    void reorderRejectsStaleOrderBoundariesAndMalformedValues();
    void renameTaskAndStepPreservesMetadataAndUndo();
    void renameRejectsInvalidAndStaleTitlesAfterSync();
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
// Invoke by name so the regression can be run on the old backend as well as
// the feature implementation. This also exercises QML-callable signatures.
namespace {
bool addDated(Planner &planner, const QString &title, const QString &date)
{
    bool result = false;
    QMetaObject::invokeMethod(&planner, "addTaskWithDueDate", Q_RETURN_ARG(bool, result),
                              Q_ARG(QString, title), Q_ARG(QString, date));
    return result;
}
bool setDueExpected(Planner &planner, const QString &id, const QString &date, const QString &expected)
{
    bool result = false;
    QMetaObject::invokeMethod(&planner, "setTaskDueDate", Q_RETURN_ARG(bool, result),
                              Q_ARG(QString, id), Q_ARG(QString, date), Q_ARG(QString, expected));
    return result;
}
bool setDue(Planner &planner, const QString &id, const QString &date)
{
    return setDueExpected(planner,id,date,taskById(planner,id).value("dueDate").toString());
}
}
void PlannerTasksTest::dueDatesPreserveLegacyChecklistAndUndo()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid()); settingsAt(dir);
    const auto legacyId = id();
    const QVariantMap legacy{{"id",legacyId},{"title","Old task"},{"completed",false},
        {"created",qint64(100)},{"projectPath",dir.filePath("project")},{"customLegacy","preserve-me"}};
    { QSettings settings; settings.setValue(group+legacyId,legacy); settings.sync(); }
    Planner planner;
    QCOMPARE(taskById(planner,legacyId),legacy);
    QVERIFY(addDated(planner,"Timed only by date","2028-02-29"));
    const auto datedId = planner.tasks().last().toMap().value("id").toString();
    QCOMPARE(taskById(planner,datedId).value("dueDate").toString(),QString("2028-02-29"));
    QVERIFY(addDated(planner,"Unscheduled",QString()));
    for (const auto &entry : planner.tasks())
        if (entry.toMap().value("title") == "Unscheduled") QVERIFY(!entry.toMap().contains("dueDate"));
    QVERIFY(planner.addChecklistItem(legacyId,"Step one"));
    QVERIFY(planner.addChecklistItem(legacyId,"Step two"));
    QVERIFY(planner.removeChecklistItem(legacyId,itemId(checklist(planner,legacyId).first())));
    const auto stale = token(planner);
    QVERIFY(!stale.isEmpty());
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    QVERIFY(setDue(planner,legacyId,"2027-01-01"));
    QCOMPARE(changed.size(),1);
    QVERIFY(!planner.undoTaskDeletion(stale));
    QVERIFY(setDue(planner,legacyId,"2027-01-01"));
    QCOMPARE(changed.size(),1); // no-op mutation is silent.
    QVERIFY(!setDueExpected(planner,legacyId,"2027-01-03",QString()));
    QCOMPARE(changed.size(),1);
    QCOMPARE(taskById(planner,legacyId).value("dueDate").toString(),QString("2027-01-01"));
    QVERIFY(planner.setCompleted(legacyId,true));
    QVERIFY(planner.setChecklistItemCompleted(legacyId,itemId(checklist(planner,legacyId).first()),true));
    auto saved = taskById(planner,legacyId);
    QCOMPARE(saved.value("dueDate").toString(),QString("2027-01-01"));
    QCOMPARE(saved.value("projectPath"),legacy.value("projectPath"));
    QCOMPARE(saved.value("customLegacy"),legacy.value("customLegacy"));
    QVERIFY(planner.removeTask(legacyId));
    QVERIFY(planner.undoTaskDeletion(token(planner)));
    QCOMPARE(taskById(planner,legacyId),saved);
    Planner reopened;
    QCOMPARE(taskById(reopened,legacyId),saved);
    QVERIFY(setDue(reopened,legacyId,QString()));
    saved.remove("dueDate");
    QCOMPARE(taskById(reopened,legacyId),saved);
    QVERIFY(reopened.events().isEmpty()); // no event or reminder is created.
}
void PlannerTasksTest::invalidAndMalformedDueDatesAreNotOverwritten()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid()); settingsAt(dir);
    Planner planner;
    QVERIFY(planner.addTask("Fixture"));
    const auto taskId = planner.tasks().first().toMap().value("id").toString();
    const auto original = taskById(planner,taskId);
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    for (const QString &date : {QString("2027-02-29"), QString("2028-2-29"), QString("2027-13-01"),
                               QString("0000-01-01"), QString("2027-12-31T00:00:00"), QString(" 2027-12-31 ")}) {
        QVERIFY(!addDated(planner,"Invalid",date));
        QVERIFY(!setDue(planner,taskId,date));
    }
    QVERIFY(!setDue(planner,id(),"2028-02-29"));
    QVERIFY(!setDue(planner,"../anything","2028-02-29"));
    QCOMPARE(changed.size(),0);
    QCOMPARE(planner.tasks().size(),1);
    QCOMPARE(taskById(planner,taskId),original);
    auto corrupt=original;
    corrupt.insert("dueDate",42);
    QSettings store; store.setValue(group+taskId,corrupt); store.sync();
    QVERIFY(taskById(planner,taskId).value("dueDateUnavailable").toBool());
    QVERIFY(!taskById(planner,taskId).contains("dueDate"));
    QVERIFY(!setDue(planner,taskId,"2028-02-29"));
    QVERIFY(!setDue(planner,taskId,QString()));
    QCOMPARE(store.value(group+taskId).toMap(),corrupt);
    QCOMPARE(changed.size(),0);
}
namespace {
QVariantList orderOf(const QVariantList &items)
{
    QVariantList order;
    for (const auto &item : items) order.append(itemId(item));
    return order;
}
bool moveExpected(Planner &planner, const QString &taskId, const QString &item,
                  int delta, const QVariantList &expected)
{
    bool result = false;
    QMetaObject::invokeMethod(&planner,"moveChecklistItem",Q_RETURN_ARG(bool,result),
        Q_ARG(QString,taskId),Q_ARG(QString,item),Q_ARG(int,delta),Q_ARG(QVariantList,expected));
    return result;
}
}
void PlannerTasksTest::reorderPreservesExactItemsAndInvalidatesOnlySameTaskUndo()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid()); settingsAt(dir);
    const auto first=id(), a=id(), b=id(), c=id();
    const QVariantMap stepA{{"id",a},{"title","First"},{"completed",true},{"extra","keep"}};
    const QVariantMap stepB{{"id",b},{"title","Second"},{"completed",false}};
    const QVariantMap stepC{{"id",c},{"title","Third"},{"completed",true}};
    const QVariantMap task{{"id",first},{"title","Parent"},{"completed",true},{"created",qint64(1)},
        {"dueDate","2028-02-29"},{"projectPath",dir.filePath("project")},{"customLegacy","preserve"},
        {"checklist",QVariantList{stepA,stepB,stepC}}};
    { QSettings settings; settings.setValue(group+first,task); settings.sync(); }
    Planner planner;
    QVERIFY(planner.addTask("Other"));
    const auto other = planner.tasks().last().toMap().value("id").toString();
    QVERIFY(planner.removeTask(other));
    const auto otherUndo = token(planner);
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    const QVariantList previous{a,b,c};
    QVERIFY(moveExpected(planner,first,b,-1,previous));
    auto after=task;
    after.insert("checklist",QVariantList{stepB,stepA,stepC});
    QCOMPARE(taskById(planner,first),after);
    QCOMPARE(token(planner),otherUndo); // unrelated undo survives.
    QCOMPARE(changed.size(),1);
    QVERIFY(!moveExpected(planner,first,b,1,previous));
    QCOMPARE(changed.size(),1);
    QVERIFY(planner.undoTaskDeletion(otherUndo));
    QVERIFY(planner.removeChecklistItem(first,c));
    const auto deletion = token(planner);
    QVERIFY(!deletion.isEmpty());
    QCOMPARE(checklist(planner,first),QVariantList({stepB,stepA}));
    QVERIFY(!moveExpected(planner,first,b,-1,{b,a})); // invalid does not erase undo.
    QCOMPARE(token(planner),deletion);
    QVERIFY(moveExpected(planner,first,a,-1,{b,a}));
    QVERIFY(planner.taskUndo().isEmpty());
    QVERIFY(!planner.undoTaskDeletion(deletion));
    after.insert("checklist",QVariantList{stepA,stepB});
    QCOMPARE(taskById(planner,first),after);
    QVERIFY(planner.removeTask(first));
    QVERIFY(planner.undoTaskDeletion(token(planner)));
    QCOMPARE(taskById(planner,first),after);
    Planner reopened;
    QCOMPARE(taskById(reopened,first),after);
    QVERIFY(reopened.events().isEmpty());
}
void PlannerTasksTest::reorderRejectsStaleOrderBoundariesAndMalformedValues()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid()); settingsAt(dir);
    Planner planner;
    QVERIFY(planner.addTask("Fixture"));
    const auto taskId = planner.tasks().first().toMap().value("id").toString();
    QVERIFY(planner.addChecklistItem(taskId,"A"));
    QVERIFY(planner.addChecklistItem(taskId,"B"));
    QVERIFY(planner.addChecklistItem(taskId,"C"));
    const auto original=taskById(planner,taskId);
    const auto items=original.value("checklist").toList();
    const auto order=orderOf(items);
    const auto a=itemId(items[0]), b=itemId(items[1]), c=itemId(items[2]);
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    QVERIFY(!moveExpected(planner,taskId,a,-1,order));
    QVERIFY(!moveExpected(planner,taskId,c,1,order));
    QVERIFY(!moveExpected(planner,taskId,b,0,order));
    QVERIFY(!moveExpected(planner,taskId,b,2,order));
    QVERIFY(!moveExpected(planner,id(),b,1,order));
    QVERIFY(!moveExpected(planner,taskId,id(),1,order));
    QVERIFY(!moveExpected(planner,taskId,b,1,{a,b}));
    QVERIFY(!moveExpected(planner,taskId,b,1,{a,b,b}));
    QVERIFY(!moveExpected(planner,taskId,b,1,{a,b,42}));
    QCOMPARE(taskById(planner,taskId),original);
    QCOMPARE(changed.size(),0);
    Planner second;
    QVERIFY(second.setChecklistItemCompleted(taskId,c,true));
    QVERIFY(moveExpected(second,taskId,c,-1,order));
    const auto external=taskById(second,taskId);
    QVERIFY(!moveExpected(planner,taskId,b,-1,order)); // stale after sync.
    QCOMPARE(taskById(planner,taskId),external);
    QCOMPARE(changed.size(),0);
    QVERIFY(moveExpected(planner,taskId,a,1,{a,c,b})); // latest order; completion retained.
    QVERIFY(checklist(planner,taskId)[0].toMap().value("completed").toBool());
    QCOMPARE(itemId(checklist(planner,taskId)[0]),c);
    auto corrupt=taskById(planner,taskId);
    auto badItems=corrupt.value("checklist").toList();
    badItems.append(badItems.first());
    corrupt.insert("checklist",badItems);
    QSettings store; store.setValue(group+taskId,corrupt); store.sync();
    QVERIFY(taskById(planner,taskId).value("checklistUnavailable").toBool());
    QVERIFY(!moveExpected(planner,taskId,a,-1,{c,a,b}));
    QCOMPARE(store.value(group+taskId).toMap(),corrupt);
}
namespace {
bool renameTaskExpected(Planner &planner,const QString &taskId,const QString &title,const QString &expected)
{
    bool result=false;
    QMetaObject::invokeMethod(&planner,"renameTask",Q_RETURN_ARG(bool,result),Q_ARG(QString,taskId),
        Q_ARG(QString,title),Q_ARG(QString,expected));
    return result;
}
bool renameStepExpected(Planner &planner,const QString &taskId,const QString &itemId,const QString &title,const QString &expected)
{
    bool result=false;
    QMetaObject::invokeMethod(&planner,"renameChecklistItem",Q_RETURN_ARG(bool,result),Q_ARG(QString,taskId),
        Q_ARG(QString,itemId),Q_ARG(QString,title),Q_ARG(QString,expected));
    return result;
}
}
void PlannerTasksTest::renameTaskAndStepPreservesMetadataAndUndo()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid()); settingsAt(dir);
    const auto taskId=id(), a=id(), b=id();
    const QVariantMap first{{"id",a},{"title","First"},{"completed",true},{"unknown","preserve"}};
    const QVariantMap second{{"id",b},{"title","Second"},{"completed",false}};
    const QVariantMap original{{"id",taskId},{"title","Before"},{"completed",true},{"created",qint64(1)},
        {"dueDate","2028-02-29"},{"projectPath",dir.filePath("project")},{"customLegacy","keep"},
        {"checklist",QVariantList{first,second}}};
    { QSettings settings; settings.setValue(group+taskId,original); settings.sync(); }
    Planner planner;
    QVERIFY(planner.addTask("Other"));
    const auto other=planner.tasks().last().toMap().value("id").toString();
    QVERIFY(planner.removeTask(other));
    const auto unrelated=token(planner);
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    QVERIFY(renameTaskExpected(planner,taskId,"  After  ","Before"));
    auto after=original;
    after.insert("title","After");
    QCOMPARE(taskById(planner,taskId),after);
    QCOMPARE(token(planner),unrelated);
    QCOMPARE(changed.size(),1);
    QVERIFY(renameTaskExpected(planner,taskId,"After","After"));
    QCOMPARE(changed.size(),1);
    QVERIFY(renameStepExpected(planner,taskId,a,"  Edited first  ","First"));
    auto edited=first;
    edited.insert("title","Edited first");
    after.insert("checklist",QVariantList{edited,second});
    QCOMPARE(taskById(planner,taskId),after);
    QCOMPARE(token(planner),unrelated);
    QCOMPARE(changed.size(),2);
    QVERIFY(renameStepExpected(planner,taskId,a,"Edited first","Edited first"));
    QCOMPARE(changed.size(),2);
    QVERIFY(planner.undoTaskDeletion(unrelated));
    QVERIFY(planner.removeChecklistItem(taskId,b));
    const auto sameTask=token(planner);
    QVERIFY(!sameTask.isEmpty());
    QVERIFY(!renameTaskExpected(planner,taskId,"Wrong","Before"));
    QCOMPARE(token(planner),sameTask);
    QVERIFY(renameTaskExpected(planner,taskId,"Final","After"));
    QVERIFY(planner.taskUndo().isEmpty());
    QVERIFY(!planner.undoTaskDeletion(sameTask));
    after.insert("title","Final");
    after.insert("checklist",QVariantList{edited});
    QCOMPARE(taskById(planner,taskId),after);
    QVERIFY(planner.removeTask(taskId));
    QVERIFY(planner.undoTaskDeletion(token(planner)));
    QCOMPARE(taskById(planner,taskId),after);
    Planner reopened;
    QCOMPARE(taskById(reopened,taskId),after);
    QVERIFY(reopened.events().isEmpty());
}
void PlannerTasksTest::renameRejectsInvalidAndStaleTitlesAfterSync()
{
    QTemporaryDir dir;
    QVERIFY(dir.isValid()); settingsAt(dir);
    Planner planner;
    QVERIFY(planner.addTaskWithDueDate("Task","2027-01-01"));
    const auto taskId=planner.tasks().first().toMap().value("id").toString();
    QVERIFY(planner.addChecklistItem(taskId,"Step"));
    QVERIFY(planner.addChecklistItem(taskId,"Other step"));
    const auto items=checklist(planner,taskId);
    const auto step=itemId(items[0]), otherStep=itemId(items[1]);
    const auto original=taskById(planner,taskId);
    QSignalSpy changed(&planner,&Planner::tasksChanged);
    for (const QString &title : {QString(),QString("   "),QString(2049,u'x'),QStringLiteral("A\nB"),
                                  QStringLiteral("A\u2028B"),QStringLiteral("A\u202eB"),QStringLiteral("A\u2067B")})
        QVERIFY(!renameTaskExpected(planner,taskId,title,"Task"));
    for (const QString &title : {QString(),QString("   "),QString(161,u'x'),QStringLiteral("A\nB"),
                                  QStringLiteral("A\u2029B"),QStringLiteral("A\u202eB")})
        QVERIFY(!renameStepExpected(planner,taskId,step,title,"Step"));
    QVERIFY(!renameTaskExpected(planner,id(),"New","Task"));
    QVERIFY(!renameTaskExpected(planner,taskId,"New","Wrong"));
    QVERIFY(!renameStepExpected(planner,taskId,id(),"New","Step"));
    QVERIFY(!renameStepExpected(planner,taskId,step,"New","Wrong"));
    QCOMPARE(changed.size(),0);
    QCOMPARE(taskById(planner,taskId),original);
    Planner second;
    QVERIFY(renameTaskExpected(second,taskId,"External","Task"));
    QVERIFY(renameStepExpected(second,taskId,step,"External step","Step"));
    QVERIFY(second.setCompleted(taskId,true));
    QVERIFY(second.setChecklistItemCompleted(taskId,step,true));
    QVERIFY(moveExpected(second,taskId,step,1,{step,otherStep}));
    const auto external=taskById(second,taskId);
    QVERIFY(!renameTaskExpected(planner,taskId,"Stale","Task"));
    QVERIFY(!renameStepExpected(planner,taskId,step,"Stale","Step"));
    QCOMPARE(taskById(planner,taskId),external);
    QCOMPARE(changed.size(),0);
    QVERIFY(renameTaskExpected(planner,taskId,QString(2048,u'x'),"External"));
    QVERIFY(renameStepExpected(planner,taskId,step,QString(160,u'y'),"External step"));
    auto latest=taskById(planner,taskId);
    QVERIFY(latest.value("completed").toBool());
    QCOMPARE(latest.value("dueDate").toString(),QString("2027-01-01"));
    QCOMPARE(itemId(checklist(planner,taskId)[1]),step);
    QVERIFY(checklist(planner,taskId)[1].toMap().value("completed").toBool());
    QCOMPARE(changed.size(),2);
    // Legacy oversized or malformed titles are not silently truncated.
    latest.insert("title",QString(2049,u'x'));
    QSettings store; store.setValue(group+taskId,latest); store.sync();
    QVERIFY(!renameTaskExpected(planner,taskId,"Short",QString(2049,u'x')));
    QCOMPARE(store.value(group+taskId).toMap(),latest);
}
QTEST_GUILESS_MAIN(PlannerTasksTest)
#include "planner_tasks_test.moc"
