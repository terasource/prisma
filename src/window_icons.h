#pragma once

#include <QObject>
#include <QSet>
#include <QString>
#include <QVariantList>

// Some programs bring no icon file and show their picture only on their window. It is copied once and kept.
class WindowIcons final : public QObject
{
    Q_OBJECT

public:
    explicit WindowIcons(const QString &folder, QObject *parent = nullptr);
    // The kept picture, or nothing.
    QString path(const QString &app) const;
    // Asks KWin for the picture of this window.
    void learn(const QString &app, const QString &window, const QString &title);
    // From KWin's answer; empty for a missing or meaningless picture.
    bool keep(const QString &app, const QString &window, const QVariantList &rows);

Q_SIGNALS:
    void learned();

private:
    QString file(const QString &app) const;
    QString m_folder;
    QSet<QString> m_asked;
};
