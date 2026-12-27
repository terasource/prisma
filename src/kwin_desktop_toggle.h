#pragma once

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QObject>
#include <QTimer>
#include <functional>
#include <optional>
#include <utility>

// KWin owns the reversible show-desktop state. Never infer it from the
// minimized window set and never send synthetic keys or individual actions.
class KWinDesktopToggle final : public QObject
{
public:
    using Completion = std::function<void(bool success, bool showing)>;
    bool pending() const { return m_pending; }

    bool request(const QString &owner, Completion completion)
    {
        // Bind all reads and the one write to the same unique D-Bus owner.
        if (m_pending || !owner.startsWith(u':') || !QDBusConnection::sessionBus().isConnected()) return false;
        m_pending = true;
        m_completion = std::move(completion);
        query(owner, [this, owner](std::optional<bool> state) {
            if (!state) return finish(false, false);
            const bool wanted = !*state;
            auto call = QDBusMessage::createMethodCall(owner, QStringLiteral("/KWin"),
                QStringLiteral("org.kde.KWin"), QStringLiteral("showDesktop"));
            call << wanted;
            // showDesktop is a no-reply method. Verify the property instead
            // of treating transmission as success, and never retry the write.
            if (!QDBusConnection::sessionBus().send(call)) return finish(false, false);
            QTimer::singleShot(150, this, [this, owner, wanted] { verify(owner, wanted, true); });
        });
        return true;
    }

private:
    using StateReader = std::function<void(std::optional<bool>)>;
    void query(const QString &owner, StateReader read)
    {
        auto call = QDBusMessage::createMethodCall(owner, QStringLiteral("/KWin"),
            QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
        call << QStringLiteral("org.kde.KWin") << QStringLiteral("showingDesktop");
        auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call, 1200), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [read = std::move(read)](QDBusPendingCallWatcher *answer) {
            QDBusPendingReply<QDBusVariant> reply = *answer;
            answer->deleteLater();
            const auto value = reply.isValid() ? reply.value().variant() : QVariant();
            read(value.metaType().id() == QMetaType::Bool ? std::optional<bool>(value.toBool()) : std::nullopt);
        });
    }
    void verify(const QString &owner, bool wanted, bool retryRead)
    {
        query(owner, [this, owner, wanted, retryRead](std::optional<bool> state) {
            if (state && *state == wanted) return finish(true, wanted);
            if (state && retryRead) {
                QTimer::singleShot(250, this, [this, owner, wanted] { verify(owner, wanted, false); });
                return;
            }
            finish(false, state.value_or(false));
        });
    }
    void finish(bool success, bool showing)
    {
        m_pending = false;
        const auto complete = std::exchange(m_completion, {});
        if (complete) complete(success, showing);
    }
    bool m_pending = false;
    Completion m_completion;
};
