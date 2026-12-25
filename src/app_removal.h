#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantMap>

// Takes a program off the computer, in two steps: first what would go, then only exactly that.
class AppRemoval final : public QObject
{
    Q_OBJECT
    // "", "looking", "ready" or "removing"
    Q_PROPERTY(QString stage READ stage NOTIFY changed)
    // { id, kind: package | flatpak | steam | shortcut | none, why, package, size, extras: [{ name, size }], extraSize,
    //   others: [program], neededBy: [package], program } with sizes in bytes.
    Q_PROPERTY(QVariantMap plan READ plan NOTIFY changed)

public:
    // Tools are looked up on the computer, or in one folder for the tests.
    explicit AppRemoval(bool live, const QString &tools = {}, QObject *parent = nullptr);
    QString stage() const { return m_stage; }
    QVariantMap plan() const { return m_plan; }
    Q_INVOKABLE void look(const QString &id);
    void lookAt(const QString &id, const QString &file);
    Q_INVOKABLE void forget();
    // Extras are the packages only this program had needed.
    Q_INVOKABLE bool remove(bool withExtras);

Q_SIGNALS:
    void changed();
    void removed(const QString &id);
    // "busy", "refused" or "failed"; giving up on the password says "cancelled".
    void failed(const QString &id, const QString &why);

private:
    struct Tools { QString pacman, flatpak, pkexec, scope; };
    static QVariantMap examine(const Tools &tools, const QString &id, const QString &file);
    void run(const QString &program, const QStringList &arguments);
    void finish(const QString &why);

    Tools m_tools;
    QString m_stage;
    QVariantMap m_plan;
    int m_turn = 0;
    bool m_live;
};
