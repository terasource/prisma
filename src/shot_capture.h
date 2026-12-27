#pragma once

#include <QDir>
#include <QFile>
#include <QImage>
#include <QSet>
#include <QTemporaryDir>
#include <QTemporaryFile>
#include <QUrl>
#include <functional>
#include <memory>

struct ShotCaptureFrame { QImage image; QString error; };
struct ShotCaptureResult { QUrl file; QString error; };

// Own only captures created explicitly in this session, never external images.
// Source is injectable: tests do not need a real screen or permission prompt.
class ShotCaptureStore final
{
public:
    using Source = std::function<ShotCaptureFrame()>;
    ShotCaptureResult capture(bool allowed, const Source &source)
    {
        if (!allowed || !source) return {{}, QStringLiteral("blocked")};
        if (m_files.size() >= 20) return {{}, QStringLiteral("limit")};
        const auto frame = source();
        if (!frame.error.isEmpty()) return {{}, frame.error};
        const auto &image = frame.image;
        if (image.isNull() || qint64(image.width()) * image.height() > 40000000)
            return {{}, QStringLiteral("unavailable")};
        if (!m_folder) m_folder = std::make_unique<QTemporaryDir>(QDir::tempPath() + QStringLiteral("/prizma-shots-XXXXXX"));
        if (!m_folder->isValid()) { m_folder.reset(); return {{}, QStringLiteral("storage")}; }
        QTemporaryFile file(m_folder->filePath(QStringLiteral("screen-XXXXXX.png")));
        if (!file.open() || !image.save(&file, "PNG") || !file.flush() || file.size() > 80 * 1024 * 1024)
            return {{}, QStringLiteral("storage")};
        const auto path = file.fileName();
        file.setAutoRemove(false);
        m_files.insert(path);
        return {QUrl::fromLocalFile(path), {}};
    }
    bool owns(const QUrl &file) const
    {
        return file.isLocalFile() && file.host().isEmpty() && m_files.contains(file.toLocalFile());
    }
    bool hasFiles() const { return !m_files.isEmpty(); }
    bool remove(const QUrl &file)
    {
        if (!owns(file) || !QFile::remove(file.toLocalFile())) return false;
        m_files.remove(file.toLocalFile());
        return true;
    }
    void clear() { m_files.clear(); m_folder.reset(); }
private:
    std::unique_ptr<QTemporaryDir> m_folder;
    QSet<QString> m_files;
};
