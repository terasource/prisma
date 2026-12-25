#include "system_updates.h"

#include <QDateTime>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QSysInfo>

namespace {
constexpr int patience = 90000;
}

SystemUpdates::SystemUpdates(bool live, QObject *parent) : QObject(parent)
{
    if (!live)
        return;
    m_checker = QStandardPaths::findExecutable(QStringLiteral("checkupdates"));
    for (const auto *name : {"paru", "yay"}) {
        if (m_helper.isEmpty())
            m_helper = QStandardPaths::findExecutable(QLatin1String(name));
    }
    if (m_checker.isEmpty())
        return;
    connect(&m_timer, &QTimer::timeout, this, [this] { check(true); });
    m_timer.start(4 * 60 * 60 * 1000);
    QTimer::singleShot(90 * 1000, this, [this] { check(false); });
}

QVariantList SystemUpdates::read(const QString &output, bool aur)
{
    static const QRegularExpression row(QStringLiteral(R"(^(\S+)\s+(\S+)\s+->\s+(\S+)(.*)$)"));
    static const QRegularExpression colours(QStringLiteral("\x1b\\[[0-9;]*m"));
    QVariantList found;
    const auto lines = output.split(u'\n');
    for (auto line : lines) {
        const auto match = row.match(line.remove(colours).trimmed());
        if (match.hasMatch() && !match.captured(4).contains(u"[ignored", Qt::CaseInsensitive))
            found.append(QVariantMap{{"name", match.captured(1)}, {"from", match.captured(2)}, {"to", match.captured(3)}, {"aur", aur}});
    }
    return found;
}

void SystemUpdates::check(bool force)
{
    if (!available() || m_busy || (!force && m_checkedAt > 0 && QDateTime::currentMSecsSinceEpoch() - m_checkedAt < 15 * 60 * 1000))
        return;
    m_busy = true;
    Q_EMIT changed();
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus status) {
        process->deleteLater();
        // Two means that there is nothing new.
        if (status != QProcess::NormalExit || (code != 0 && code != 2))
            finish(m_packages, true);
        else
            askHelper(read(QString::fromUtf8(process->readAllStandardOutput()), false));
    });
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            finish(m_packages, true);
        }
    });
    process->start(m_checker, {QStringLiteral("--nocolor")});
    QTimer::singleShot(patience, process, &QProcess::kill);
}

void SystemUpdates::askHelper(const QVariantList &found)
{
    if (m_helper.isEmpty()) {
        finish(found, false);
        return;
    }
    auto *process = new QProcess(this);
    connect(process, &QProcess::finished, this, [this, process, found] {
        process->deleteLater();
        finish(found + read(QString::fromUtf8(process->readAllStandardOutput()), true), false);
    });
    connect(process, &QProcess::errorOccurred, this, [this, process, found](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            finish(found, false);
        }
    });
    process->start(m_helper, {QStringLiteral("-Qua")});
    QTimer::singleShot(patience, process, &QProcess::kill);
}

void SystemUpdates::finish(const QVariantList &found, bool failed)
{
    m_busy = false;
    m_failed = failed;
    m_packages = found;
    if (!failed)
        m_checkedAt = QDateTime::currentMSecsSinceEpoch();
    // The running kernel's modules are gone once a new one has taken its place.
    m_restart = !QFileInfo::exists(QStringLiteral("/usr/lib/modules/") + QSysInfo::kernelVersion());
    Q_EMIT changed();
}

bool SystemUpdates::upgrade()
{
    if (!available())
        return false;
    const auto terminal = QStandardPaths::findExecutable(QStringLiteral("konsole"));
    const auto scope = QStandardPaths::findExecutable(QStringLiteral("systemd-run"));
    if (terminal.isEmpty() || scope.isEmpty())
        return false;
    const auto update = m_helper.isEmpty() ? QStringLiteral("sudo pacman -Syu") : QFileInfo(m_helper).fileName() + QStringLiteral(" -Syu");
    // In a scope of its own: closing or replacing the panel must never cut an update short.
    const bool started = QProcess::startDetached(scope, {QStringLiteral("--user"), QStringLiteral("--scope"), QStringLiteral("--quiet"),
        QStringLiteral("--collect"), QStringLiteral("--slice=app.slice"), terminal, QStringLiteral("--separate"), QStringLiteral("--hold"),
        QStringLiteral("-e"), QStringLiteral("sh"), QStringLiteral("-c"), update});
    if (started)
        QTimer::singleShot(6 * 60 * 1000, this, [this] { check(true); });
    return started;
}
