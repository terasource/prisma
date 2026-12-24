#include "browser_sessions.h"

#include <QByteArray>
#include <QStringList>
#include <QtEndian>
#include <lz4.h>

#include <cstdio>

namespace {
template<typename Integer>
QByteArray wire(Integer number)
{
    const auto little = qToLittleEndian(number);
    return QByteArray(reinterpret_cast<const char *>(&little), sizeof(little));
}

QByteArray command(char id, const QByteArray &body)
{
    return wire<quint16>(1 + body.size()) + QByteArray(1, id) + body;
}

QByteArray navigation(int tab, int index, QByteArray url)
{
    QByteArray data = wire<qint32>(tab) + wire<qint32>(index) + wire<qint32>(url.size()) + url;
    data.append(QByteArray((4 - url.size() % 4) % 4, char(0)));
    data.append(wire<qint32>(0));
    return command(6, wire<quint32>(data.size()) + data);
}

bool firefoxOnlyKeepsCurrentPublicTabs()
{
    const QByteArray json = R"JSON({"windows":[
        {"width":1000,"height":700,"selected":2,"tabs":[
            {"index":1,"entries":[{"url":"https://one.example/"},{"url":"https://forward.example/"}]},
            {"index":1,"entries":[{"url":"https://two.example/work","title":"Two"}]},
            {"index":1,"entries":[{"url":"about:logins"}]},
            {"index":1,"entries":[{"url":"https://user:pass@hidden.example/"}]}
        ]},
        {"isPrivate":true,"tabs":[{"index":1,"entries":[{"url":"https://private.example/"}]}]}
    ]})JSON";
    QByteArray compressed(LZ4_compressBound(json.size()), char(0));
    compressed.resize(LZ4_compress_default(json.constData(), compressed.data(), json.size(), compressed.size()));
    const auto windows = readFirefoxWindows(QByteArray("mozLz40\0", 8) + wire<quint32>(json.size()) + compressed);
    return windows.size() == 1 && windows.first().title == u"Two"
        && windows.first().urls == QStringList{QStringLiteral("https://one.example/"), QStringLiteral("https://two.example/work")};
}

bool chromeRespectsOrderSelectionAndClosedTabs()
{
    QByteArray raw = QByteArray("SNSS") + wire<quint32>(3);
    raw += command(255, {});
    raw += command(0, wire<qint32>(1) + wire<qint32>(10));
    raw += command(0, wire<qint32>(1) + wire<qint32>(11));
    raw += command(0, wire<qint32>(1) + wire<qint32>(12));
    raw += command(2, wire<qint32>(10) + wire<qint32>(1));
    raw += command(2, wire<qint32>(11) + wire<qint32>(0));
    raw += navigation(10, 0, "https://previous.example/");
    raw += navigation(10, 1, "https://current.example/");
    raw += navigation(11, 0, "https://first.example/");
    raw += navigation(12, 0, "https://closed.example/");
    raw += command(7, wire<qint32>(10) + wire<qint32>(1));
    raw += command(16, wire<qint32>(12) + QByteArray(12, char(0)));
    const auto windows = readChromiumWindows(raw);
    return windows.size() == 1
        && windows.first().urls == QStringList{QStringLiteral("https://first.example/"), QStringLiteral("https://current.example/")};
}
}

int main()
{
    if (!firefoxOnlyKeepsCurrentPublicTabs() || !chromeRespectsOrderSelectionAndClosedTabs()
        || !readFirefoxWindows("garbage").isEmpty() || !readChromiumWindows("garbage").isEmpty()) {
        std::fputs("Browser session parser regression\n", stderr);
        return 1;
    }
    std::puts("Firefox and Chromium session fixtures passed");
    return 0;
}
