#include "app_match.h"

#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>

namespace {
// Names can carry invisible marks for the direction of writing, and titles a count of unread messages.
QString plain(QString text)
{
    static const QRegularExpression marks(QStringLiteral("[\\x{200B}-\\x{200F}\\x{202A}-\\x{202E}\\x{2060}-\\x{2069}\\x{FEFF}]"));
    static const QRegularExpression count(QStringLiteral("^[(\\[]\\d+\\+?[)\\]]\\s*"));
    return text.remove(marks).simplified().remove(count).toCaseFolded();
}

// The name alone, or set off from the rest: "Ayşe - WhatsApp" but not "whatsapp nasıl silinir".
bool names(const QString &title, const QString &name)
{
    if (name.size() < 2 || !title.contains(name))
        return false;
    if (title == name)
        return true;
    static const QString marks = QStringLiteral("-–—|·:");
    const auto before = title.chopped(name.size()).trimmed(), after = title.mid(name.size()).trimmed();
    return (title.endsWith(name) && !before.isEmpty() && marks.contains(before.back()))
        || (title.startsWith(name) && !after.isEmpty() && marks.contains(after.front()));
}

QString program(const QStringList &command) { return QFileInfo(command.value(0)).fileName().toCaseFolded(); }
}

QStringList AppMatch::words(const QString &commandLine)
{
    auto list = QProcess::splitCommand(commandLine);
    static const QRegularExpression field(QStringLiteral("^%[a-zA-Z]$"));
    list.removeIf([](const QString &word) { return field.match(word).hasMatch(); });
    while (!list.isEmpty() && (program(list) == u"env" || list.first().contains(u'=')))
        list.removeFirst();
    return list;
}

QStringList AppMatch::running(qint64 pid)
{
    QFile file(QStringLiteral("/proc/%1/cmdline").arg(pid));
    if (pid <= 1 || !file.open(QIODevice::ReadOnly))
        return {};
    auto list = QString::fromUtf8(file.read(64 * 1024)).split(QChar(u'\0'), Qt::SkipEmptyParts);
    if (list.size() == 1)
        list = list.first().split(u' ', Qt::SkipEmptyParts);
    return list;
}

QString AppMatch::better(const QList<Program> &programs, const QString &id, const QString &title, const QStringList &process)
{
    const Program *own = nullptr;
    for (const auto &entry : programs) {
        if (!id.isEmpty() && entry.id.compare(id, Qt::CaseInsensitive) == 0)
            own = &entry;
    }
    if (!id.isEmpty() && (!own || own->command.size() > 1))
        return id; // Already a precise one.
    const auto shown = plain(title);
    if (own && shown.contains(plain(own->name)))
        return id; // "New Tab - Google Chrome" is the browser, whatever it was started for.
    const auto host = own ? program(own->command) : program(process);
    if (host.isEmpty())
        return id;
    const Program *best = nullptr;
    qsizetype length = 0;
    for (const auto &entry : programs) {
        if (&entry == own || entry.command.size() < 2 || program(entry.command) != host)
            continue;
        if (const auto name = plain(entry.name); names(shown, name) && name.size() > length) {
            best = &entry;
            length = name.size();
        }
    }
    if (best)
        return best->id;
    // These run other people's programs; the bare command says nothing about which.
    static const QRegularExpression runner(QStringLiteral("^(?:python|electron|node|java|perl|ruby|mono|wine|bash|sh|gjs|flatpak|dotnet)[\\d.-]*(?:preloader)?$"));
    for (const auto &entry : programs) {
        if (&entry == own || program(entry.command) != program(process) || entry.command.size() <= length)
            continue;
        if (entry.command.size() == 1 ? own || runner.match(host).hasMatch()
                : !std::all_of(entry.command.cbegin() + 1, entry.command.cend(), [&process](const QString &word) { return process.contains(word); }))
            continue;
        best = &entry;
        length = entry.command.size();
    }
    return best ? best->id : id;
}
