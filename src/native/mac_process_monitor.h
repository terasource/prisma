#pragma once
#include "process_monitor.h"

// Reads current token/console session only; no enumeration during startup.
bool macProcessMonitorSupported();
// No process enumeration or host load sampling; verified clock capability only.
bool macProcessCpuSupported();
ProcessFrame readMacProcessFrame(const std::atomic_bool *cancelled);
// Exact candidate set for the native self-only test; same owner/identity checks.
ProcessFrame readMacProcessFrameForPids(const QList<uint> &pids, const std::atomic_bool *cancelled);
