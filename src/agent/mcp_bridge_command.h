#pragma once

#include <QDir>
#include <QFileInfo>
#include <QStandardPaths>
#include <QStringList>

// Only discover executables and build a copyable command. The panel never
// launches a Node process or MCP client; version compatibility is verified by
// the helper's explicit --check-runtime entry point.
namespace McpBridgeCommand {
inline bool safeArgument(const QString &text)
{
    return !text.isEmpty() && !text.contains(QChar(0)) && !text.contains('\n') && !text.contains('\r');
}
inline QString quoted(QString text)
{
    text.replace("'", "'\\''");
    return QStringLiteral("'") + text + "'";
}
struct Discovery {
    QString node;
    QString helper;
    QString status() const {
        if (node.isEmpty()) return QStringLiteral("missing-node");
        if (helper.isEmpty()) return QStringLiteral("missing-helper");
        return QStringLiteral("available");
    }
    QString command(const QString &endpoint) const {
        if (status() != u"available" || !safeArgument(endpoint) || endpoint.size() > 240
            || !endpoint.startsWith(u'/') || endpoint.startsWith(u"//")) return {};
        return quoted(node) + " " + quoted(helper) + " --socket " + quoted(endpoint);
    }
};
inline Discovery discover(const QString &binaryDirectory, const QStringList &nodeSearchPaths = {})
{
    Discovery result;
    const auto node = QStandardPaths::findExecutable(QStringLiteral("node"), nodeSearchPaths);
    if (safeArgument(node) && QDir::isAbsolutePath(node)) result.node = node;
    // The installed CMake helper belongs beside this exact Prizma executable.
    // A developer build or unrelated older helper on PATH is not advertised as
    // this binary's installed client; copying the explicit socket stays possible.
    if (!QDir::isAbsolutePath(binaryDirectory)) return result;
    const QFileInfo helper(QDir(binaryDirectory).filePath(QStringLiteral("prizma-local-mcp")));
    const auto path = helper.absoluteFilePath();
    if (helper.isFile() && helper.isExecutable() && !helper.isSymLink() && safeArgument(path)) result.helper = path;
    return result;
}
} // namespace McpBridgeCommand
