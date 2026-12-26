#include <obs.h>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QTest>
#include <QLibrary>

// Run under dbus-run-session. Synthetic libobs sources never access the user's devices.
int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    if (argc != 2 || !obs_startup("en-US", nullptr, nullptr)) return 1;
    QLibrary module(argv[1]);
    auto load = reinterpret_cast<bool (*)()>(module.resolve("obs_module_load"));
    auto unload = module.resolve("obs_module_unload");
    if (!load || !unload || !load()) return 2;
    obs_source_info info{};
    info.type = OBS_SOURCE_TYPE_INPUT;
    info.output_flags = OBS_SOURCE_AUDIO;
    info.get_name = [](void *) { return "Fixture"; };
    info.create = [](obs_data_t *, obs_source_t *source) -> void * { return source; };
    info.destroy = [](void *) {};
    info.id = "pulse_input_capture";
    obs_register_source(&info);
    info.id = "pulse_output_capture";
    obs_register_source(&info);
    auto *mic = obs_source_create("pulse_input_capture", "Mic/Aux", nullptr, nullptr);
    auto *desktop = obs_source_create("pulse_output_capture", "Desktop Audio", nullptr, nullptr);
    if (!mic || !desktop) return 3;
    auto send = [](const QString &name, bool mute) {
        auto event = QDBusMessage::createSignal("/Prizma/Microphone", "app.prizma.Microphone", "StreamChanged");
        event << uint(QCoreApplication::applicationPid()) << name << mute;
        QDBusConnection::sessionBus().send(event);
        QTest::qWait(150);
    };
    send("Mic/Aux", true);
    if (!obs_source_muted(mic)) return 4;
    send("Mic/Aux", false);
    if (obs_source_muted(mic)) return 5;
    obs_source_set_muted(mic, true);
    send("Mic/Aux", true);
    send("Mic/Aux", false);
    send("Desktop Audio", true);
    if (!obs_source_muted(mic) || obs_source_muted(desktop)) return 6;
    obs_source_release(mic);
    obs_source_release(desktop);
    unload();
    obs_shutdown();
    return 0;
}
