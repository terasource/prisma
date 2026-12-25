#include "approvals.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>

#include <sys/stat.h>
#include <unistd.h>

namespace {
const auto idPattern = QRegularExpression(QStringLiteral("^[a-f0-9]{32}$"));

bool privateDirectory(const QString &path)
{
    struct stat info;
    return lstat(QFile::encodeName(path).constData(), &info) == 0 && S_ISDIR(info.st_mode)
        && info.st_uid == getuid() && !(info.st_mode & 077);
}
}

Approvals::Approvals(const QString &directory, bool enabled, QObject *parent) : QObject(parent), m_directory(directory)
{
    m_timer.setInterval(350);
    connect(&m_timer, &QTimer::timeout, this, &Approvals::refresh);
    setEnabled(enabled && !directory.isEmpty());
}

Approvals::~Approvals()
{
    if (m_enabled)
        stop();
}

void Approvals::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    m_enabled = enabled;
    enabled ? listen() : stop();
    Q_EMIT enabledChanged(enabled);
}

void Approvals::listen()
{
    mkdir(QFile::encodeName(m_directory).constData(), 0700);
    if (!privateDirectory(m_directory))
        return;
    // The hook waits for an answer only while the process named here exists.
    QSaveFile listener(QDir(m_directory).filePath(QStringLiteral("listener")));
    if (listener.open(QIODevice::WriteOnly)) {
        listener.write(QByteArray::number(QCoreApplication::applicationPid()));
        listener.commit();
    }
    m_timer.start();
}

void Approvals::stop()
{
    m_timer.stop();
    QFile::remove(QDir(m_directory).filePath(QStringLiteral("listener")));
    if (!m_pending.isEmpty()) {
        m_pending.clear();
        Q_EMIT pendingChanged();
    }
}

QString Approvals::visibleText(const QString &text)
{
    QString result;
    result.reserve(text.size());
    for (const auto character : text) {
        const auto code = character.unicode();
        const bool layout = code == '\n' || code == '\t';
        const bool hidden = character.category() == QChar::Other_Format
            || (character.category() == QChar::Other_Control && !layout) || code == 0x2028 || code == 0x2029;
        if (hidden)
            result += QStringLiteral("⟨U+%1⟩").arg(uint(code), 4, 16, QLatin1Char('0')).toUpper();
        else
            result += character;
    }
    return result;
}

void Approvals::refresh()
{
    QVariantList pending;
    if (m_enabled && privateDirectory(m_directory)) {
        const QDir directory(m_directory);
        const auto files = directory.entryInfoList({QStringLiteral("request-*.json")},
            QDir::Files | QDir::NoSymLinks | QDir::Readable, QDir::Time | QDir::Reversed);
        for (const auto &info : files) {
            QFile file(info.filePath());
            const auto id = info.completeBaseName().mid(8);
            if (!idPattern.match(id).hasMatch() || info.size() > 256 * 1024 || !file.open(QIODevice::ReadOnly))
                continue;
            const auto request = QJsonDocument::fromJson(file.readAll()).object();
            const auto pid = request.value("pid").toInteger();
            // The hook ends as soon as the question is settled anywhere else.
            if (pid <= 0 || !QFileInfo::exists(QStringLiteral("/proc/%1").arg(pid))) {
                QFile::remove(info.filePath());
                continue;
            }
            if (QFileInfo::exists(directory.filePath(QStringLiteral("answer-%1.json").arg(id))))
                continue;
            pending.append(QVariantMap{{"id", id}, {"tool", visibleText(request.value("tool").toString().left(200))},
                {"detail", visibleText(request.value("detail").toString())}, {"note", visibleText(request.value("note").toString().left(500))},
                {"complete", request.value("complete").toBool()}, {"session", request.value("session").toString()},
                {"cwd", request.value("cwd").toString()}, {"project", QFileInfo(request.value("cwd").toString()).fileName()}});
        }
    }
    if (pending != m_pending) {
        m_pending = pending;
        Q_EMIT pendingChanged();
    }
}

bool Approvals::answer(const QString &id, bool allow)
{
    for (const auto &value : std::as_const(m_pending)) {
        const auto request = value.toMap();
        if (request.value("id").toString() != id)
            continue;
        if (allow && !request.value("complete").toBool())
            return false;
        QSaveFile file(QDir(m_directory).filePath(QStringLiteral("answer-%1.json").arg(id)));
        const auto contents = QJsonDocument(QJsonObject{{"allow", allow}}).toJson(QJsonDocument::Compact);
        const bool saved = privateDirectory(m_directory) && file.open(QIODevice::WriteOnly)
            && file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
            && file.write(contents) == contents.size() && file.commit();
        refresh();
        return saved;
    }
    return false;
}
