#pragma once

#include <QObject>
#include <QVariantMap>

// What a project folder tells about itself, and the ways into it.
class ProjectTools final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap info READ info NOTIFY infoChanged)

public:
    explicit ProjectTools(QObject *parent = nullptr) : QObject(parent) {}
    // {path, exists, branch, changes, commit, godot, addon}
    QVariantMap info() const { return m_info; }
    Q_INVOKABLE void look(const QString &path);
    // kind: "folder", "terminal" or "godot"
    Q_INVOKABLE bool open(const QString &path, const QString &kind) const;
    // Copies the export watcher into the Godot project and switches it on. The project file is backed up first.
    Q_INVOKABLE bool installGodotAddon(const QString &path);
    static QVariantMap parseStatus(const QString &status);
    // The project file with the add-on enabled, or an empty text when it cannot be done safely.
    static QString enableAddon(const QString &project);

Q_SIGNALS:
    void infoChanged();

private:
    QVariantMap m_info;
    QString m_wanted;
};
