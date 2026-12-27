#pragma once
#include "process_monitor.h"

// Reads only the current token for capability detection (not a process scan).
bool windowsProcessMonitorSupported();
// Runtime numeric PID enumeration; no paths, command lines, or control rights.
ProcessFrame readWindowsProcessFrame(const std::atomic_bool *cancelled);
// Same reader with an exact bounded PID set, used by the self-only native test.
ProcessFrame readWindowsProcessFrameForPids(const QList<uint> &pids, const std::atomic_bool *cancelled);
