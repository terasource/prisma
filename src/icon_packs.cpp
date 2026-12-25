#include "icon_packs.h"

#include <K7Zip>
#include <KArchiveDirectory>
#include <KArchiveFile>
#include <KIconLoader>
#include <KIconTheme>
#include <KTar>
#include <KZip>
#include <QCollator>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QRegularExpression>
#include <QSet>
#include <QTemporaryDir>
#include <QtConcurrentRun>

#include <algorithm>

namespace {
constexpr int mostFiles = 200000;
constexpr qint64 mostBytes = 1024LL * 1024 * 1024, largestPicture = 8 * 1024 * 1024;

bool isPicture(const QString &name)
{
    static const QStringList kinds{QStringLiteral("svg"), QStringLiteral("svgz"), QStringLiteral("png"), QStringLiteral("webp"),
                                   QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("ico")};
    return kinds.contains(QFileInfo(name).suffix().toLower());
}

bool wanted(const QString &name)
{
    return isPicture(name) || name == u"index.theme";
}

bool plainName(const QString &name)
{
    return !name.isEmpty() && !name.startsWith(u'.') && !name.contains(u'/') && !name.contains(u'\\') && name.size() < 200;
}

struct Copy {
    int files = 0;
    qint64 bytes = 0;
    QList<QPair<QString, QString>> links; // Made after every folder, so none is ever written through.

    bool take(const QString &path, const QByteArray &data)
    {
        bytes += data.size();
        if (++files > mostFiles || bytes > mostBytes)
            return false;
        QFile file(path);
        return file.open(QIODevice::WriteOnly | QIODevice::NewOnly) && file.write(data) == data.size();
    }
    // `folder` is the place inside the pack, `target` the real folder on the disk.
    bool archive(const KArchiveDirectory *directory, const QString &folder, const QString &root, int depth = 0)
    {
        const auto place = folder.isEmpty() ? root : root + u'/' + folder;
        if (depth > 12 || !QDir().mkpath(place))
            return false;
        for (const auto &name : directory->entries()) {
            const auto *entry = directory->entry(name);
            if (!entry || !plainName(name))
                continue;
            const auto inner = folder.isEmpty() ? name : folder + u'/' + name;
            if (const auto target = entry->symLinkTarget(); !target.isEmpty()) {
                if (IconPacks::safeLink(folder, target))
                    links.append({root + u'/' + inner, target});
            } else if (entry->isDirectory()) {
                if (!archive(static_cast<const KArchiveDirectory *>(entry), inner, root, depth + 1))
                    return false;
            } else if (const auto *file = static_cast<const KArchiveFile *>(entry); wanted(name) && file->size() <= largestPicture) {
                if (!take(place + u'/' + name, file->data()))
                    return false;
            }
        }
        return true;
    }
    bool folder(const QString &source, const QString &inside, const QString &root, int depth = 0)
    {
        const auto place = inside.isEmpty() ? root : root + u'/' + inside;
        if (depth > 12 || !QDir().mkpath(place))
            return false;
        const auto entries = QDir(source).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot);
        for (const auto &entry : entries) {
            const auto name = entry.fileName();
            if (!plainName(name))
                continue;
            const auto inner = inside.isEmpty() ? name : inside + u'/' + name;
            if (entry.isSymLink() && IconPacks::safeLink(inside, entry.readSymLink())) {
                links.append({root + u'/' + inner, entry.readSymLink()});
            } else if (entry.isDir() && !entry.isSymLink()) {
                if (!folder(entry.filePath(), inner, root, depth + 1))
                    return false;
            } else if (entry.isFile() && wanted(name) && entry.size() <= largestPicture) {
                QFile file(entry.filePath());
                if (file.open(QIODevice::ReadOnly) && !take(place + u'/' + name, file.readAll()))
                    return false;
            }
        }
        return true;
    }
};
}

struct IconPacks::Pack {
    std::unique_ptr<KIconTheme> theme;
    QHash<QString, QString> loose; // Without a theme file: the largest picture of every name.
};

IconPacks::IconPacks(const QStringList &system, const QString &own, QObject *parent) : QObject(parent), m_system(system), m_own(own) {}
IconPacks::~IconPacks() = default;

bool IconPacks::safeLink(const QString &folder, const QString &target)
{
    if (target.isEmpty() || QDir::isAbsolutePath(target) || target.contains(u'\\'))
        return false;
    // Steps up may only lead the way, and never above the pack.
    int up = 0;
    bool down = false;
    for (const auto &part : target.split(u'/', Qt::SkipEmptyParts)) {
        if (part == u"..") {
            if (down)
                return false;
            ++up;
        } else if (part != u".") {
            down = true;
        }
    }
    return down && up <= folder.split(u'/', Qt::SkipEmptyParts).size();
}

