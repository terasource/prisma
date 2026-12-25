#pragma once

#include <QDBusContext>
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QRectF>
#include <QVariantList>

#include <memory>

class QQmlEngine;
class QQuickWindow;
class QTemporaryFile;

// Small pictures of window layouts that come down while a window is dragged to the top of a display.
// The window goes where it is let go; KWin's own script decides, this only draws.
class SnapZones final : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "app.prizma.Snap")
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // Everything below in the units of the panel. Zones: { x, y, width, height, group } within the box.
    Q_PROPERTY(QVariantList zones READ zones CONSTANT)
    Q_PROPERTY(QRectF box READ box CONSTANT)
    Q_PROPERTY(int zone READ zone NOTIFY changed)
    Q_PROPERTY(QRectF target READ target NOTIFY changed)

public:
    SnapZones(QQmlEngine *engine, qreal scale, QObject *parent = nullptr);
    ~SnapZones() override;
    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);
    static QVariantList zones();
    static QRectF box();
    int zone() const { return m_zone; }
    QRectF target() const { return m_target; }

public Q_SLOTS:
    Q_SCRIPTABLE void dragged(const QString &token, const QString &json);

Q_SIGNALS:
    void enabledChanged();
    void changed();

private:
    void start();
    void stop();
    void show(const QString &output);
    QQmlEngine *m_engine;
    qreal m_scale;
    bool m_enabled = true;
    int m_zone = -1;
    QRectF m_target;
    QString m_output, m_owner, m_token;
    std::unique_ptr<QTemporaryFile> m_script;
    QHash<QString, QPointer<QQuickWindow>> m_windows;
};
