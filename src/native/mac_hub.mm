#include "hub.h"

#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
#import <CoreAudio/CATapDescription.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <CoreWLAN/CoreWLAN.h>
#import <UserNotifications/UserNotifications.h>
#include <QSet>
#include <QThread>
#include <atomic>
#include <cmath>
#include <dlfcn.h>
#include <libproc.h>
#include <map>
#include <memory>
#include <unistd.h>

namespace {
AudioObjectPropertyAddress address(AudioObjectPropertySelector selector,
    AudioObjectPropertyScope scope = kAudioObjectPropertyScopeGlobal)
{
    return {selector, scope, kAudioObjectPropertyElementMain};
}
template<class T>
T readProperty(AudioObjectID id, AudioObjectPropertyAddress property)
{
    T result{};
    UInt32 size = sizeof(result);
    if (AudioObjectGetPropertyData(id, &property, 0, nullptr, &size, &result) != noErr) return {};
    return result;
}
QString stringProperty(AudioObjectID id, AudioObjectPropertySelector selector)
{
    auto value = readProperty<CFStringRef>(id, address(selector));
    if (!value) return {};
    auto result = QString::fromCFString(value);
    CFRelease(value);
    return result;
}
QList<AudioObjectID> objects(AudioObjectID id, AudioObjectPropertyAddress property)
{
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(id, &property, 0, nullptr, &size) || !size) return {};
    QList<AudioObjectID> result(size / sizeof(AudioObjectID));
    if (AudioObjectGetPropertyData(id, &property, 0, nullptr, &size, result.data())) return {};
    result.resize(size / sizeof(AudioObjectID));
    return result;
}

