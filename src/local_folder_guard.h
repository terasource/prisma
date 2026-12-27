#pragma once

#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSet>
#include <QStorageInfo>
#include <QUrl>
#include <algorithm>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

// Shared fail-closed local folder checks for explicitly selected paths only.
namespace LocalFolderGuard {
inline bool plain(const QString &text, qsizetype maximum)
{
    return !text.isEmpty() && text.size() <= maximum
        && std::none_of(text.cbegin(), text.cend(), [](QChar ch) {
            return ch.category() == QChar::Other_Control || ch.category() == QChar::Other_Format;
        });
}

inline bool validName(const QString &name)
{
    return plain(name, 255) && name != u"." && name != u".." && !name.contains(u'/') && !name.contains(u'\\');
}

inline QString pathFromUrl(const QUrl &url)
{
    if (!url.isLocalFile() || !url.host().isEmpty() || url.hasQuery() || url.hasFragment())
        return {};
    const auto raw = QDir::fromNativeSeparators(url.toLocalFile());
    const auto parts = raw.split(u'/');
    // Do not normalize away dot segments, even when they resolve inside the directory.
    if (!plain(raw, 4096) || parts.contains(QStringLiteral(".")) || parts.contains(QStringLiteral(".."))
            || !QDir::isAbsolutePath(raw) || raw.startsWith(u"//"))
        return {};
    return QDir::cleanPath(raw);
}

inline bool localVolume(const QString &path)
{
    const QStorageInfo volume(path);
    static const QSet<QByteArray> localTypes{
        "ext2", "ext3", "ext4", "btrfs", "xfs", "zfs", "f2fs", "jfs", "reiserfs",
        "tmpfs", "ramfs", "overlay", "apfs", "hfs", "hfsplus", "ntfs", "ntfs3",
        "refs", "fat", "fat32", "vfat", "msdos", "exfat", "ufs"
    };
    return volume.isValid() && volume.isReady() && localTypes.contains(volume.fileSystemType().toLower());
}

inline bool localFolder(const QString &path)
{
    if (path.isEmpty() || !QDir::isAbsolutePath(path) || path.startsWith(u"//"))
        return false;
    // Fail closed rather than touching uncertain/network filesystems. In particular,
    // mapped Windows network drives may otherwise report a misleading FS type.
#ifdef Q_OS_WIN
    if (!QRegularExpression(QStringLiteral("^[A-Za-z]:/")).match(path).hasMatch())
        return false;
    const auto root = QDir::toNativeSeparators(path.left(3));
    const auto kind = GetDriveTypeW(reinterpret_cast<LPCWSTR>(root.utf16()));
    if (kind != DRIVE_FIXED && kind != DRIVE_REMOVABLE && kind != DRIVE_RAMDISK)
        return false;
#endif
    // Check ancestors root-first. A symlink in a parent must never cause a
    // scan of its target. Collecting the parent names here is lexical only.
    QStringList ancestors;
    auto parent = path;
    while (true) {
        ancestors.prepend(parent);
        const auto next = QDir::cleanPath(QFileInfo(parent).absolutePath());
        if (next == parent)
            break;
        parent = next;
    }
    for (const auto &ancestor : ancestors) {
        const QFileInfo info(ancestor);
        if (info.isSymLink() || info.isJunction())
            return false;
    }
    if (!localVolume(path))
        return false;
    const QFileInfo folder(path);
    if (!folder.exists() || !folder.isDir() || !folder.isReadable())
        return false;
#ifdef Q_OS_WIN
    return QString::compare(folder.canonicalFilePath(), path, Qt::CaseInsensitive) == 0;
#else
    return folder.canonicalFilePath() == path;
#endif
}

} // namespace LocalFolderGuard