QVariantList IconPacks::list(const QStringList &system, const QString &own)
{
    QVariantList packs;
    QSet<QString> seen;
    const auto collect = [&](const QString &folder, bool imported) {
        const auto entries = folder.isEmpty() ? QStringList() : QDir(folder).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const auto &name : entries) {
            const auto id = (imported ? QStringLiteral("own:") : QStringLiteral("theme:")) + name;
            if (seen.contains(id))
                continue;
            if (!imported) {
                // Plain fallbacks and cursor sets are not packs.
                QFile index(folder + u'/' + name + QStringLiteral("/index.theme"));
                if (name == u"hicolor" || name == u"locolor" || name == u"default" || !index.open(QIODevice::ReadOnly) || !index.read(262144).contains("\nDirectories="))
                    continue;
            }
            seen.insert(id);
            packs.append(QVariantMap{{"id", id}, {"name", QString(name).replace(u'_', u' ')}, {"imported", imported}, {"folder", folder}});
        }
    };
    collect(own, true);
    for (const auto &folder : system)
        collect(folder, false);
    // Light and dark twins would only fill the list; the plain one stands for them.
    static const QRegularExpression twin(QStringLiteral("^(.*?)[-_ ](?:dark|light)$"), QRegularExpression::CaseInsensitiveOption);
    packs.removeIf([&seen](const QVariant &entry) {
        const auto pack = entry.toMap();
        const auto match = twin.match(pack.value("id").toString());
        if (match.hasMatch() && (seen.contains(match.captured(1)) || seen.contains(match.captured(1).toLower())))
            return true;
        if (pack.value("imported").toBool())
            return false;
        // Sets made only of small symbols have nothing to show at this size.
        const KIconTheme theme(pack.value("id").toString().section(u':', 1), {}, pack.value("folder").toString());
        return !theme.isValid() || theme.isHidden() || theme.iconPathByName(QStringLiteral("system-file-manager"), 128, KIconLoader::MatchBest).isEmpty()
            || theme.iconPathByName(QStringLiteral("preferences-system"), 128, KIconLoader::MatchBest).isEmpty();
    });
    QCollator order;
    order.setCaseSensitivity(Qt::CaseInsensitive);
    std::stable_sort(packs.begin(), packs.end(), [&order](const QVariant &a, const QVariant &b) {
        const auto left = a.toMap(), right = b.toMap();
        if (left.value("imported") != right.value("imported"))
            return left.value("imported").toBool();
        return order.compare(left.value("name").toString(), right.value("name").toString()) < 0;
    });
    return packs;
}

QVariantList IconPacks::packs()
{
    if (!m_listed) {
        m_listed = true;
        auto *watcher = new QFutureWatcher<QVariantList>(this);
        connect(watcher, &QFutureWatcher<QVariantList>::finished, this, [this, watcher] {
            watcher->deleteLater();
            m_packs = watcher->result();
            Q_EMIT changed();
        });
        watcher->setFuture(QtConcurrent::run(&IconPacks::list, m_system, m_own));
    }
    return m_packs;
}

IconPacks::Pack *IconPacks::pack(const QString &id)
{
    const auto known = m_open.find(id.toStdString());
    if (known != m_open.end())
        return known->second.get();
    const auto name = id.section(u':', 1);
    auto opened = std::make_unique<Pack>();
    if (plainName(name)) {
        const auto folders = id.startsWith(u"own:") ? QStringList{m_own} : id.startsWith(u"theme:") ? m_system : QStringList();
        for (const auto &folder : folders) {
            const auto place = folder + u'/' + name;
            if (folder.isEmpty() || !QFileInfo(place).isDir())
                continue;
            if (QFile::exists(place + QStringLiteral("/index.theme"))) {
                opened->theme = std::make_unique<KIconTheme>(name, QString(), folder);
                if (opened->theme->isValid())
                    break;
                opened->theme.reset();
            }
            QHash<QString, qint64> sizes;
            QDirIterator files(place, QDir::Files, QDirIterator::Subdirectories);
            for (int count = 0; files.hasNext() && count < mostFiles; ++count) {
                const auto file = files.nextFileInfo();
                const auto key = file.completeBaseName().toLower();
                const auto weight = file.suffix().startsWith(u"svg") ? largestPicture + file.size() : file.size();
                if (isPicture(file.fileName()) && weight > sizes.value(key, -1)) {
                    sizes.insert(key, weight);
                    opened->loose.insert(key, file.filePath());
                }
            }
            break;
        }
    }
    return m_open.emplace(id.toStdString(), std::move(opened)).first->second.get();
}

