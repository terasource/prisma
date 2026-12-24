#include "browser_sessions.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QSet>
#include <QUrl>
#include <QtEndian>
#include <lz4.h>

#include <algorithm>

QString webAddress(const QString &address)
{
    const QUrl url(address, QUrl::StrictMode);
    if (!url.isValid() || url.host().isEmpty() || !url.userInfo().isEmpty()
        || (url.scheme() != u"http" && url.scheme() != u"https")) {
        return {};
    }
    return QString::fromUtf8(url.toEncoded());
}

QList<BrowserWindow> readFirefoxWindows(const QByteArray &session)
{
    if (session.size() < 13 || !session.startsWith(QByteArray("mozLz40\0", 8))
        || session.size() > 32 * 1024 * 1024) {
        return {};
    }
    const auto bytes = qFromLittleEndian<quint32>(session.constData() + 8);
    if (bytes == 0 || bytes > 64 * 1024 * 1024) {
        return {};
    }
    QByteArray json(bytes, Qt::Uninitialized);
    if (LZ4_decompress_safe(session.constData() + 12, json.data(), session.size() - 12, json.size()) != json.size()) {
        return {};
    }
    QList<BrowserWindow> result;
    const auto windows = QJsonDocument::fromJson(json).object().value("windows").toArray();
    for (const auto &value : windows) {
        const auto window = value.toObject();
        if (window.value("isPrivate").toBool()) {
            continue;
        }
        BrowserWindow snapshot;
        snapshot.bounds = QRectF(window.value("screenX").toDouble(), window.value("screenY").toDouble(),
                                 window.value("width").toDouble(), window.value("height").toDouble());
        const auto tabs = window.value("tabs").toArray();
        const auto selected = window.value("selected").toInt(1) - 1;
        for (int index = 0; index < tabs.size(); ++index) {
            const auto tab = tabs.at(index).toObject();
            const auto history = tab.value("entries").toArray();
            const int active = tab.value("index").toInt(history.size()) - 1;
            if (active < 0 || active >= history.size()) {
                continue;
            }
            const auto page = history.at(active).toObject();
            const auto url = webAddress(page.value("url").toString());
            if (!url.isEmpty()) {
                snapshot.urls.append(url);
            }
            if (index == selected) {
                snapshot.title = page.value("title").toString();
            }
        }
        if (!snapshot.urls.isEmpty()) {
            result.append(snapshot);
        }
    }
    return result;
}

QList<BrowserWindow> readChromiumWindows(const QByteArray &session)
{
    if (session.size() < 8 || !session.startsWith("SNSS")
        || qFromLittleEndian<quint32>(session.constData() + 4) != 3) {
        return {};
    }
    // Chromium's cleartext command stream. Only IDs used to rebuild live
    // windows and their current navigation are decoded.
    enum Command { TabWindow = 0, TabIndex = 2, Navigation = 6, SelectedNavigation = 7,
                   SelectedTab = 8, WindowType = 9, WindowBounds = 14, TabClosed = 16,
                   WindowClosed = 17, InitialStateMarker = 255 };
    struct Page { QString url; QString title; };
    struct Tab { int window = -1; int order = 0; int selected = -1; QMap<int, Page> history; };
    struct Window { QRectF bounds; int selected = -1; int type = 0; };
    QMap<int, Tab> tabs;
    QMap<int, Window> windows;
    QSet<int> closedWindows;
    bool initialStateComplete = false;
    for (qsizetype offset = 8; offset + 3 <= session.size();) {
        const auto size = qFromLittleEndian<quint16>(session.constData() + offset);
        if (!size || offset + 2 + size > session.size()) {
            break; // The browser may be appending the final command.
        }
        const auto command = quint8(session.at(offset + 2));
        const auto *body = session.constData() + offset + 3;
        const int length = size - 1;
        offset += 2 + size;
        if (command == InitialStateMarker) {
            initialStateComplete = true;
            continue;
        }
        if (length < 4) {
            continue;
        }
        const auto value = [body](int position) { return qFromLittleEndian<qint32>(body + position); };
        const int id = value(0);
        if (command == TabClosed) {
            tabs.remove(id);
        } else if (command == WindowClosed) {
            windows.remove(id);
            closedWindows.insert(id);
        } else if (command == Navigation && length >= 16) {
            const int tab = value(4);
            const int index = value(8);
            const int urlSize = value(12);
            if (id < 0 || id > length - 4 || urlSize < 0 || urlSize > length - 16) {
                continue;
            }
            const auto url = webAddress(QString::fromUtf8(body + 16, urlSize));
            QString title;
            const int titleOffset = 16 + ((urlSize + 3) & ~3);
            if (titleOffset + 4 <= length) {
                const int characters = value(titleOffset);
                if (characters >= 0 && characters <= (length - titleOffset - 4) / 2) {
                    title.reserve(characters);
                    for (int i = 0; i < characters; ++i) {
                        title.append(QChar(qFromLittleEndian<quint16>(body + titleOffset + 4 + i * 2)));
                    }
                }
            }
            tabs[tab].history.insert(index, {url, title});
        } else if (length >= 8) {
            const int item = value(4);
            switch (command) {
            case TabWindow: tabs[item].window = id; windows[id]; break;
            case TabIndex: tabs[id].order = item; break;
            case SelectedNavigation: tabs[id].selected = item; break;
            case SelectedTab: windows[id].selected = item; break;
            case WindowType: windows[id].type = item; break;
            case WindowBounds:
                if (length >= 20) {
                    windows[id].bounds = QRectF(item, value(8), value(12), value(16));
                }
                break;
            default: break;
            }
        }
    }
    if (!initialStateComplete) {
        return {};
    }
    QMap<int, QList<Tab>> byWindow;
    for (const auto &tab : tabs) {
        if (!tab.history.isEmpty() && windows.contains(tab.window) && !closedWindows.contains(tab.window)) {
            byWindow[tab.window].append(tab);
        }
    }
    QList<BrowserWindow> result;
    for (auto iterator = byWindow.begin(); iterator != byWindow.end(); ++iterator) {
        const auto &window = windows.value(iterator.key());
        if (window.type != 0) {
            continue;
        }
        auto &group = iterator.value();
        std::stable_sort(group.begin(), group.end(), [](const Tab &left, const Tab &right) { return left.order < right.order; });
        BrowserWindow snapshot;
        snapshot.bounds = window.bounds;
        for (int index = 0; index < group.size(); ++index) {
            const auto &tab = group.at(index);
            const auto page = tab.history.value(tab.selected, tab.history.last());
            if (!page.url.isEmpty()) {
                snapshot.urls.append(page.url);
            }
            if (index == window.selected) {
                snapshot.title = page.title;
            }
        }
        if (!snapshot.urls.isEmpty()) {
            result.append(snapshot);
        }
    }
    return result;
}
