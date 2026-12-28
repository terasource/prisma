#include "native/linux_sway.h"
#include <QCoreApplication>
#include <QTemporaryDir>
#include <QFile>
#include <QJsonDocument>
#include <QDebug>
#include <QtEndian>
#include <atomic>
#include <thread>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <poll.h>
#include <cstring>
#include <cstdio>

namespace {
const QByteArray output = R"([{"name":"DP-1","active":true,"current_workspace":"1"},{"name":"DP-2","active":true,"current_workspace":"2"},{"name":"VR-1","non_desktop":true}])";
const QByteArray tree = R"({"id":1,"type":"root","nodes":[{"id":2147483647,"type":"output","name":"__i3","nodes":[{"id":2147483646,"type":"workspace","name":"__i3_scratch","floating_nodes":[{"id":777,"type":"con","name":"Hidden","app_id":"hidden","pid":12348}]}]},{"id":2,"type":"output","name":"DP-1","nodes":[{"id":3,"type":"workspace","name":"1","nodes":[{"id":42,"type":"con","name":"Terminal","app_id":"org.example.Terminal","pid":12345,"focused":true,"fullscreen_mode":1,"nodes":[],"floating_nodes":[]}],"floating_nodes":[{"id":43,"type":"floating_con","name":"X11","window":555,"window_properties":{"class":"XTerm"},"pid":12346,"focused":false,"fullscreen_mode":0,"nodes":[],"floating_nodes":[]}]},{"id":4,"type":"workspace","name":"3","nodes":[{"id":44,"type":"con","app_id":"firefox","name":"Browser","pid":12347,"focused":false,"fullscreen_mode":1,"nodes":[],"floating_nodes":[]}]}]}]})";
QByteArray frame(quint32 type, const QByteArray &payload) {
    QByteArray data("i3-ipc", 6); data.resize(14);
    qToUnaligned<quint32>(payload.size(), data.data()+6); qToUnaligned(type,data.data()+10); return data+payload;
}
bool readAll(int fd, char *p, int count) {
    while(count) { const auto n=recv(fd,p,count,0); if(n<=0) return false; p+=n; count-=n; } return true;
}
struct Server {
    int fd=-1; std::atomic<bool> stop{false}; std::atomic<int> commands{0}; std::atomic<bool> bad{false};
    std::atomic<int> mode{0}; std::thread thr; QByteArray path;
    Server(const QByteArray &name):path(name) {
        fd=socket(AF_UNIX, SOCK_STREAM|SOCK_CLOEXEC,0); sockaddr_un a{}; a.sun_family=AF_UNIX; std::strncpy(a.sun_path,path.constData(),sizeof(a.sun_path)-1);
        if(fd<0 || bind(fd,reinterpret_cast<sockaddr*>(&a),sizeof(a)) || listen(fd,8)) qFatal("fixture socket");
        thr=std::thread([this] { while(!stop) {
            pollfd p{fd,POLLIN,0}; if(poll(&p,1,30)<=0) continue;
            int c=accept(fd,nullptr,nullptr); if(c<0) continue; timeval tv{0,250000}; setsockopt(c,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof(tv));
            while(!stop) { char hdr[14]; if(!readAll(c,hdr,14)) break;
                if(std::memcmp(hdr,"i3-ipc",6)) {bad=true; break;}
                auto size=qFromUnaligned<quint32>(hdr+6), type=qFromUnaligned<quint32>(hdr+10); if(size>2048) {bad=true; break;}
                QByteArray req(size,'\0'); if(size && !readAll(c,req.data(),size)) break;
                if(mode==1) break;
                auto body = type==3 ? output : type==4 ? tree : QByteArray("[{\"success\":true}]");
                if(type==4 && mode==2) body.replace("\"id\":42,", "\"id\":99,");
                if(type==4 && mode==5) body.replace("\"pid\":12345", "\"pid\":999");
                if(type==4 && mode==3) body.replace("\"id\":44,", "\"id\":42,");
                if(type==0) { ++commands; if(req!="[con_id=42] focus" && req!="[con_id=42] kill") bad=true; }
                else if(type!=3 && type!=4) bad=true;
                auto reply=frame(type,body); if(mode==4) qToUnaligned<quint32>(0xffffffff,reply.data()+6);
                if(mode==6) qToUnaligned<quint32>(99,reply.data()+10);
                // Split header and JSON to exercise stream framing, not datagrams.
                if(send(c,reply.constData(),5,MSG_NOSIGNAL)!=5 || send(c,reply.constData()+5,reply.size()-5,MSG_NOSIGNAL)!=reply.size()-5) break;
            } close(c);
        }});
    }
    ~Server(){stop=true;thr.join();close(fd);unlink(path.constData());}
};
#define CHECK(condition) do { if(!(condition)) {qCritical()<<"failed:"<<#condition;return 1;} } while(0)
}
int main(int argc,char **argv) {
    QCoreApplication app(argc,argv); QTemporaryDir dir; CHECK(dir.isValid()); auto path=QFile::encodeName(dir.filePath("sway.sock")); Server server(path);
    qputenv("XDG_CURRENT_DESKTOP","Sway"); qputenv("XDG_SESSION_TYPE","wayland"); qputenv("WAYLAND_DISPLAY","wayland-test"); qputenv("SWAYSOCK",path);
    CHECK(LinuxSway::available()); auto w=LinuxSway::windows(); CHECK(w.backendReady); CHECK(w.rows.size()==3); CHECK(w.active==w.rows.first().toMap().value("id").toString()); CHECK(w.fullscreen==QStringList{"DP-1"});
    auto r=w.rows.first().toMap(); CHECK(r.value("swayNodeId")=="42"); CHECK(r.value("canFocus").toBool() && r.value("canClose").toBool()); CHECK(!r.value("canMove").toBool() && !r.value("canMinimize").toBool()); CHECK(r.value("desktopId")=="org.example.Terminal"); CHECK(r.value("isCurrent").toBool()); CHECK(!w.rows.last().toMap().value("isCurrent").toBool());
    CHECK(LinuxSway::windowAction(r,"focus")); CHECK(LinuxSway::windowAction(r,"close")); CHECK(LinuxSway::windowAction(r,"exists")); CHECK(server.commands==2);
    auto forged=r; forged["id"]="42] focus; exec injected"; CHECK(!LinuxSway::windowAction(forged,"focus")); forged=r; forged["swayNodeId"]="42] kill; exec injected"; CHECK(!LinuxSway::windowAction(forged,"focus")); forged=r; forged["swayEpoch"]="stale"; CHECK(!LinuxSway::windowAction(forged,"focus")); forged=r; forged["pid"]=88; CHECK(!LinuxSway::windowAction(forged,"focus")); CHECK(!LinuxSway::windowAction(r,"move","DP-2"));
    server.mode=2; CHECK(!LinuxSway::windowAction(r,"focus")); server.mode=3; CHECK(!LinuxSway::windowAction(r,"close"));
    server.mode=5; CHECK(!LinuxSway::windowAction(r,"focus")); server.mode=1; CHECK(!LinuxSway::windows().backendReady); CHECK(LinuxSway::windows().rows.isEmpty()); CHECK(!LinuxSway::windowAction(r,"focus")); server.mode=4; CHECK(LinuxSway::windows().rows.isEmpty());
    server.mode=6; CHECK(LinuxSway::windows().rows.isEmpty());
    server.mode=0;
    // Replace the socket at a different inode, despite identical data and PID.
    { auto secondPath = QFile::encodeName(dir.filePath("other.sock")); Server second(secondPath); qputenv("SWAYSOCK",secondPath); CHECK(!LinuxSway::windowAction(r,"close")); CHECK(second.commands==0); CHECK(LinuxSway::windows().rows.first().toMap().value("id")!=r.value("id")); }
    qputenv("SWAYSOCK",path); qputenv("XDG_CURRENT_DESKTOP","Sway:KDE"); CHECK(!LinuxSway::available()); CHECK(LinuxSway::windows().rows.isEmpty()); CHECK(!LinuxSway::windowAction(r,"focus")); CHECK(server.commands==2 && !server.bad);
    qInfo()<<"Sway synthetic protocol test PASS"; return 0;
}
