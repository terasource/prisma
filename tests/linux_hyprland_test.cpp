#include "../src/native/linux_hyprland.h"
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QTemporaryDir>
#include <QDebug>

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <sys/stat.h>
#include <mutex>
#include <thread>
#include <poll.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "Line %d failed: %s\n", __LINE__, #x); std::abort(); } } while (false)

struct Server {
    QTemporaryDir root;
    int fd;
    std::jthread thread;
    std::mutex mutex;
    QHash<QByteArray,QByteArray> responses;
    std::atomic<int> dispatches{0};
    QString folder;
    void lockFile(int pid) {
        QFile f(folder + "/hyprland.lock");
        CHECK(f.open(QIODevice::WriteOnly | QIODevice::Truncate));
        CHECK(f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner));
        CHECK(f.write(QByteArray::number(pid) + "\nwayland-test\n") > 0);
    }
    Server() {
        CHECK(root.isValid());
        folder = root.path() + "/hypr/test_instance";
        CHECK(QDir().mkpath(folder));
        // Only the test fixture owns these directories; do not depend on the
        // user's umask, relax production checks, or change global umask.
        CHECK(::chmod(QFile::encodeName(root.path() + "/hypr").constData(),0700) == 0);
        CHECK(::chmod(QFile::encodeName(folder).constData(),0700) == 0);
        qputenv("XDG_RUNTIME_DIR",root.path().toUtf8());
        qputenv("HYPRLAND_INSTANCE_SIGNATURE","test_instance");
        qputenv("WAYLAND_DISPLAY","wayland-test");
        lockFile(getpid());
        fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
        CHECK(fd >= 0);
        sockaddr_un addr{};
        addr.sun_family = AF_UNIX;
        const QByteArray path = QFile::encodeName(folder + "/.socket.sock");
        CHECK(path.size() < qsizetype(sizeof(addr.sun_path)));
        std::copy(path.begin(),path.end(),addr.sun_path);
        CHECK(bind(fd,reinterpret_cast<sockaddr *>(&addr),sizeof(addr)) == 0);
        CHECK(listen(fd,8) == 0);
        thread = std::jthread([&](std::stop_token stop){
            while (!stop.stop_requested()) {
                pollfd p{fd,POLLIN,0};
                if (poll(&p,1,15) <= 0) continue;
                const int client = accept(fd,nullptr,nullptr);
                if (client < 0) continue;
                pollfd q{client,POLLIN,0};
                if (poll(&q,1,100) > 0) {
                    char buf[256];
                    const int n = recv(client,buf,sizeof(buf),0);
                    if (n > 0) {
                        const QByteArray command(buf,n);
                        QByteArray response;
                        { std::lock_guard lock(mutex); response = responses.value(command); }
                        if (command.startsWith("dispatch ") || command.startsWith("/dispatch ")) ++dispatches;
                        if (!response.isEmpty()) send(client,response.constData(),response.size(),MSG_NOSIGNAL);
                    }
                }
                close(client);
            }
        });
    }
    ~Server() { thread.request_stop(); thread.join(); close(fd); }
    void set(const QByteArray &command, const QByteArray &reply) {
        std::lock_guard lock(mutex);
        responses.insert(command,reply);
    }
};

