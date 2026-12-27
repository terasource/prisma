#pragma once

#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QObject>
#include <QPointer>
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
    void syncScreen();

    QFileSystemWatcher m_files;
    QFutureWatcher<QVariantMap> m_read;
    QTimer m_reload;
    QPointer<QScreen> m_screen;
    QMetaObject::Connection m_geometryChanged;
    QRect m_screenGeometry;
    int m_screenIndex = -1;
    int m_screenCount = 0;
    quint64 m_generation = 0;
    quint64 m_readGeneration = 0;
    bool m_readActive = false;
    QVariantMap m_tones;
};
