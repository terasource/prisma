#pragma once

#include <QString>
#include <QDir>
#include <QRegularExpression>
#include <QUrl>

namespace ClipboardKinds {
inline QString describe(const QString &text)
{
    const QString trimmed = text.trimmed();
    static const QRegularExpression color(QStringLiteral("^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$"));
    static const QRegularExpression link(QStringLiteral("^https?://\\S+$"));
    static const QRegularExpression path(QStringLiteral("^(?:/|~/|file://|[A-Za-z]:[/\\\\])[^\\n]+$"));
    static const QRegularExpression code(QStringLiteral("[{};]\\s*(?:\\n|$)|^\\s*(?:def|class|func|import|#include|const|let|var|if|for)\\b"),
                                         QRegularExpression::MultilineOption);
    if (color.match(trimmed).hasMatch()) return QStringLiteral("color");
    if (link.match(trimmed).hasMatch()) return QStringLiteral("link");
    if (path.match(trimmed).hasMatch()) return QStringLiteral("path");
    if (code.match(trimmed.left(4000)).hasMatch()) return QStringLiteral("code");
    return QStringLiteral("text");
}

// Only a genuine, uniformly local MIME URL list receives the file MIME treatment.
// A typed path remains text; never open, stat or read it.
inline bool localFileMime(const QList<QUrl> &urls)
{
    if (urls.isEmpty() || urls.size() > 32) return false;
    for (const auto &url : urls) {
        const auto path = url.toLocalFile();
        if (!url.isValid() || !url.isLocalFile() || !url.host().isEmpty() || path.isEmpty()
            || !QDir::isAbsolutePath(path) || path.startsWith(u"//") || path.startsWith(u"\\\\") || url.toEncoded().size() > 4096)
            return false;
    }
    return true;
}
}
