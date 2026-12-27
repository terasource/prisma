#pragma once

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QUrl>

// Delayed operations may not resume just because private mode later ends.
class CaptureEpoch final
{
public:
    using Token = quint64;
    Token begin() { return ++m_value; }
    void invalidate() { ++m_value; }
    bool allows(Token token, bool allowed) const { return allowed && token == m_value; }
private:
    Token m_value = 0;
};

// Spectacle writes into a fresh private directory first. Only a successfully
// decoded, current request is allowed to promote the owned file into Pictures.
class ScreenshotStage final
{
public:
    ScreenshotStage() : m_directory(QDir::tempPath() + QStringLiteral("/prizma-spectacle-XXXXXX")) {}
    bool isValid() const { return m_directory.isValid(); }
    QString path() const { return m_directory.filePath(QStringLiteral("capture.png")); }
    bool discard() { return !m_directory.isValid() || m_directory.remove(); }
    QUrl promote(const CaptureEpoch &guard, CaptureEpoch::Token token, bool allowed,
                 const QString &folder, const QString &fileName) const
    {
        if (!guard.allows(token, allowed) || !isValid() || !QDir::isAbsolutePath(folder) || QFileInfo(fileName).fileName() != fileName
            || !fileName.endsWith(QStringLiteral(".png"), Qt::CaseInsensitive)) return {};
        const QFileInfo input(path());
        if (!input.isFile() || input.isSymLink() || !QDir().mkpath(folder)) return {};
        QFile source(input.absoluteFilePath());
        if (!source.open(QIODevice::ReadOnly)) return {};
        const auto stem = QFileInfo(fileName).completeBaseName();
        for (int i = 0; i < 1000; ++i) {
            const auto name = i ? QStringLiteral("%1-%2.png").arg(stem).arg(i) : fileName;
            const auto target = QDir(folder).filePath(name);
            const QFileInfo existing(target);
            if (existing.exists() || existing.isSymLink()) continue;
            // Exclusive creation also closes the race with another file
            // appearing after the existence check.
            QFile destination(target);
            if (!destination.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
                const QFileInfo nowExists(target);
                if (nowExists.exists() || nowExists.isSymLink()) continue;
                return {};
            }
            bool copied = true;
            while (!source.atEnd()) {
                const auto chunk = source.read(64 * 1024);
                if (chunk.isEmpty() || destination.write(chunk) != chunk.size()) {
                    copied = false;
                    break;
                }
            }
            if (copied && destination.flush() && destination.size() == source.size())
                return QUrl::fromLocalFile(target);
            destination.remove(); // Only the file this transaction created.
            return {};
        }
        return {};
    }
private:
    QTemporaryDir m_directory;
};
