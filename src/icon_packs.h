#pragma once

#include <QHash>
#include <QObject>
#include <QUrl>
#include <QVariantList>

#include <memory>
#include <string>
#include <unordered_map>

class KIconTheme;

// Icon themes as packs: those installed on this computer, and those the user brings as a folder or an archive.
class IconPacks final : public QObject
{
    Q_OBJECT
    // [{ id, name, imported }]
    Q_PROPERTY(QVariantList packs READ packs NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)

public:
    // Themes are looked for in `system` folders; brought ones are kept in `own`.
    explicit IconPacks(const QStringList &system, const QString &own, QObject *parent = nullptr);
    ~IconPacks() override;
    // Read in the background the first time; empty until then.
    QVariantList packs();
    bool busy() const { return m_busy; }
    // The file for the first of the names the pack has, or an empty text.
    Q_INVOKABLE QString path(const QString &id, const QStringList &names);
    Q_INVOKABLE void bring(const QUrl &source);
    Q_INVOKABLE bool remove(const QString &id);
    // Unpacks pictures only, never outside the folder. Returns the names of the packs it holds.
    static QStringList unpack(const QString &source, const QString &own);
    static QVariantList list(const QStringList &system, const QString &own);
    static bool safeLink(const QString &folder, const QString &target);

Q_SIGNALS:
    void changed();
    void brought(const QStringList &names);

private:
    struct Pack;
    Pack *pack(const QString &id);
    QStringList m_system;
    QString m_own;
    QVariantList m_packs;
    std::unordered_map<std::string, std::unique_ptr<Pack>> m_open;
    QHash<QString, QString> m_found;
    bool m_listed = false, m_busy = false;
};
