#pragma once

#include "qwayland-kde-output-order-v1.h"

#include <QGuiApplication>
#include <QStringList>
#include <QtWaylandClient/QWaylandClientExtension>

#include <utility>
#include <wayland-client-core.h>

// KDE's display order. Qt's primaryScreen() does not follow it on Wayland.
class OutputOrder final : public QWaylandClientExtensionTemplate<OutputOrder>, public QtWayland::kde_output_order_v1
{
    Q_OBJECT

public:
    OutputOrder() : QWaylandClientExtensionTemplate(1)
    {
        initialize();
        // The panel needs the order before it maps its first surface.
        const auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
        if (isActive() && wayland)
            wl_display_roundtrip(wayland->display());
    }

    ~OutputOrder() override
    {
        if (isInitialized())
            destroy();
    }

    QStringList names() const { return m_names; }

Q_SIGNALS:
    void changed();

protected:
    void kde_output_order_v1_output(const QString &name) override { m_pending.append(name); }

    void kde_output_order_v1_done() override
    {
        const auto names = std::exchange(m_pending, {});
        if (names == m_names)
            return;
        m_names = names;
        Q_EMIT changed();
    }

private:
    QStringList m_names;
    QStringList m_pending;
};
