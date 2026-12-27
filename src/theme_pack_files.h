#pragma once

#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QSaveFile>
#include <QUrl>

// Only invoked from a user-selected local theme file dialog. QML validates the
// complete declarative theme before installation; this boundary handles bytes.
class ThemePackFiles final : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QString read(const QUrl &url) const
    {
        const auto path = localPath(url);
        const QFileInfo info(path);
        if (path.isEmpty() || !info.isFile() || info.isSymLink() || info.size() > limit)
            return {};
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly)) return {};
        const auto bytes = file.read(limit + 1);
        return bytes.size() <= limit ? QString::fromUtf8(bytes) : QString();
    }
    Q_INVOKABLE bool write(const QUrl &url, const QString &json) const
    {
        const auto path = localPath(url);
        const QFileInfo info(path);
        const auto bytes = json.toUtf8();
        if (path.isEmpty() || (info.exists() && (!info.isFile() || info.isSymLink())) || bytes.size() > limit)
            return false;
        const auto document = QJsonDocument::fromJson(bytes);
        if (!document.isObject() || document.object().value("format") != QJsonValue("prizma-theme")
            || document.object().value("version") != QJsonValue(1)) return false;
        QSaveFile file(path);
        return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
    }
private:
    static constexpr qint64 limit = 8192;
    static QString localPath(const QUrl &url)
    {
        if (!url.isLocalFile() || !url.host().isEmpty()) return {};
        const auto path = url.toLocalFile();
        const QFileInfo info(path);
        if (!info.isAbsolute() || !(info.suffix().compare("json", Qt::CaseInsensitive) == 0
            || info.suffix().compare("prizmatheme", Qt::CaseInsensitive) == 0)) return {};
        return path;
    }
};
