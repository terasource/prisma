@tool
extends EditorPlugin
## Reports exports started in the editor to the Prizma panel. Writes one small file to the user's
## private runtime folder and reads nothing.

class ErrorLog extends Logger:
	var _lock := Mutex.new()
	var _first := ""
	var active := false

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if not active or error_type == ERROR_TYPE_WARNING:
			return
		_lock.lock()
		if _first.is_empty():
			var place := file.get_file()
			_first = (rationale if not rationale.is_empty() else code) + (" (%s:%d)" % [place, line] if not place.is_empty() else "")
		_lock.unlock()

	func begin() -> void:
		_lock.lock()
		_first = ""
		active = true
		_lock.unlock()

	func finish() -> String:
		_lock.lock()
		active = false
		var found := _first
		_lock.unlock()
		return found


class Watcher extends EditorExportPlugin:
	var log: ErrorLog
	var target := ""
	var began := 0

	func _get_name() -> String:
		return "PrizmaExportWatcher"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
		target = path
		began = int(Time.get_unix_time_from_system())
		log.begin()
		_report("running", "")
		# The export blocks the editor until it is over, so this runs right after it, packaging included.
		_conclude.call_deferred()

	func _conclude() -> void:
		if not log.active:
			return
		var problem := log.finish()
		var file := target if target.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(target)
		var made := FileAccess.file_exists(file) and FileAccess.get_modified_time(file) >= began - 1
		_report("done" if made else "failed", problem)

	func _report(state: String, problem: String) -> void:
		var runtime := OS.get_environment("XDG_RUNTIME_DIR")
		if runtime.is_empty():
			return
		var folder := runtime.path_join("prizma-jobs")
		if not DirAccess.dir_exists_absolute(folder):
			DirAccess.make_dir_absolute(folder)
		var name := folder.path_join("godot-%d.json" % OS.get_process_id())
		var file := FileAccess.open(name + ".new", FileAccess.WRITE)
		if file == null:
			return
		file.store_string(JSON.stringify({"state": state, "file": target.get_file(), "error": problem.left(300),
			"project": str(ProjectSettings.get_setting("application/config/name", ""))}))
		file.close()
		DirAccess.rename_absolute(name + ".new", name)


var _log := ErrorLog.new()
var _watcher := Watcher.new()


func _enter_tree() -> void:
	OS.add_logger(_log)
	_watcher.log = _log
	add_export_plugin(_watcher)


func _exit_tree() -> void:
	# An export from the command line ends the program before anything deferred runs.
	if _log.active:
		_watcher._conclude()
	remove_export_plugin(_watcher)
	OS.remove_logger(_log)
