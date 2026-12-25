#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QVariantList>

// The words of the song that plays, from lrclib.net. Only the title and the artist are sent, and only when asked.
class Lyrics final : public QObject
{
    Q_OBJECT
    // Each { at, text }; at is -1 in words without times.
    Q_PROPERTY(QVariantList lines READ lines NOTIFY changed)
    // "", "loading", "ready", "plain", "none" or "offline".
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString song READ song NOTIFY changed)

public:
    // Without a folder nothing is fetched or kept.
    explicit Lyrics(const QString &folder, QObject *parent = nullptr);
    QVariantList lines() const { return m_lines; }
    QString state() const { return m_state; }
    QString song() const { return m_song; }
    Q_INVOKABLE void want(const QString &title, const QString &artist, qint64 duration);
    static QVariantList parse(const QString &timed);
    static QVariantList plain(const QString &words);
    // Titles of videos carry the artist and remarks; a search needs the bare song.
    static QPair<QString, QString> bare(const QString &title, const QString &artist);
    static QVariantMap pick(const QByteArray &answer, qint64 duration);

Q_SIGNALS:
    void changed();

private:
    void show(const QVariantMap &found, const QString &otherwise);
    void ask(const QString &key, const QString &title, const QString &artist, qint64 duration);
    QNetworkAccessManager m_network;
    QString m_folder, m_song, m_state;
    QVariantList m_lines;
};
