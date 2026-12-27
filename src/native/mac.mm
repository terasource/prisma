#include "platform.h"

#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <CoreAudio/CoreAudio.h>

#include <QCursor>
#include <QDateTime>
#include <QProcess>
#include <QScreen>
#include <QTimer>

namespace {
NSWindow *native(QQuickWindow *window)
{
    return reinterpret_cast<NSView *>(window->winId()).window;
}

AudioDeviceID audioDevice(bool input = false)
{
    const AudioObjectPropertyAddress address{AudioObjectPropertySelector(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice),
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    AudioDeviceID device = kAudioObjectUnknown;
    UInt32 size = sizeof(device);
    AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, nullptr, &size, &device);
    return device;
}

template<typename T>
bool audioProperty(AudioDeviceID device, AudioObjectPropertySelector selector, T &value, bool write, bool input = false)
{
    const AudioObjectPropertyAddress address{selector, AudioObjectPropertyScope(input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput), kAudioObjectPropertyElementMain};
    UInt32 size = sizeof(value);
    if (device == kAudioObjectUnknown || !AudioObjectHasProperty(device, &address)) return false;
    Boolean writable = false;
    if (input && (AudioObjectIsPropertySettable(device, &address, &writable) != noErr || !writable)) return false;
    if (write) return AudioObjectSetPropertyData(device, &address, 0, nullptr, size, &value) == noErr;
    return AudioObjectGetPropertyData(device, &address, 0, nullptr, &size, &value) == noErr;
}
}

namespace Platform {
void prepare() { [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory]; }

bool loginSupported()
{
    if (@available(macOS 13.0, *)) return true;
    return false;
}
bool startsAtLogin()
{
    if (@available(macOS 13.0, *)) return SMAppService.mainAppService.status == SMAppServiceStatusEnabled;
    return false;
}
bool setStartsAtLogin(bool enabled)
{
    if (@available(macOS 13.0, *)) {
        auto *service = SMAppService.mainAppService;
        NSError *error = nil;
        if (!enabled) return [service unregisterAndReturnError:&error];
        if (service.status != SMAppServiceStatusRequiresApproval && ![service registerAndReturnError:&error])
            return false;
        if (service.status == SMAppServiceStatusRequiresApproval)
            [SMAppService openSystemSettingsLoginItems];
        return startsAtLogin();
    }
    return false;
}
bool openSystemSettings(const QString &route)
{
    if (route == "general") {
        NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
        NSURL *url = [workspace URLForApplicationWithBundleIdentifier:@"com.apple.systempreferences"];
        return url && [workspace openURL:url];
    }
    if (route == "startup") {
        if (@available(macOS 13.0, *)) {
            [SMAppService openSystemSettingsLoginItems];
            return true;
        }
    }
    return false;
}
bool setMicMuted(bool muted)
{
    UInt32 silence = muted;
    return audioProperty(audioDevice(true), kAudioDevicePropertyMute, silence, true, true);
}

void configureTint(QQuickWindow *window)
{
    auto *layer = native(window);
    layer.ignoresMouseEvents = YES;
    layer.hasShadow = NO;
    layer.hidesOnDeactivate = NO;
    layer.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces
        | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
}

bool stayAwake(bool enabled)
{
    static IOPMAssertionID assertion = kIOPMNullAssertionID;
    if (enabled)
        return IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep,
            kIOPMAssertionLevelOn, CFSTR("Prizma"), &assertion) == kIOReturnSuccess;
    if (IOPMAssertionRelease(assertion) != kIOReturnSuccess) return false;
    assertion = kIOPMNullAssertionID;
    return true;
}

int topInset(QQuickWindow *window)
{
    auto *screen = window->screen();
    // Controls start under the camera, including when the menu bar is hidden.
    int safe = screen->availableGeometry().top() - screen->geometry().top();
    if (@available(macOS 12.0, *)) {
        NSScreen *display = native(window).screen;
        if (display) safe = qMax(safe, qCeil(display.safeAreaInsets.top));
    }
    return safe;
}

void configure(QQuickWindow *window)
{
    auto *panel = native(window);
    panel.level = NSFloatingWindowLevel;
    panel.hidesOnDeactivate = NO;
    panel.hasShadow = NO;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces
        | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
    // Cocoa window masks clip the drawing. Also pass mouse events through
    // the rest of the transparent Qt window, including to other applications.
    auto *timer = new QTimer(window);
    QObject::connect(timer, &QTimer::timeout, window, [window] {
        native(window).ignoresMouseEvents = !window->mask().contains(window->mapFromGlobal(QCursor::pos()));
    });
    timer->start(25);
}

void activate(QQuickWindow *window)
{
    [NSApp activateIgnoringOtherApps:YES];
    [native(window) makeKeyAndOrderFront:nil];
}

