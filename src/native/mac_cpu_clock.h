#pragma once
#include <QByteArray>
#include <QList>
#include <QRegularExpression>
#include <QStringList>
#include <QtGlobal>
#include <limits>

enum class MacCpuArchitecture { Intel, Arm };
constexpr int macCpuStates = 4;
constexpr int macMaximumCpus = 256;

// Audited exact Apple XNU release source tags. Do not extend the allowlist
// from version-family resemblance: the libproc time units are not a stable
// SDK promise. Unknown kernels or translated callers keep CPU unavailable.
inline quint64 macAuditedCpuInterval(const QByteArray &kernel, MacCpuArchitecture architecture,
                                    bool translatedOrUnknown, quint32 numer, quint32 denom)
{
    if (translatedOrUnknown || !numer || !denom || kernel.isEmpty() || kernel.size() > 1024) return 0;
    // Exact checked source releases, including several Tahoe updates.
    static const QStringList reviewedTags{
        "8020.140.41", "8796.141.3", "10063.141.1", "11215.81.4",
        "12377.1.9", "12377.41.6", "12377.61.12", "12377.81.4", "12377.101.15", "12377.121.6"
    };
    static const QRegularExpression grammar(
        R"(\ADarwin Kernel Version [^\r\n]{1,900}; root:xnu-([0-9]+\.[0-9]+\.[0-9]+)~[0-9]+/RELEASE_(X86_64|ARM64(?:_[A-Z0-9]+)?)\n?\z)");
    const auto match = grammar.match(QString::fromLatin1(kernel));
    if (!match.hasMatch() || !reviewedTags.contains(match.captured(1))) return 0;
    const bool intel = match.captured(2) == "X86_64";
    if (intel != (architecture == MacCpuArchitecture::Intel) || (intel && numer != denom)) return 0;

    // clock_timebase_init converts 10 ms to native absolute-time units.
    // Native Intel uses 1:1; ARM's kernel uses an integer frequency from
    // the same ratio. Require exact derivation, not an assumed ARM frequency.
    constexpr quint64 nanosPerSecond = 1000000000;
    const quint64 scaled = nanosPerSecond * quint64(denom);
    if (scaled % numer) return 0;
    const quint64 interval = (scaled / numer) / 100;
    return interval && interval <= std::numeric_limits<quint32>::max() ? interval : 0;
}

inline quint64 macAggregateMachTicks(const QList<quint32> &counters, quint64 interval)
{
    if (!interval || counters.isEmpty() || counters.size() % macCpuStates
        || counters.size() > macCpuStates * macMaximumCpus
        || interval > std::numeric_limits<quint32>::max()) return 0;
    quint64 sum = 0;
    for (const auto counter : counters) sum += counter; // bounded 1024 × uint32
    if (!sum || sum > std::numeric_limits<quint64>::max() / interval) return 0;
    return sum * interval;
}
