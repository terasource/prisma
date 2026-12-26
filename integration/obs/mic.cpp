#include <obs-module.h>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QFileInfo>
#include <QSet>

OBS_DECLARE_MODULE()

class MicrophoneBridge final : public QObject
{
    Q_OBJECT
    QSet<QString> mutedHere;
public Q_SLOTS:
    void changed(uint pid, const QString &name, bool mute, const QDBusMessage &message)
    {
        if (pid != QCoreApplication::applicationPid() || name.isEmpty()) return;
        const auto senderPid = QDBusConnection::sessionBus().interface()->servicePid(message.service());
        if (!senderPid.isValid()) return;
        const auto executable = QFileInfo(QString("/proc/%1/exe").arg(senderPid.value())).symLinkTarget();
        if (QFileInfo(executable).fileName() != "prizma-preview") return;
        auto *source = obs_get_source_by_name(name.toUtf8().constData());
        if (!source) return;
        if (qstrcmp(obs_source_get_unversioned_id(source), "pulse_input_capture") == 0) {
            const auto uuid = QString::fromUtf8(obs_source_get_uuid(source));
            // Never open a channel that was already muted independently in OBS.
            if (mute && !obs_source_muted(source)) {
                obs_source_set_muted(source, true);
                mutedHere.insert(uuid);
            } else if (!mute && mutedHere.remove(uuid)) {
                obs_source_set_muted(source, false);
            }
        }
        obs_source_release(source);
    }
};

static MicrophoneBridge *bridge = nullptr;

bool obs_module_load()
{
    bridge = new MicrophoneBridge;
    if (QDBusConnection::sessionBus().connect({}, "/Prizma/Microphone", "app.prizma.Microphone",
            "StreamChanged", bridge, SLOT(changed(uint,QString,bool,QDBusMessage)))) return true;
    delete bridge;
    bridge = nullptr;
    return false;
}

void obs_module_unload()
{
    delete bridge;
    bridge = nullptr;
}

#include "mic.moc"
