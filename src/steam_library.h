#pragma once
#include <QElapsedTimer>
#include <QSet>
#include <QMap>
#include <utility>
#include <QDir>
#include <QFile>
#include <QFutureWatcher>
#include <QRegularExpression>
#include <QSettings>
#include <QVariantList>
#include <QtConcurrentRun>

// The launcher loads the local Steam catalogue only when first used.
class SteamLibrary final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList games READ games NOTIFY changed)
public:
    QVariantList games() const { return m_games; }
    Q_INVOKABLE void refresh()
    {
        if (!m_enabled || m_worker.isRunning() || (m_age.isValid() && m_age.elapsed() < 60000)) return;
        m_age.start();
        m_worker.setFuture(QtConcurrent::run([] {
#ifdef Q_OS_WIN
            const QStringList roots{QSettings("HKEY_CURRENT_USER\\Software\\Valve\\Steam", QSettings::NativeFormat).value("SteamPath").toString()};
#else
            const auto home = QDir::homePath();
            const QStringList roots{home + "/.local/share/Steam", home + "/.steam/steam", home + "/.var/app/com.valvesoftware.Steam/data/Steam"};
#endif
            return scan(roots);
        }));
    }
    explicit SteamLibrary(bool enabled = true) : m_enabled(enabled)
    {
        connect(&m_worker, &QFutureWatcherBase::finished, this, [this] {
            m_games = m_worker.result();
            Q_EMIT changed();
        });
    }
    static QVariantList scan(const QStringList &roots)
    {
        auto read = [](const QString &path) {
            QFile file(path);
            return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.read(1024 * 1024)) : QString();
        };
        const QRegularExpression pathPattern(R"vdf("path"\s+"([^"]+)")vdf");
        const QRegularExpression namePattern(R"vdf("name"\s+"([^"]+)")vdf");
        const QRegularExpression filePattern(R"(^appmanifest_([1-9][0-9]{0,9})\.acf$)");
        QSet<QString> libraries;
        for (const auto &root : roots) {
            if (root.isEmpty()) continue;
            const auto path = QDir(root + "/steamapps").canonicalPath();
            if (path.isEmpty() || libraries.contains(path)) continue;
            libraries.insert(path);
            const auto config = read(path + "/libraryfolders.vdf");
            auto matches = pathPattern.globalMatch(config);
            while (matches.hasNext()) {
                const auto dir = QDir::fromNativeSeparators(matches.next().captured(1).replace("\\\\", "\\"));
                if (QDir::isAbsolutePath(dir) && !dir.startsWith("//")) libraries.insert(dir + "/steamapps");
            }
        }
        QMap<QString,QVariantMap> apps;
        for (const auto &library : libraries) {
            const QDir dir(library);
            for (const auto &file : dir.entryList({"appmanifest_*.acf"}, QDir::Files | QDir::NoSymLinks)) {
                const auto id = filePattern.match(file).captured(1);
                if (id.isEmpty()) continue;
                const auto name = namePattern.match(read(dir.filePath(file))).captured(1).trimmed();
                if (!name.isEmpty()) apps.insert(id, {{"name", name}, {"steamId", id}});
            }
        }
        QVariantList result;
        for (const auto &app : std::as_const(apps)) result.append(app);
        return result;
    }
Q_SIGNALS:
    void changed();
private:
    bool m_enabled = true;
    QElapsedTimer m_age;
    QFutureWatcher<QVariantList> m_worker;
    QVariantList m_games;
};
