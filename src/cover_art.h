#pragma once

#include <QColor>
#include <QImage>
#include <QNetworkAccessManager>
#include <QObject>
#include <QUrl>
#include <QVariantList>

// The cover of the playing track and the strongest colour in it.
class CoverArt final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QUrl source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(QUrl image READ image NOTIFY toneChanged)
    Q_PROPERTY(QColor tone READ tone NOTIFY toneChanged)
    // Four deep colours, one from each quarter of the picture; empty without a cover.
    Q_PROPERTY(QVariantList colors READ colors NOTIFY toneChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY toneChanged)

public:
    explicit CoverArt(QObject *parent = nullptr) : QObject(parent) {}
    QUrl source() const { return m_source; }
    QUrl image() const { return m_image; }
    QColor tone() const { return m_tone; }
    QVariantList colors() const { return m_colors; }
    static QVariantList quarters(const QImage &image);
    bool ready() const { return m_tone.isValid(); }
    void setSource(const QUrl &source);
    // Invalid for covers without a clear colour, such as black and white photographs.
    static QColor vividTone(const QImage &image);

Q_SIGNALS:
    void sourceChanged();
    void toneChanged();

private:
    void use(const QImage &image);
    void readFile(int tries);
    QNetworkAccessManager m_network;
    QUrl m_source, m_image;
    QColor m_tone;
    QVariantList m_colors;
};
