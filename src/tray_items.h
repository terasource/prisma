#pragma once

#include <QObject>
#include <QVariantList>

class QDBusArgument;

// Programs that wait in the background, as they present themselves to the desktop's tray.
class TrayItems final : public QObject
{
    Q_OBJECT
    // [{ id, name, icon, picture }]: a themed name or path, or a picture as a data address.
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(bool dockSupported READ dockSupported CONSTANT)

public:
    explicit TrayItems(bool live, QObject *parent = nullptr);
    QVariantList items() const { return m_items; }
    bool dockSupported() const { return m_live; }
    Q_INVOKABLE void activate(const QString &id);
    static QVariantMap describe(const QString &id, const QVariantMap &properties);
    // "Notion_status_icon_1" is Notion.
    static QString programName(const QString &id, const QString &title);

public Q_SLOTS:
    void refresh();

Q_SIGNALS:
    void itemsChanged();

private:
    QVariantList m_items;
    int m_round = 0;
    bool m_live;
};
