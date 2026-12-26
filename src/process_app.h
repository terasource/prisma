#pragma once

#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QString>

// The program a process belongs to, so that a browser's many processes count as one. A desktop application's scope
// also covers its renderers and helpers. "process" is its folder in /proc, "name" what to call it otherwise.
inline QString processApp(const QString &process, const QString &name)
{
    QFile cgroup(process + QStringLiteral("/cgroup"));
    if (!cgroup.open(QIODevice::ReadOnly))
        return name;
    static const QRegularExpression scope(QStringLiteral(
        R"((?:^|/)app-(?:flatpak-)?([^/@\n]+?)(?:-[a-fA-F0-9]{8,}|-[0-9]+|@[a-fA-F0-9-]+)?\.(?:scope|service)(?:/|$))"),
        QRegularExpression::MultilineOption);
    const auto match = scope.match(QString::fromUtf8(cgroup.readAll()));
    if (match.hasMatch())
        return match.captured(1).replace(QStringLiteral("\\x2d"), QStringLiteral("-"));
    const auto executable = QFileInfo(process + QStringLiteral("/exe")).symLinkTarget();
    return executable.isEmpty() ? name : QFileInfo(executable).fileName();
}
