#pragma once

#include <QString>
#include <QVariantList>

// The pictures in Klipper's stored history, newest first: {path, width, height, name}. Read only.
QVariantList klipperImages(const QString &folder, int most);