int main(int argc,char **argv)
{
    QCoreApplication app(argc,argv);
    Server server;
    const QByteArray monitor = R"([{"id":0,"name":"DP-1","activeWorkspace":{"id":1,"name":"1"},"specialWorkspace":{"id":0,"name":""},"disabled":false}])";
    const QByteArray client = R"({"address":"0xabcd","mapped":true,"hidden":false,"pinned":false,"workspace":{"id":1,"name":"1"},"monitor":0,"class":"org.kde.kate","title":"Document","initialClass":"org.kde.kate","initialTitle":"Kate","pid":424242,"fullscreen":2})";
    server.set("j/version",R"({"version":"0.51.0"})");
    server.set("j/monitors",monitor);
    server.set("j/clients","[" + client + "]");
    server.set("j/activewindow",client);
    server.set("dispatch focuswindow address:0xabcd","ok");
    CHECK(LinuxHyprland::available());
    const auto windows = LinuxHyprland::windows();
    CHECK(windows.backendReady);
    CHECK(windows.rows.size() == 1);
    CHECK(windows.active == "0xabcd");
    CHECK(windows.fullscreen == QStringList{"DP-1"});
    const auto row = windows.rows.first().toMap();
    CHECK(row.value("canFocus").toBool());
    CHECK(!row.value("canClose").toBool());
    CHECK(LinuxHyprland::windowAction(row,"focus"));
    CHECK(server.dispatches == 1);
    CHECK(!LinuxHyprland::windowAction(row,"close"));
    CHECK(!LinuxHyprland::windowAction(row,"minimize"));
    auto stale = row; stale["pid"] = 3;
    CHECK(!LinuxHyprland::windowAction(stale,"focus"));
    QByteArray changed = client; changed.replace("Document","Other document");
    server.set("j/clients","[" + changed + "]");
    CHECK(!LinuxHyprland::windowAction(row,"focus"));
    CHECK(server.dispatches == 1);
    server.set("j/clients","[" + client + "," + client + "]");
    CHECK(!LinuxHyprland::windows().backendReady);
    CHECK(LinuxHyprland::windows().rows.isEmpty());
    server.set("j/clients","[" + client + "]");
    server.set("j/version",R"({"version":"0.99.0"})");
    CHECK(!LinuxHyprland::available());
    CHECK(LinuxHyprland::windows().rows.isEmpty());
    server.set("j/version",R"({"version":"0.54.0"})");
    QByteArray stable = client; stable.chop(1); stable += R"(,"stableId":"1234"})";
    server.set("j/clients","[" + stable + "]");
    server.set("j/activewindow",stable);
    const auto modern = LinuxHyprland::windows();
    CHECK(modern.rows.size() == 1);
    const auto modernRow = modern.rows.first().toMap();
    CHECK(modernRow.value("canFocus").toBool());
    CHECK(modernRow.value("id").toString() != row.value("id").toString());
    CHECK(modern.active == modernRow.value("id").toString());
    CHECK(LinuxHyprland::windowAction(modernRow,"focus"));
    CHECK(server.dispatches == 2);
    QByteArray replaced = stable; replaced.replace("1234","5678");
    server.set("j/clients","[" + replaced + "]");
    CHECK(!LinuxHyprland::windowAction(modernRow,"focus"));
    CHECK(LinuxHyprland::windows().rows.first().toMap().value("id") != modernRow.value("id"));
    CHECK(server.dispatches == 2);
    server.set("j/version",R"({"version":"0.57.1"})");
    QByteArray named = stable; named.replace(R"("id":1,"name":"1")",R"("address":"name:work","type":"named","name":"work")");
    QByteArray monitorNamed = monitor; monitorNamed.replace(R"("id":1,"name":"1")",R"("address":"name:work","type":"named","name":"work")");
    monitorNamed.replace(R"("id":0,"name":"")",R"("address":"","type":"","name":"")");
    server.set("j/monitors",monitorNamed);
    server.set("j/clients","[" + named + "]");
    server.set("j/activewindow",named);
    const auto newest = LinuxHyprland::windows();
    CHECK(newest.rows.size() == 1);
    CHECK(newest.rows.first().toMap().value("isCurrent").toBool());
    const auto newestRow = newest.rows.first().toMap();
    CHECK(newestRow.value("canFocus").toBool());
    server.set("/dispatch hl.dsp.focus({ window = 'stableid:1234' })","ok");
    CHECK(LinuxHyprland::windowAction(newestRow,"focus"));
    CHECK(server.dispatches == 3);
    auto spoof = newestRow;
    spoof["hyprStableId"] = "1234' }); hl.dsp.exec_cmd('bad";
    CHECK(!LinuxHyprland::windowAction(spoof,"focus"));
    QByteArray poisoned = named;
    poisoned.replace("1234","1234';bad");
    server.set("j/clients","[" + poisoned + "]");
    CHECK(LinuxHyprland::windows().rows.isEmpty());
    CHECK(!LinuxHyprland::windowAction(newestRow,"focus"));
    QByteArray reused = named;
    reused.replace("1234","5678");
    server.set("j/clients","[" + reused + "]");
    CHECK(!LinuxHyprland::windowAction(newestRow,"focus"));
    CHECK(!LinuxHyprland::windowAction(newestRow,"close"));
    CHECK(server.dispatches == 3);
    server.set("j/clients","[" + named + "]");
    // Version-pinned patch must accept the same workspace schema and dispatch,
    // but must refuse an old row after an instance version change.
    server.set("j/version",R"({"version":"0.57.2"})");
    CHECK(LinuxHyprland::available());
    const auto patch = LinuxHyprland::windows();
    CHECK(patch.backendReady);
    CHECK(patch.rows.size() == 1);
    const auto patchRow = patch.rows.first().toMap();
    CHECK(patchRow.value("hyprVersion").toString() == "0.57.2");
    CHECK(patchRow.value("isCurrent").toBool());
    CHECK(!LinuxHyprland::windowAction(newestRow,"focus"));
    CHECK(LinuxHyprland::windowAction(patchRow,"focus"));
    CHECK(server.dispatches == 4);
    server.set("j/clients","[" + reused + "]");
    CHECK(!LinuxHyprland::windowAction(patchRow,"focus"));
    CHECK(!LinuxHyprland::windowAction(patchRow,"close"));
    CHECK(server.dispatches == 4);
    server.set("j/version",R"({"version":"0.57.3"})");
    CHECK(!LinuxHyprland::available());
    CHECK(!LinuxHyprland::windows().backendReady);
    server.set("j/version",R"({"version":"0.57.2"})");
    server.set("j/clients","[" + named + "]");
    server.lockFile(getpid()+1);
    CHECK(!LinuxHyprland::available());
    server.lockFile(getpid());
    CHECK(::chmod(QFile::encodeName(server.folder).constData(),0777) == 0);
    CHECK(!LinuxHyprland::available());
    CHECK(::chmod(QFile::encodeName(server.folder).constData(),0700) == 0);
    CHECK(::chmod(QFile::encodeName(server.folder + "/hyprland.lock").constData(),0666) == 0);
    CHECK(!LinuxHyprland::available());
    server.lockFile(getpid());
    CHECK(LinuxHyprland::available());
    qputenv("HYPRLAND_INSTANCE_SIGNATURE","../test_instance");
    CHECK(!LinuxHyprland::available());
    qInfo("Hyprland synthetic IPC: versions, named workspace, exact focus, stale identity, duplicate rows, unknown version, peer PID and traversal PASS");
}