// One private, output-only aggregate per adjusted process. The tap supplies
// its stereo input. At full volume the process returns to its original path.
struct Route {
    AudioObjectID tap = 0, aggregate = 0, output = 0;
    AudioDeviceIOProcID callback = nullptr;
    int volume = 100;
    bool muted = false;
    std::atomic<float> gain{1.f};
    float last = 1.f;
    ~Route()
    {
        if (callback) {
            AudioDeviceStop(aggregate, callback);
            AudioDeviceDestroyIOProcID(aggregate, callback);
        }
        if (aggregate) AudioHardwareDestroyAggregateDevice(aggregate);
        if (@available(macOS 14.4, *)) {
            if (tap) AudioHardwareDestroyProcessTap(tap);
        }
    }
    static OSStatus render(AudioDeviceID, const AudioTimeStamp *, const AudioBufferList *input,
        const AudioTimeStamp *, AudioBufferList *out, const AudioTimeStamp *, void *context)
    {
        auto &route = *static_cast<Route *>(context);
        const float target = route.gain.load(std::memory_order_relaxed);
        if (!input || !out) return noErr;
        UInt32 channel = 0;
        for (UInt32 i = 0; i < out->mNumberBuffers && channel < 2; ++i) {
            auto &dst = out->mBuffers[i];
            if (!dst.mData || !dst.mNumberChannels) continue;
            for (UInt32 n = 0; n < dst.mNumberChannels && channel < 2; ++n, ++channel) {
                UInt32 offset = channel;
                for (UInt32 j = 0; j < input->mNumberBuffers; ++j) {
                    const auto &src = input->mBuffers[j];
                    if (offset >= src.mNumberChannels) { offset -= src.mNumberChannels; continue; }
                    if (!src.mData) break;
                    const auto frames = std::min(src.mDataByteSize / src.mNumberChannels,
                                                 dst.mDataByteSize / dst.mNumberChannels) / sizeof(float);
                    const float delta = (target - route.last) / std::max<size_t>(1, frames);
                    for (size_t f = 0; f < frames; ++f)
                        static_cast<float *>(dst.mData)[f * dst.mNumberChannels + n] =
                            static_cast<const float *>(src.mData)[f * src.mNumberChannels + offset] * (route.last + delta * (f + 1));
                    break;
                }
            }
        }
        route.last = target;
        return noErr;
    }
    bool start(AudioObjectID process, AudioDeviceID device) API_AVAILABLE(macos(14.4))
    {
        output = device;
        auto uid = stringProperty(output, kAudioDevicePropertyDeviceUID);
        if (uid.isEmpty()) return false;
        CATapDescription *desc = [[CATapDescription alloc] initStereoMixdownOfProcesses:@[@(process)]];
        desc.privateTap = YES;
        desc.muteBehavior = CATapMutedWhenTapped;
        if (AudioHardwareCreateProcessTap(desc, &tap)) return false;
        NSDictionary *spec = @{
            @kAudioAggregateDeviceNameKey: @"Prizma Mixer",
            @kAudioAggregateDeviceUIDKey: NSUUID.UUID.UUIDString,
            @kAudioAggregateDeviceIsPrivateKey: @YES,
            @kAudioAggregateDeviceMainSubDeviceKey: uid.toNSString(),
            @kAudioAggregateDeviceSubDeviceListKey: @[@{@kAudioSubDeviceUIDKey: uid.toNSString(),
                                                       @kAudioSubDeviceInputChannelsKey: @0}],
            @kAudioAggregateDeviceTapAutoStartKey: @YES,
            @kAudioAggregateDeviceTapListKey: @[@{@kAudioSubTapUIDKey: desc.UUID.UUIDString,
                                                 @kAudioSubTapDriftCompensationKey: @YES}]
        };
        if (AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)spec, &aggregate)) return false;
        // Never monitor a hardware input or interpret non-float samples as audio.
        const auto inputs = objects(aggregate, address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeInput));
        if (inputs.size() != 1) return false;
        for (auto scope : {kAudioDevicePropertyScopeInput, kAudioDevicePropertyScopeOutput}) {
            const auto format = readProperty<AudioStreamBasicDescription>(aggregate,
                address(kAudioDevicePropertyStreamFormat, scope));
            if (format.mFormatID != kAudioFormatLinearPCM || !(format.mFormatFlags & kAudioFormatFlagIsFloat)
                || format.mBitsPerChannel != 32 || format.mChannelsPerFrame < 2
                || (scope == kAudioDevicePropertyScopeInput && format.mChannelsPerFrame != 2)) return false;
        }
        last = gain.load();
        return !AudioDeviceCreateIOProcID(aggregate, render, this, &callback) && !AudioDeviceStart(aggregate, callback);
    }
};
// A passive tap without hardware inputs or outputs. Only a peak crosses
// from the Core Audio callback to the UI thread.
struct PlaybackTap {
    AudioObjectID tap = 0, aggregate = 0;
    AudioDeviceIOProcID callback = nullptr;
    std::atomic<float> peak{0};

    ~PlaybackTap() {
        if (callback) {
            AudioDeviceStop(aggregate, callback);
            AudioDeviceDestroyIOProcID(aggregate, callback);
        }
        if (aggregate) AudioHardwareDestroyAggregateDevice(aggregate);
        if (@available(macOS 14.4, *)) {
            if (tap) AudioHardwareDestroyProcessTap(tap);
        }
    }
    static OSStatus measure(AudioDeviceID, const AudioTimeStamp *, const AudioBufferList *input,
        const AudioTimeStamp *, AudioBufferList *, const AudioTimeStamp *, void *context) {
        if (!input) return noErr;
        float value = 0.f;
        for (UInt32 i = 0; i < input->mNumberBuffers; ++i) {
            const auto &buffer = input->mBuffers[i];
            const auto *samples = static_cast<const float *>(buffer.mData);
            if (!samples) continue;
            for (size_t j = 0; j < buffer.mDataByteSize / sizeof(float); ++j)
                value = std::max(value, std::abs(samples[j]));
        }
        auto &level = static_cast<PlaybackTap *>(context)->peak;
        float prior = level.load(std::memory_order_relaxed);
        while (prior < value && !level.compare_exchange_weak(prior, value, std::memory_order_relaxed)) {}
        return noErr;
    }
    bool start() API_AVAILABLE(macos(14.4)) {
        CATapDescription *desc = [[CATapDescription alloc] initStereoGlobalTapButExcludeProcesses:@[]];
        desc.privateTap = YES;
        desc.muteBehavior = CATapUnmuted;
        if (AudioHardwareCreateProcessTap(desc, &tap)) return false;
        NSDictionary *spec = @{
            @kAudioAggregateDeviceNameKey: @"Prizma Output Meter",
            @kAudioAggregateDeviceUIDKey: NSUUID.UUID.UUIDString,
            @kAudioAggregateDeviceIsPrivateKey: @YES,
            @kAudioAggregateDeviceTapAutoStartKey: @YES,
            @kAudioAggregateDeviceTapListKey: @[@{@kAudioSubTapUIDKey: desc.UUID.UUIDString}]
        };
        if (AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)spec, &aggregate)) return false;
        const auto format = readProperty<AudioStreamBasicDescription>(aggregate,
            address(kAudioDevicePropertyStreamFormat, kAudioDevicePropertyScopeInput));
        if (format.mFormatID != kAudioFormatLinearPCM || !(format.mFormatFlags & kAudioFormatFlagIsFloat)
            || format.mBitsPerChannel != 32) return false;
        return !AudioDeviceCreateIOProcID(aggregate, measure, this, &callback) && !AudioDeviceStart(aggregate, callback);
    }
};
std::unique_ptr<PlaybackTap> playbackTap;
std::map<QString, std::unique_ptr<Route>> routes;
}

