#pragma once

#include <QObject>
#include <QVariantList>
#include <functional>
#include <memory>

class PasteKeys;

// The texts and pictures of Plasma's own clipboard history. Nothing is stored here; Klipper already leaves out
// what password managers mark as secret.
class ClipboardHistory final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged)
    Q_PROPERTY(bool available READ available NOTIFY entriesChanged)
    Q_PROPERTY(bool blocked READ blocked WRITE setBlocked NOTIFY blockedChanged)

public:
    // activeApp names the window that will receive a paste, so terminals get their own shortcut.
    ClipboardHistory(bool live, std::function<QString()> activeApp, QObject *parent = nullptr);
    ~ClipboardHistory() override;
    QVariantList entries() const { return m_entries; }
    bool available() const { return m_available; }
    bool blocked() const { return m_blocked; }
    void setBlocked(bool blocked);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void forget();
    Q_INVOKABLE void copy(const QString &text);
    // Puts an entry on the clipboard and, once the panel has given the keyboard back, presses paste.
    Q_INVOKABLE void choose(int index, bool paste);
    // Puts a text where the user was typing, by way of the clipboard.
    Q_INVOKABLE void insert(const QString &text);
    static QVariantMap describe(const QString &text);
    static bool pastesWithShift(const QString &app);

Q_SIGNALS:
    void entriesChanged();
    void blockedChanged();

private:
    void pasteSoon(bool history = false);
    bool m_blocked = false;
    quint64 m_refreshGeneration = 0;
    quint64 m_privacyGeneration = 0;
    bool m_live;
    bool m_available = false;
    std::function<QString()> m_activeApp;
    QVariantList m_entries;
    std::unique_ptr<PasteKeys> m_keys;
};
