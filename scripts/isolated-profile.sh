# Shared profile boundary for local previews and regression runs.
prizma_use_isolated_profile() {
    local state=$1
    mkdir -m 700 "$state"/{home,config,data,cache,state,runtime}
    # Keep one list of sensitive overrides for shell and Python fixtures.
    local key keys_file; keys_file="$(dirname -- "${BASH_SOURCE[0]}")/isolated-env-keys.txt"
    while IFS= read -r key; do
        [[ -z "$key" || "$key" == \#* ]] || unset "$key"
    done < "$keys_file"
    export HOME="$state/home" XDG_CONFIG_HOME="$state/config" XDG_DATA_HOME="$state/data"
    export XDG_CACHE_HOME="$state/cache" XDG_STATE_HOME="$state/state" XDG_RUNTIME_DIR="$state/runtime"
    export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_QPA_PLATFORMTHEME=generic
    export PYTHONDONTWRITEBYTECODE=1
}