QString IconPacks::path(const QString &id, const QStringList &names)
{
    const auto key = id + u'\n' + names.join(u'\n');
    if (const auto found = m_found.constFind(key); found != m_found.cend())
        return *found;
    auto *open = pack(id);
    QString result;
    for (const auto &name : names) {
        // Programs are named "org.kde.dolphin", "Dolphin" or "dolphin", depending on who names them.
        for (const auto &spelling : {name, name.toLower(), name.section(u'.', -1).toLower()}) {
            if (!plainName(spelling))
                continue;
            result = open->theme ? open->theme->iconPathByName(spelling, 128, KIconLoader::MatchBest) : open->loose.value(spelling.toLower());
            if (!result.isEmpty())
                break;
        }
        if (!result.isEmpty())
            break;
    }
    m_found.insert(key, result);
    return result;
}

QStringList IconPacks::unpack(const QString &source, const QString &own)
{
    const QFileInfo info(source);
    if (own.isEmpty() || !info.exists() || !QDir().mkpath(own))
        return {};
    // Unpacked beside the others, so moving it into place is one step.
    QTemporaryDir temporary(own + QStringLiteral("/.new-XXXXXX"));
    if (!temporary.isValid())
        return {};
    Copy copy;
    auto title = info.fileName();
    if (info.isDir()) {
        if (!copy.folder(info.filePath(), {}, temporary.path()))
            return {};
    } else {
        std::unique_ptr<KArchive> archive;
        if (title.endsWith(u".zip", Qt::CaseInsensitive))
            archive = std::make_unique<KZip>(source);
        else if (title.endsWith(u".7z", Qt::CaseInsensitive))
            archive = std::make_unique<K7Zip>(source);
        else
            archive = std::make_unique<KTar>(source);
        if (!archive->open(QIODevice::ReadOnly) || !copy.archive(archive->directory(), {}, temporary.path()))
            return {};
        static const QRegularExpression ending(QStringLiteral("\\.(?:zip|7z|tgz|txz|tar(?:\\.\\w+)?)$"), QRegularExpression::CaseInsensitiveOption);
        title.remove(ending);
    }
    for (const auto &[path, target] : std::as_const(copy.links)) {
        if (!QFileInfo(path).isSymLink() && !QFileInfo::exists(path))
            QFile::link(target, path);
    }
    // An archive may hold several themes, each with its own theme file; or just loose pictures.
    QStringList found;
    const auto look = [&found](auto &&self, const QString &folder, int depth) -> void {
        if (QFile::exists(folder + QStringLiteral("/index.theme"))) {
            found.append(folder);
            return;
        }
        if (depth < 3) {
            for (const auto &name : QDir(folder).entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks))
                self(self, folder + u'/' + name, depth + 1);
        }
    };
    look(look, temporary.path(), 0);
    if (found.isEmpty()) {
        if (copy.files == 0)
            return {};
        found.append(temporary.path());
    }
    QStringList names;
    for (const auto &folder : std::as_const(found)) {
        auto name = folder == temporary.path() ? title : QFileInfo(folder).fileName();
        if (!plainName(name))
            name = QStringLiteral("paket");
        const auto wished = name;
        for (int i = 2; QFileInfo::exists(own + u'/' + name); ++i)
            name = wished + QStringLiteral("-%1").arg(i);
        if (folder == temporary.path())
            temporary.setAutoRemove(false);
        if (QDir().rename(folder, own + u'/' + name))
            names.append(name);
        else
            temporary.setAutoRemove(true);
    }
    return names;
}

void IconPacks::bring(const QUrl &source)
{
    if (m_busy || !source.isLocalFile())
        return;
    m_busy = true;
    Q_EMIT changed();
    auto *watcher = new QFutureWatcher<QStringList>(this);
    connect(watcher, &QFutureWatcher<QStringList>::finished, this, [this, watcher] {
        watcher->deleteLater();
        m_busy = m_listed = false;
        m_found.clear();
        Q_EMIT changed();
        Q_EMIT brought(watcher->result());
    });
    watcher->setFuture(QtConcurrent::run(&IconPacks::unpack, source.toLocalFile(), m_own));
}

bool IconPacks::remove(const QString &id)
{
    const auto name = id.section(u':', 1);
    if (!id.startsWith(u"own:") || !plainName(name) || m_own.isEmpty())
        return false;
    const auto done = QFile::moveToTrash(m_own + u'/' + name);
    m_open.erase(id.toStdString());
    m_found.clear();
    m_listed = false;
    Q_EMIT changed();
    return done;
}
