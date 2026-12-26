# Shared profile boundary for local previews and regression runs.
prizma_use_isolated_profile() {
    local state=$1
    mkdir -m 700 "$state"/{home,config,data,cache,state,runtime}
    unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET XAUTHORITY SESSION_MANAGER DBUS_SESSION_BUS_ADDRESS DBUS_SESSION_BUS_PID
    unset QT_SCALE_FACTOR QT_SCREEN_SCALE_FACTORS QT_PLUGIN_PATH QML_IMPORT_PATH QML2_IMPORT_PATH
    unset CODEX_HOME CLAUDE_CONFIG_DIR GEMINI_CLI_HOME
    export HOME="$state/home" XDG_CONFIG_HOME="$state/config" XDG_DATA_HOME="$state/data"
    export XDG_CACHE_HOME="$state/cache" XDG_STATE_HOME="$state/state" XDG_RUNTIME_DIR="$state/runtime"
    export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME=generic
    export PYTHONDONTWRITEBYTECODE=1
}
