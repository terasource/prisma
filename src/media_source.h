#pragma once

#include <QString>

// The site a browser is playing from, as the name of a bundled mark, or nothing for other sites.
QString mediaBrand(const QString &address, const QString &title);