QVariantMap readings()
{
    QVariantMap result;
    if (auto info = IOPSCopyPowerSourcesInfo()) {
        if (auto sources = IOPSCopyPowerSourcesList(info)) {
            for (CFIndex i = 0; i < CFArrayGetCount(sources); ++i) {
                auto source = IOPSGetPowerSourceDescription(info, CFArrayGetValueAtIndex(sources, i));
                if (!source) continue;
                NSDictionary *data = (__bridge NSDictionary *)source;
                if (![data[@kIOPSTypeKey] isEqualToString:@kIOPSInternalBatteryType]) continue;
                int capacity = [data[@kIOPSMaxCapacityKey] intValue];
                if (capacity <= 0) continue;
                int current = [data[@kIOPSCurrentCapacityKey] intValue];
                result["battery"] = qBound(0, qRound(current * 100.0 / capacity), 100);
                result["charging"] = bool([data[@kIOPSIsChargingKey] boolValue]);
                result["full"] = current >= capacity;
                const bool unplugged = [data[@kIOPSPowerSourceStateKey] isEqualToString:@kIOPSBatteryPowerValue];
                const bool charging = result.value("charging").toBool();
                result["batteryState"] = unplugged ? "discharging" : charging ? "charging"
                    : current >= capacity ? "full" : "plugged";
                int minutes = [data[unplugged ? @kIOPSTimeToEmptyKey : @kIOPSTimeToFullChargeKey] intValue];
                if ((unplugged || charging) && minutes > 0) result["batterySeconds"] = minutes * 60;
                break;
            }
            CFRelease(sources);
        }
        CFRelease(info);
    }
    const auto device = audioDevice();
    Float32 volume = 0;
    UInt32 muted = 0;
    if (audioProperty(device, kAudioDevicePropertyVolumeScalar, volume, false))
        result["volume"] = qRound(volume * 100);
    if (audioProperty(device, kAudioDevicePropertyMute, muted, false))
        result["muted"] = muted != 0;
    if (audioProperty(audioDevice(true), kAudioDevicePropertyMute, muted, false, true))
        result["micMuted"] = muted != 0;
    return result;
}

VolumeHook watchVolume(VolumeHook changed)
{
    const auto device = audioDevice();
    if (!device) return {};
    AudioObjectPropertyListenerBlock handler = Block_copy(^(UInt32, const AudioObjectPropertyAddress *) {
        changed();
    });
    const AudioObjectPropertyAddress level{kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, kAudioObjectPropertyElementMain};
    const AudioObjectPropertyAddress mute{kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, kAudioObjectPropertyElementMain};
    auto queue = dispatch_get_main_queue();
    AudioObjectAddPropertyListenerBlock(device, &level, queue, handler);
    AudioObjectAddPropertyListenerBlock(device, &mute, queue, handler);
    return [device, level, mute, queue, handler] {
        AudioObjectRemovePropertyListenerBlock(device, &level, queue, handler);
        AudioObjectRemovePropertyListenerBlock(device, &mute, queue, handler);
        Block_release(handler);
    };
}

void setVolume(int percent, bool muted)
{
    const auto device = audioDevice();
    Float32 volume = percent / 100.f;
    UInt32 silence = muted;
    audioProperty(device, kAudioDevicePropertyVolumeScalar, volume, true);
    audioProperty(device, kAudioDevicePropertyMute, silence, true);
}

QVariantMap media(const QString &command, qint64 position)
{
    // Never launch a player to query it. Only a running app with Automation
    // permission can supply metadata. User-controlled track text is output only.
    @autoreleasepool {
        static QString current;
        QVariantMap paused;
        const bool hadCommand = !command.isEmpty();
        for (const auto &name : {QStringLiteral("Music"), QStringLiteral("Spotify")}) {
            const bool music = name == "Music";
            NSString *identifier = music ? @"com.apple.Music" : @"com.spotify.client";
            if (![NSRunningApplication runningApplicationsWithBundleIdentifier:identifier].count) continue;
            QString operation;
            if (hadCommand && name == current) {
                if (command == "PlayPause") operation = "playpause";
                if (command == "Previous") operation = "previous track";
                if (command == "Next") operation = "next track";
                if (command == "Seek") operation = "set player position to " + QString::number(qMax<qint64>(0, position) / 1000.);
            }
            const auto script = QStringLiteral(
                "if application \"%1\" is not running then return \"\"\n"
                "tell application \"%1\"\n%2\n"
                "if player state is stopped then return \"\"\n"
                "set sep to ASCII character 31\n"
                "return (player state as text) & sep & (name of current track) & sep & (artist of current track) & sep & "
                "(round ((duration of current track) * %3)) & sep & (round (player position * 1000)) & sep & %4\nend tell")
                .arg(name, operation, music ? "1000" : "1", music ? "\"\"" : "(artwork url of current track)");
            QProcess task;
            task.start("/usr/bin/osascript", {"-e", script});
            if (!task.waitForFinished(10000)) { task.kill(); continue; }
            if (task.exitCode() != 0) continue;
            const auto fields = QString::fromUtf8(task.readAllStandardOutput()).trimmed().split(QChar(31));
            if (fields.size() < 5) continue;
            const bool playing = fields[0] == "playing";
            const QVariantMap info{{"app", name}, {"player", name}, {"available", true}, {"playing", playing},
                {"previous", true}, {"next", true}, {"pausable", true}, {"canSeek", true},
                {"title", fields[1]}, {"artist", fields[2]}, {"duration", fields[3].toLongLong()},
                {"position", fields[4].toLongLong()}, {"sampledAt", QDateTime::currentMSecsSinceEpoch()},
                {"playable", true}, {"artwork", fields.value(5)}};
            if (playing) { current = name; return info; }
            if (paused.isEmpty() || current == name) paused = info;
        }
        current = paused.value("app").toString();
        return paused;
    }
}

// macOS owns window switching, the Dock.
Windows windows() { return {}; }
bool showDesktopSupported() { return false; }
bool toggleDesktop() { return false; }
bool windowAction(const QVariantMap &, const QString &, const QString &) { return false; }
}
