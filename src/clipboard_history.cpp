#include "clipboard_history.h"
#include "clip_images.h"

#include "qwayland-fake-input.h"

#include <KSystemClipboard>
#include <QColor>
#include <QFile>
#include <QMimeData>
#include <QStandardPaths>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QRegularExpression>
#include <QTimer>
#include <QUrl>
#include <QtWaylandClient/QWaylandClientExtension>

#include <algorithm>

class PasteKeys final : public QWaylandClientExtensionTemplate<PasteKeys>, public QtWayland::org_kde_kwin_fake_input
{
public:
    PasteKeys() : QWaylandClientExtensionTemplate(4) { initialize(); }

    bool press(bool shift)
    {
        if (!isActive())
            return false;
        authenticate(QStringLiteral("Prizma"), QStringLiteral("Paste the chosen clipboard entry"));
        constexpr uint control = 29, leftShift = 42, letterV = 47;
        keyboard_key(control, 1);
        if (shift)
            keyboard_key(leftShift, 1);
        keyboard_key(letterV, 1);
        keyboard_key(letterV, 0);
        if (shift)
            keyboard_key(leftShift, 0);
        keyboard_key(control, 0);
        return true;
    }
};

namespace {
constexpr int most = 60;

QDBusMessage klipper(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.kde.klipper"), QStringLiteral("/klipper"),
                                          QStringLiteral("org.kde.klipper.klipper"), method);
}
}

ClipboardHistory::ClipboardHistory(bool live, std::function<QString()> activeApp, QObject *parent)
    : QObject(parent), m_live(live), m_activeApp(std::move(activeApp))
{
}

ClipboardHistory::~ClipboardHistory() = default;

QVariantMap ClipboardHistory::describe(const QString &text)
{
    const auto trimmed = text.trimmed();
    static const QRegularExpression color(QStringLiteral("^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$"));
    static const QRegularExpression link(QStringLiteral("^https?://\\S+$"));
    static const QRegularExpression path(QStringLiteral("^(?:/|~/|file://)\\S[^\\n]*$"));
    static const QRegularExpression code(QStringLiteral("[{};]\\s*(?:\\n|$)|^\\s*(?:def|class|func|import|#include|const|let|var|if|for)\\b"),
                                         QRegularExpression::MultilineOption);
    const auto kind = color.match(trimmed).hasMatch() ? "color" : link.match(trimmed).hasMatch() ? "link"
        : path.match(trimmed).hasMatch() ? "path" : code.match(trimmed.left(4000)).hasMatch() ? "code" : "text";
    return {{"title", trimmed.left(400).simplified().left(200)}, {"kind", QString::fromLatin1(kind)},
            {"lines", int(trimmed.count(u'\n')) + 1}, {"length", int(text.size())},
            {"color", kind == QLatin1String("color") ? QVariant(trimmed) : QVariant()}};
}

bool ClipboardHistory::pastesWithShift(const QString &app)
{
    static const QRegularExpression terminal(QStringLiteral(
        "konsole|yakuake|alacritty|kitty|foot|wezterm|ghostty|terminal|xterm|tilix|ptyxis"), QRegularExpression::CaseInsensitiveOption);
    return terminal.match(app).hasMatch();
}

void ClipboardHistory::refresh()
{
    if (!m_live)
        return;
    auto *watcher = new QDBusPendingCallWatcher(
        QDBusConnection::sessionBus().asyncCall(klipper(QStringLiteral("getClipboardHistoryMenu")), 1500), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *call) {
        const QDBusPendingReply<QStringList> reply = *call;
        call->deleteLater();
        m_entries.clear();
        m_available = !reply.isError();
        const auto items = reply.isError() ? QStringList() : reply.value();
        const auto picture = [](const QString &text) { return text.startsWith(QChar(0x25A8)); };
        const auto pictures = std::count_if(items.cbegin(), items.cend(), picture);
        // Klipper's bus shows a picture only as a placeholder; the file is in its stored history, in the same order.
        const auto images = pictures ? klipperImages(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                                                     + QStringLiteral("/klipper"), int(pictures)) : QVariantList();
        int shown = 0;
        for (int i = 0; i < items.size() && m_entries.size() < most; ++i) {
            const auto &text = items.at(i);
            if (picture(text)) {
                if (images.size() == pictures) {
                    auto image = images.at(shown).toMap();
                    image.insert("index", i);
                    image.insert("kind", "image");
                    image.insert("text", image.value("name"));
                    image.insert("title", image.value("name"));
                    image.insert("lines", 1);
                    m_entries.append(image);
                }
                ++shown;
                continue;
            }
            if (text.trimmed().isEmpty())
                continue;
            auto entry = describe(text);
            entry.insert("index", i);
            entry.insert("text", text);
            m_entries.append(entry);
        }
        Q_EMIT entriesChanged();
    });
}

void ClipboardHistory::forget()
{
    if (!m_entries.isEmpty()) {
        m_entries.clear();
        Q_EMIT entriesChanged();
    }
}

void ClipboardHistory::copy(const QString &text)
{
    if (!m_live || text.isEmpty())
        return;
    auto message = klipper(QStringLiteral("setClipboardContents"));
    message << text;
    QDBusConnection::sessionBus().asyncCall(message, 1500);
}

void ClipboardHistory::choose(int index, bool paste)
{
    for (const auto &value : std::as_const(m_entries)) {
        const auto entry = value.toMap();
        if (entry.value("index").toInt() != index)
            continue;
        if (entry.value("kind").toString() == u"image") {
            QFile file(entry.value("path").toString());
            if (!m_live || !file.open(QIODevice::ReadOnly))
                return;
            auto *data = new QMimeData;
            data->setData(QStringLiteral("image/png"), file.readAll());
            KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
        } else {
            copy(entry.value("text").toString());
        }
        if (paste && m_live) {
            pasteSoon();
        }
        return;
    }
}

void ClipboardHistory::insert(const QString &text)
{
    copy(text);
    if (m_live && !text.isEmpty())
        pasteSoon();
}

void ClipboardHistory::pasteSoon()
{
    if (!m_keys)
        m_keys = std::make_unique<PasteKeys>();
    // The panel closes and the previous window gets the keyboard back first.
    QTimer::singleShot(420, this, [this] {
        if (!m_keys->press(pastesWithShift(m_activeApp())))
            qWarning("Prizma: KWin did not allow pasting; the entry is on the clipboard.");
    });
}
