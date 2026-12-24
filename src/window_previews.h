#pragma once

#include <QQuickImageProvider>

class WindowPreviews final : public QQuickImageProvider
{
public:
    explicit WindowPreviews(bool enabled);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    const bool m_enabled;
};
