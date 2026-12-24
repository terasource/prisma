#include "session_origin.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QTemporaryDir>

#include <cstdio>

namespace {
void write(const QString &path, const QByteArray &data)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile file(path);
    if (file.open(QIODevice::WriteOnly))
        file.write(data);
}

bool check(bool passed, const char *label)
{
    if (!passed)
        std::fprintf(stderr, "failed: %s\n", label);
    return passed;
}
}

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QTemporaryDir temp;
    const auto session = QStringLiteral("11111111-2222-4333-8444-555555555555");
    const auto projects = temp.filePath("projects");
    write(projects + "/-work/" + session + ".jsonl",
          "{\"type\":\"user\",\"entrypoint\":\"cli\"}\n{\"type\":\"user\",\"entrypoint\":\"t3-code\"}\n{\"type\":\"system\"}\n");
    const auto codex = temp.filePath("codex");
    write(codex + "/2026/12/rollout-2026-" + session + ".jsonl",
          "{\"type\":\"session_meta\",\"payload\":{\"originator\":\"T3 Code\"}}\n");

    bool ok = check(claudeSessionOrigin(projects, session) == u"t3-code", "the newest Claude entry point wins");
    ok &= check(claudeSessionOrigin(projects, "missing").isEmpty(), "unknown Claude session");
    ok &= check(isT3Origin(codexSessionOrigin(codex, session)), "Codex originator");
    ok &= check(!isT3Origin("cli") && !isT3Origin({}) && !isT3Origin("codex_cli_rs"), "terminal origins");

    const auto userdata = temp.filePath("userdata");
    ok &= check(t3ThreadUrl(userdata, "claude", session).isEmpty(), "T3 Code is not installed");
    write(userdata + "/environment-id", "env-1\n");
    {
        auto store = QSqlDatabase::addDatabase("QSQLITE", "fixture");
        store.setDatabaseName(userdata + "/statev2.sqlite");
        store.open();
        QSqlQuery query(store);
        query.exec("CREATE TABLE orchestration_v2_projection_provider_threads "
                   "(thread_id TEXT, driver TEXT, updated_at TEXT, payload_json TEXT)");
        query.exec(QStringLiteral("INSERT INTO orchestration_v2_projection_provider_threads VALUES "
                   "('thread-1', 'claudeAgent', '2026', '{\"nativeThreadRef\":{\"nativeId\":\"%1\"}}')").arg(session));
        store.close();
    }
    QSqlDatabase::removeDatabase("fixture");
    ok &= check(t3ThreadUrl(userdata, "claude", session).toString() == u"t3code://threads/env-1/thread-1", "thread link");
    ok &= check(t3ThreadUrl(userdata, "claude", "other").isEmpty(), "session without a thread");
    return ok ? 0 : 1;
}