namespace Platform {
void startOutputMeter()
{
    if (@available(macOS 14.4, *)) {
        auto tap = std::make_unique<PlaybackTap>();
        if (tap->start()) playbackTap = std::move(tap);
    }
}
float readOutputMeter() { return playbackTap ? playbackTap->peak.exchange(0.f) : 0.f; }
void stopOutputMeter() { playbackTap.reset(); }

QStringList microphoneApps()
{
    QStringList apps;
    if (@available(macOS 14.4, *)) {
        const auto input = readProperty<AudioDeviceID>(kAudioObjectSystemObject, address(kAudioHardwarePropertyDefaultInputDevice));
        if (!input) return {};
        for (auto id : objects(kAudioObjectSystemObject, address(kAudioHardwarePropertyProcessObjectList))) {
            if (!readProperty<UInt32>(id, address(kAudioProcessPropertyIsRunningInput))
                || !objects(id, address(kAudioProcessPropertyDevices, kAudioDevicePropertyScopeInput)).contains(input)) continue;
            const auto pid = readProperty<pid_t>(id, address(kAudioProcessPropertyPID));
            if (pid <= 0 || pid == getpid()) continue;
            char name[PROC_PIDPATHINFO_MAXSIZE] = {};
            apps << (proc_name(pid, name, sizeof(name)) > 0 ? QString::fromUtf8(name) : QString::number(pid));
        }
    }
    return apps;
}

void stopMixer() { routes.clear(); }

QVariantMap mixer(const QVariantMap &changes)
{
    @autoreleasepool {
        auto prop = address(kAudioHardwarePropertyDefaultOutputDevice);
        auto output = readProperty<AudioDeviceID>(kAudioObjectSystemObject, prop);
        QVariantList outputs, players;
        bool failed = false;
        const auto selected = changes.value("@output").toMap().value("name").toString();
        for (auto id : objects(kAudioObjectSystemObject, address(kAudioHardwarePropertyDevices))) {
            if (objects(id, address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput)).isEmpty()) continue;
            auto name = stringProperty(id, kAudioObjectPropertyName);
            if (name.isEmpty() || name == "Prizma Mixer") continue;
            outputs.append(QVariantMap{{"name", QString::number(id)}, {"label", name}});
            if (selected == QString::number(id)) {
                routes.clear();
                failed = AudioObjectSetPropertyData(kAudioObjectSystemObject, &prop, 0, nullptr, sizeof(id), &id) != noErr;
                output = readProperty<AudioDeviceID>(kAudioObjectSystemObject, prop);
            }
        }
        if (@available(macOS 14.4, *)) {
            QSet<QString> live;
            for (auto id : objects(kAudioObjectSystemObject, address(kAudioHardwarePropertyProcessObjectList))) {
                const auto pid = readProperty<pid_t>(id, address(kAudioProcessPropertyPID));
                if (pid <= 0 || pid == getpid()) continue;
                const QString key = QString::number(id) + "-" + QString::number(pid);
                auto route = routes.find(key);
                if (route != routes.end() && route->second->output != output) {
                    routes.erase(route);
                    route = routes.end();
                }
                if (!readProperty<UInt32>(id, address(kAudioProcessPropertyIsRunningOutput)) && route == routes.end()) continue;
                live.insert(key);
                auto change = changes.value(key).toMap();
                if (!change.isEmpty()) {
                    auto &entry = routes[key];
                    if (!entry) entry = std::make_unique<Route>();
                    entry->muted = change.value("muted", entry->muted).toBool();
                    entry->volume = change.value("volume", entry->volume).toInt();
                    entry->gain = entry->muted ? 0.f : entry->volume / 100.f;
                    if (!entry->muted && entry->volume == 100) routes.erase(key);
                    else if (!entry->callback && !entry->start(id, output)) { routes.erase(key); failed = true; }
                    route = routes.find(key);
                }
                auto *active = route != routes.end() ? route->second.get() : nullptr;
                char buffer[PROC_PIDPATHINFO_MAXSIZE] = {};
                proc_name(pid, buffer, sizeof(buffer));
                auto name = QString::fromUtf8(buffer);
                if (name.isEmpty()) name = QString::number(pid);
                players.append(QVariantMap{{"key", key}, {"app", name}, {"indexes", QStringList{key}},
                    {"volume", active ? active->volume : 100}, {"muted", active && active->muted}});
            }
            std::erase_if(routes, [&live](const auto &entry) { return !live.contains(entry.first); });
        }
        return {{"players", players}, {"outputs", outputs}, {"output", QString::number(output)},
                {"routing", !routes.empty()}, {"failed", failed}};
    }
}

