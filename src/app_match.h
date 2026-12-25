#pragma once

#include <QList>
#include <QString>
#include <QStringList>

// A window that names itself after its host, such as Electron or a remote desktop, belongs to the program whose
// name it shows or whose command started it.
namespace AppMatch {
struct Program {
    QString id, name;
    QStringList command; // Without the %U kind of fields.
};

// A desktop entry's command as words.
QStringList words(const QString &commandLine);
// The arguments of a running process; some write theirs back as one long text.
QStringList running(qint64 pid);
// "id" is what the window's own class leads to, or empty. Returns the better id, or the same one.
QString better(const QList<Program> &programs, const QString &id, const QString &title, const QStringList &process);
}
