#pragma once

#include <QString>
#include <QVariant>

// The track a seek refers to. The standard asks for an object path; Spotify sends plain text.
QString mediaTrackPath(const QVariant &id);

// The site a browser is playing from, as the name of a bundled mark, or nothing for other sites.
// The small picture YouTube keeps of a video; empty for every other address.
QUrl mediaPicture(const QString &address);
QString mediaBrand(const QString &address, const QString &title);

// Titles are whatever a page says, sometimes a whole post with line breaks. Every place here shows one line.
QString mediaLine(const QString &text);
