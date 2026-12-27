#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QUrl>

// Legacy T3 Code limits plus an explicitly selected, local JSON feed.
class UsageLimits final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList limits READ limits NOTIFY limitsChanged)
    Q_PROPERTY(bool customFeedSupported READ customFeedSupported CONSTANT)
    Q_PROPERTY(bool customFeedEnabled READ customFeedEnabled NOTIFY customFeedChanged)
    Q_PROPERTY(QString customFeedStatus READ customFeedStatus NOTIFY customFeedChanged)

public:
    explicit UsageLimits(bool live, QObject *parent = nullptr);
    QVariantList limits() const { return m_limits; }
    static QVariantList read(const QString &directory, qint64 now);

    struct CustomResult { QVariantList rows; QString status; qint64 validUntil = 0; };
    static CustomResult readCustom(const QString &path, qint64 now);
    bool customFeedSupported() const { return m_live; }
    bool customFeedEnabled() const { return !m_customPath.isEmpty(); }
    QString customFeedStatus() const { return m_customStatus; }
    Q_INVOKABLE bool chooseCustomFeed(const QUrl &url);
    Q_INVOKABLE void removeCustomFeed();
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void limitsChanged();
    void customFeedChanged();

private:
    bool m_live;
    QString m_customPath;
    QString m_customStatus = QStringLiteral("disabled");
    QTimer m_timer;
    QVariantList m_limits;
};
