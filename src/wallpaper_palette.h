#pragma once

#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QObject>
#include <QRect>
#include <QTimer>
#include <QVariantMap>

class QScreen;

class WallpaperPalette final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap tones READ tones NOTIFY tonesChanged)

public:
    explicit WallpaperPalette(QObject *parent = nullptr);
    QVariantMap tones() const { return m_tones; }
    void setScreen(QScreen *screen);

Q_SIGNALS:
    void tonesChanged();

private Q_SLOTS:
    void scheduleRefresh();

private:
    void refresh();

    QFileSystemWatcher m_files;
    QFutureWatcher<QVariantMap> m_read;
    QTimer m_reload;
    QRect m_screenGeometry;
    int m_screenIndex = 0;
    int m_screenCount = 1;
    QVariantMap m_tones;
};