Work radioJob(const QString &device, bool on)
{
    return [device, on] {
        @autoreleasepool {
            CWInterface *wifi = [[CWWiFiClient sharedWiFiClient] interface];
            if (wifi && device == "wifi") [wifi setPower:on error:nullptr];
            // No public power setter. Hide the capability if either symbol disappears.
            static auto *lib = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LOCAL | RTLD_LAZY);
            static auto get = lib ? reinterpret_cast<int (*)()>(dlsym(lib, "IOBluetoothPreferenceGetControllerPowerState")) : nullptr;
            static auto set = lib ? reinterpret_cast<void (*)(int)>(dlsym(lib, "IOBluetoothPreferenceSetControllerPowerState")) : nullptr;
            const bool bluetooth = get && set && (get() == 0 || get() == 1);
            if (bluetooth && device == "bluetooth") set(on);
            for (int i = 0; i < 12; ++i) {
                if (device == "wifi" && wifi && bool(wifi.powerOn) != on) QThread::msleep(100);
                else if (device == "bluetooth" && bluetooth && bool(get()) != on) QThread::msleep(100);
                else break;
            }
            return QVariantMap{{"wifiReady", wifi != nil}, {"wifiOn", bool(wifi.powerOn)},
                {"bluetoothReady", bluetooth}, {"bluetoothOn", bluetooth && get() == 1}};
        }
    };
}

void notify(const QString &title, const QString &body)
{
    auto *center = UNUserNotificationCenter.currentNotificationCenter;
    auto *content = [[UNMutableNotificationContent alloc] init];
    content.title = title.toNSString();
    content.body = body.toNSString();
    content.sound = UNNotificationSound.defaultSound;
    [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound
        completionHandler:^(BOOL granted, NSError *) {
            if (!granted) return;
            auto *request = [UNNotificationRequest requestWithIdentifier:NSUUID.UUID.UUIDString content:content trigger:nil];
            [center addNotificationRequest:request withCompletionHandler:nil];
        }];
}
bool listenerSupported() { return false; }
Work noticeJob(bool) { return [] { return QVariantMap{}; }; }
}
