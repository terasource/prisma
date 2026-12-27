#pragma once

#include <QByteArray>
#include <QUrl>
#include <QVariantList>

namespace PlannerIcs {
struct Result {
    QVariantList events;
    int skipped = 0;
    QString error;
};
Result parse(const QByteArray &bytes);
Result readLocal(const QUrl &url);
}
