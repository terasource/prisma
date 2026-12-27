#include "theme_pack_files.h"
#include <QCoreApplication>
#include <QTemporaryDir>
#include <QFile>
#include <QDebug>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir dir;
    if (!dir.isValid()) return 1;
    ThemePackFiles files;
    const QUrl path = QUrl::fromLocalFile(dir.filePath("sample.prizmatheme"));
    const QString sample = QStringLiteral("{\"format\":\"prizma-theme\",\"version\":1}");
    const auto check = [](bool ok, const char *what) { if (!ok) qCritical() << what; return ok; };
    bool ok = check(files.write(path, sample), "write selected file");
    ok &= check(files.read(path) == sample, "read exactly");
    ok &= check(files.read(QUrl("https://example.com/theme.json")).isEmpty(), "no remote request");
    ok &= check(!files.write(QUrl::fromLocalFile(dir.filePath("sample.sh")), sample), "no arbitrary extension");
    ok &= check(!files.write(path, QString(9000, u'x')) && files.read(path) == sample, "oversize rejected, old file preserved");
    QFile large(dir.filePath("large.json"));
    if (!large.open(QIODevice::WriteOnly)) return 2;
    large.write(QByteArray(9000, 'x')); large.close();
    ok &= check(files.read(QUrl::fromLocalFile(large.fileName())).isEmpty(), "bounded read");
    return ok ? 0 : 3;
}
