#include "panel_agent_control.h"
#include "mcp_bridge_command.h"
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#ifdef Q_OS_UNIX
#include <unistd.h>
#endif

PanelAgentControl::PanelAgentControl(bool supported, const QString &runtimeRoot, QObject *parent)
    : QObject(parent), m_supported(supported && QDir::isAbsolutePath(runtimeRoot)), m_runtimeRoot(runtimeRoot),
      m_server([this](const QString &action, const QJsonObject &args) { return preview(action, args); }, this, LocalAgent::PreviewMode::LocalReview)
{
    if (!m_supported) m_status = QStringLiteral("unsupported");
}
PanelAgentControl::~PanelAgentControl() { m_server.stop(); }
QString PanelAgentControl::bridgeStatus() const
{
    return m_supported ? McpBridgeCommand::discover(QCoreApplication::applicationDirPath()).status()
                       : QStringLiteral("unsupported");
}
QString PanelAgentControl::command() const
{
    const auto endpoint = socketPath();
    if (endpoint.isEmpty()) return {};
    return McpBridgeCommand::discover(QCoreApplication::applicationDirPath()).command(endpoint);
}

bool PanelAgentControl::enable()
{
    if (!m_supported || m_blocked) return false;
    if (enabled()) return true;
#ifdef Q_OS_UNIX
    const QFileInfo root(m_runtimeRoot);
    const auto publicAccess = QFileDevice::ReadGroup | QFileDevice::WriteGroup | QFileDevice::ExeGroup
        | QFileDevice::ReadOther | QFileDevice::WriteOther | QFileDevice::ExeOther;
    if (!root.isDir() || root.isSymLink() || root.ownerId() != geteuid() || (root.permissions() & publicAccess)) {
        m_status = QStringLiteral("unavailable"); Q_EMIT changed(); return false;
    }
#endif
    // QTemporaryDir creates a unique owner-only directory. The server further
    // validates its permissions and ownership before binding the socket.
    auto directory = std::make_unique<QTemporaryDir>(QDir(m_runtimeRoot).filePath("prizma-mcp-XXXXXX"));
    if (!directory->isValid() || !m_server.start(directory->filePath("control.sock"))) {
        m_status = QStringLiteral("unavailable");
        Q_EMIT changed();
        return false;
    }
    m_directory = std::move(directory);
    m_status = QStringLiteral("ready");
    Q_EMIT changed();
    return true;
}
void PanelAgentControl::disable()
{
    m_pendingAction.clear();
    m_pendingValue.clear();
    m_acknowledged = false;
    m_server.stop();
    m_directory.reset();
    m_status = !m_supported ? QStringLiteral("unsupported") : m_blocked ? QStringLiteral("blocked") : QStringLiteral("disabled");
    Q_EMIT changed();
}
void PanelAgentControl::setBlocked(bool blocked)
{
    if (m_blocked == blocked) return;
    m_blocked = blocked;
    // Leaving a private mode does not restart the endpoint; opt-in is revoked.
    disable();
}
void PanelAgentControl::acknowledge(const QString &action, const QString &value)
{
    if (enabled() && !m_blocked && !m_pendingAction.isEmpty() && m_pendingAction == action && m_pendingValue == value)
        m_acknowledged = true;
}
void PanelAgentControl::acknowledgePreview(const QString &themeId) { acknowledge("theme.select", themeId); }
void PanelAgentControl::acknowledgeDockClockPreview(const QString &side) { acknowledge("dock-clock.prepare", side); }
void PanelAgentControl::acknowledgeTodayPreview(const QString &side) { acknowledge("today.place", side); }
void PanelAgentControl::acknowledgeFileRulePreview(const QString &extension) { acknowledge("file-rule.prepare", extension); }
LocalAgent::PreviewDecision PanelAgentControl::preview(const QString &action, const QJsonObject &args)
{
    if (!enabled() || m_blocked || !m_pendingAction.isEmpty()) return LocalAgent::PreviewDecision::Unsupported;
    const auto key = action == "theme.select" ? QStringLiteral("themeId")
        : action == "today.place" || action == "dock-clock.prepare" ? QStringLiteral("side")
        : action == "file-rule.prepare" ? QStringLiteral("extension") : QString();
    if (key.isEmpty()) return LocalAgent::PreviewDecision::Unsupported;
    m_pendingAction = action;
    const auto value = args.value(key).toString();
    m_pendingValue = value;
    m_acknowledged = false;
    // Direct GUI-thread signal. An external caller cannot acknowledge; no
    // response is successful unless the QML review surface actually accepted.
    if (action == "theme.select") Q_EMIT previewRequested(value);
    else if (action == "today.place") Q_EMIT todayPreviewRequested(value);
    else if (action == "dock-clock.prepare") Q_EMIT dockClockPreviewRequested(value);
    else Q_EMIT fileRulePreviewRequested(value);
    const bool prepared = enabled() && !m_blocked && m_acknowledged;
    m_pendingAction.clear();
    m_pendingValue.clear();
    m_acknowledged = false;
    return prepared ? LocalAgent::PreviewDecision::Accepted : LocalAgent::PreviewDecision::Unsupported;
}
