"""Environment boundary shared with isolated-profile.sh; no live account paths."""
import os
from pathlib import Path

_KEYS = Path(__file__).with_name("isolated-env-keys.txt")


def sanitized_environment(source=None):
    """Copy a process environment, omitting documented sensitive overrides."""
    env = dict(os.environ if source is None else source)
    for row in _KEYS.read_text(encoding="utf-8").splitlines():
        key = row.strip()
        if key and not key.startswith("#"):
            env.pop(key, None)
    return env


def isolated_environment(root, source=None):
    """Create empty and private profile directories; caller controls display/bus."""
    root = Path(root).resolve()
    env = sanitized_environment(source)
    for key, name in (("HOME", "home"), ("XDG_CONFIG_HOME", "config"), ("XDG_DATA_HOME", "data"),
                      ("XDG_CACHE_HOME", "cache"), ("XDG_STATE_HOME", "state"), ("XDG_RUNTIME_DIR", "runtime")):
        directory = root / name
        directory.mkdir(mode=0o700)
        env[key] = str(directory)
    return env
