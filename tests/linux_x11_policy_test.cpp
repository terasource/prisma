#include "native/linux_x11_policy.h"
#include "native/linux_x11.h"
#include <QGuiApplication>
#include <QDebug>

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    using namespace LinuxX11Policy;
    const QList<Output> outputs{{"left", QRect(-1000,0,1000,700)}, {"right", QRect(0,0,1000,700)}};
    if (!nativeSession("xcb", "x11") || nativeSession("xcb", "wayland")
        || nativeSession("xcb", "") || nativeSession("wayland", "x11")) return 1;
    if (outputFor(QRect(-500,20,300,100), outputs) != "left"
        || outputFor(QRect(-10,20,100,100), outputs) != "right"
        || !outputFor(QRect(-50,20,100,100), outputs).isEmpty()
        || !outputFor(QRect(4000,20,100,100), outputs).isEmpty()) return 2;
    if (!operationSupported("focus",true,false,false) || operationSupported("focus",false,true,true)
        || operationSupported("minimize",true,false,true) || !operationSupported("minimize",false,true,false)
        || !operationSupported("close",false,false,true) || operationSupported("reopen",true,true,true)
        || operationSupported("full",true,true,true) || !operationSupported("exists",false,false,false)) return 3;
    const QVariantMap identity{{"id","11:old"},{"x11Xid",uint(11)},{"x11Generation","old"},
        {"x11WmGeneration","wm-old"},{"x11Class",QByteArray("sample")},{"pid",uint(23)}};
    if (!exactIdentity(identity,identity)) return 5;
    for (const auto *key : {"id","x11Xid","x11Generation","x11WmGeneration","x11Class","pid"}) {
        auto invalid = identity;
        invalid.remove(key);
        if (exactIdentity(invalid,identity)) return 6;
        invalid = identity;
        invalid[key] = "changed";
        if (exactIdentity(invalid,identity)) return 7;
    }
    if (LinuxX11::available() || LinuxX11::windows().backendReady || !LinuxX11::windows().rows.isEmpty()
        || LinuxX11::windowAction({{"id","1"}},"focus")) return 4;
    fprintf(stderr, "X11 session, output, capability, identity, and offscreen rejection checks passed\n");
}
