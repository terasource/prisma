#pragma once

#include <QString>
#include <QVariant>

// The track a seek refers to. The standard asks for an object path; Spotify sends plain text.
QString mediaTrackPath(const QVariant &id);

// The site a browser is playing from, as the name of a bundled mark, or nothing for other sites.
QString mediaBrand(const QString &address, const QString &title);
