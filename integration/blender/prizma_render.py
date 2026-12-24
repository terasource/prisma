"""Tells Prizma when a render starts, advances and ends. Installed as a Blender startup script."""
import json
import os
from pathlib import Path

import bpy
from bpy.app.handlers import persistent


def report(state, scene=None, progress=-1):
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    if not os.path.isabs(runtime):
        return
    try:
        folder = Path(runtime) / "prizma-jobs"
        folder.mkdir(mode=0o700, exist_ok=True)
        target = folder / f"blender-{os.getpid()}.json"
        pending = target.with_suffix(".tmp")
        pending.write_text(json.dumps({
            "state": state, "progress": progress, "file": bpy.path.basename(bpy.data.filepath) or "Untitled"}))
        os.replace(pending, target)
    except OSError:
        pass  # A render must never fail because of a status message.


@persistent
def started(scene, *_):
    report("running", scene)


@persistent
def frame_done(scene, *_):
    frames = scene.frame_end - scene.frame_start + 1
    if frames > 1 and scene.frame_start <= scene.frame_current <= scene.frame_end:
        report("running", scene, round(100 * (scene.frame_current - scene.frame_start + 1) / frames))


@persistent
def completed(scene, *_):
    report("done", scene, 100)


@persistent
def cancelled(scene, *_):
    report("cancelled", scene)


HANDLERS = (("render_init", started), ("render_write", frame_done), ("render_complete", completed),
            ("render_cancel", cancelled))


def register():
    for name, handler in HANDLERS:
        handlers = getattr(bpy.app.handlers, name)
        if handler not in handlers:
            handlers.append(handler)


def unregister():
    for name, handler in HANDLERS:
        handlers = getattr(bpy.app.handlers, name)
        if handler in handlers:
            handlers.remove(handler)
