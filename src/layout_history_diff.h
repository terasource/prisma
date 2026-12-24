#pragma once

#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QVariantList>

// Compare saved snapshots, not live windows. Never guess which of several
// windows from the same application was moved when no unique match exists.
inline QVariantList compareWorkspaceVersions(const QJsonArray &older, const QJsonArray &current)
{
    QVector<int> matched(older.size(), -1);
    QVector<bool> taken(current.size(), false);
    const auto matchUnique = [&](auto keyFor) {
        QHash<QString, QList<int>> from, to;
        for (int i = 0; i < older.size(); ++i)
            if (matched[i] < 0)
                from[keyFor(older.at(i).toObject())].append(i);
        for (int i = 0; i < current.size(); ++i)
            if (!taken[i])
                to[keyFor(current.at(i).toObject())].append(i);
        for (auto it = from.cbegin(); it != from.cend(); ++it) {
            const auto destinations = to.value(it.key());
            if (!it.key().isEmpty() && it.value().size() == 1 && destinations.size() == 1) {
                matched[it.value().first()] = destinations.first();
                taken[destinations.first()] = true;
            }
        }
    };
    matchUnique([](const QJsonObject &w) { return w.value("id").toString(); });
    matchUnique([](const QJsonObject &w) {
        const auto app = w.value("app").toString().toCaseFolded();
        const auto title = w.value("title").toString();
        return app.isEmpty() || title.isEmpty() ? QString{} : app + u'\n' + title;
    });

    const auto output = [](const QJsonObject &w) {
        return w.value("output").toObject().value("name").toString();
    };
    const auto app = [](const QJsonObject &w) { return w.value("app").toString().toCaseFolded(); };
    const auto title = [](const QJsonObject &w) {
        const auto caption = w.value("title").toString();
        return caption.isEmpty() ? w.value("app").toString() : caption;
    };
    QHash<QString, int> unpairedOld, unpairedNew;
    for (int i = 0; i < older.size(); ++i)
        if (matched[i] < 0)
            ++unpairedOld[app(older.at(i).toObject())];
    for (int i = 0; i < current.size(); ++i)
        if (!taken[i])
            ++unpairedNew[app(current.at(i).toObject())];

    QVariantList rows;
    for (int i = 0; i < older.size(); ++i) {
        const auto old = older.at(i).toObject();
        if (matched[i] < 0) {
            if (app(old).isEmpty() || !unpairedNew.contains(app(old)))
                rows.append(QVariantMap{{"kind", "removed"}, {"title", title(old)}, {"from", output(old)}});
            continue;
        }
        const auto now = current.at(matched[i]).toObject();
        if (output(old) != output(now)) {
            rows.append(QVariantMap{{"kind", "monitor"}, {"title", title(now)}, {"from", output(old)}, {"to", output(now)}});
        } else if (old.value("geometry") != now.value("geometry") || old.value("desktopIds") != now.value("desktopIds")
                   || old.value("maximize") != now.value("maximize") || old.value("fullscreen") != now.value("fullscreen")) {
            rows.append(QVariantMap{{"kind", "geometry"}, {"title", title(now)}, {"to", output(now)}});
        }
    }
    for (int i = 0; i < current.size(); ++i) {
        if (taken[i])
            continue;
        const auto now = current.at(i).toObject();
        if (app(now).isEmpty() || !unpairedOld.contains(app(now)))
            rows.append(QVariantMap{{"kind", "added"}, {"title", title(now)}, {"to", output(now)}});
    }
    auto ambiguous = unpairedOld.keys();
    ambiguous.sort();
    for (const auto &name : ambiguous) {
        if (!name.isEmpty() && unpairedNew.contains(name))
            rows.append(QVariantMap{{"kind", "uncertain"}, {"title", name},
                {"older", unpairedOld.value(name)}, {"current", unpairedNew.value(name)}});
    }
    return rows;
}
