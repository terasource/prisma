#pragma once
#include <QtGlobal>
#include <limits>

// Internal only. The UI receives no UID, GID, session, or start identity.
struct MacProcessScope {
    quint32 user = 0, group = 0, session = 0;
    bool activeConsole = false;

    bool allowed() const { return activeConsole && user != 0 && group != 0 && session != 0; }
};

struct MacProcessIdentity {
    quint32 pid = 0, effective = 0, real = 0, saved = 0;
    quint32 effectiveGroup = 0, realGroup = 0, savedGroup = 0, session = 0;
    quint64 startSeconds = 0, startMicros = 0;
    bool privileged = true;
};

inline quint64 macProcessStart(const MacProcessIdentity &value)
{
    constexpr quint64 microsPerSecond = 1000000;
    if (!value.startSeconds || value.startMicros >= microsPerSecond
        || value.startSeconds > (std::numeric_limits<quint64>::max() - value.startMicros) / microsPerSecond)
        return 0;
    return value.startSeconds * microsPerSecond + value.startMicros;
}

inline bool macProcessAllowed(const MacProcessScope &scope, const MacProcessIdentity &candidate)
{
    return scope.allowed() && candidate.pid != 0 && !candidate.privileged
        && scope.user == candidate.effective && scope.user == candidate.real && scope.user == candidate.saved
        && scope.group == candidate.effectiveGroup && scope.group == candidate.realGroup && scope.group == candidate.savedGroup
        && scope.session == candidate.session && macProcessStart(candidate) != 0;
}

inline bool sameMacProcess(const MacProcessScope &scope, const MacProcessIdentity &a, const MacProcessIdentity &b)
{
    return macProcessAllowed(scope, a) && macProcessAllowed(scope, b)
        && a.pid == b.pid && macProcessStart(a) == macProcessStart(b);
}
