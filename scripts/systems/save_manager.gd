extends Node
## One save slot with one backup, stored as versioned JSON in user://.
## Autoload named "SaveManager" (listed before the managers that register
## with it). It never contains game rules: managers own their data and only
## hand over dictionaries.
##
## A manager registers with register(key, self) and must provide:
##   to_dict() -> Dictionary, validate_dict(data) -> bool (no side effects),
##   from_dict(data) -> bool, reset() -> void (its New Game defaults).
##
## Loading is all or nothing: every section is validated before any manager
## changes. A section missing from an older save gives that manager its
## defaults. Results are {"ok": bool, "message": String, ...} so the UI can
## show the text as it is.

const SAVE_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://save.json"
const MAX_SAVE_BYTES: int = 1048576
const REQUIRED_METHODS: Array[StringName] = [
	&"to_dict", &"validate_dict", &"from_dict", &"reset",
]
## Largest whole number a float can hold exactly; JSON numbers arrive as floats.
const MAX_SAFE_INT: float = 9007199254740991.0

const MSG_SAVED: String = "Game saved"
const MSG_LOADED: String = "Game loaded."
const MSG_NO_SAVE: String = "No saved game found."
const MSG_UNREADABLE: String = "Your saved game could not be read."
const MSG_NEWER: String = "This save was made by a newer version of the game."
const MSG_BACKUP_USED: String = \
		"Your latest save could not be read, so the backup was loaded."
const MSG_WRITE_FAILED: String = \
		"Could not save the game. Check free disk space and try again."
const MSG_REPLACE_FAILED_RESTORED: String = \
		"Could not save the game. Your previous save was kept."
const MSG_REPLACE_FAILED_LOST: String = \
		"Could not save the game, and the previous save could not be restored."

## Tests set this to a path under user://tests/. The backup and temporary
## file names are derived from it.
var save_path: String = DEFAULT_SAVE_PATH

var _managers: Dictionary = {}


func get_backup_path() -> String:
	return save_path.get_basename() + ".backup.json"


func get_temp_path() -> String:
	return save_path.get_basename() + ".tmp"


## Adds a manager to the save. Returns false for a duplicate key or an object
## that lacks a required method.
func register(key: StringName, manager: Object) -> bool:
	if _managers.has(key):
		push_error("SaveManager: '%s' is already registered." % key)
		return false
	if manager == null:
		push_error("SaveManager: cannot register null as '%s'." % key)
		return false
	for method: StringName in REQUIRED_METHODS:
		if not manager.has_method(method):
			push_error("SaveManager: '%s' has no %s()." % [key, method])
			return false
	_managers[key] = manager
	return true


## Puts every registered manager into its New Game state. Never touches the
## save files: they are replaced only when the player saves again.
func reset_all() -> void:
	for manager: Object in _live_managers().values():
		manager.call("reset")


## True when the main file or the backup exists, valid or not.
func has_any_save_file() -> bool:
	return FileAccess.file_exists(save_path) \
			or FileAccess.file_exists(get_backup_path())


## True when the main file or the backup could be loaded. Changes nothing.
func has_valid_save() -> bool:
	for path: String in [save_path, get_backup_path()]:
		if FileAccess.file_exists(path) and _inspect(path)["ok"]:
			return true
	return false


## Loads the main save, or the backup if the main one is unusable.
## Either every manager is updated or none is.
func load_game() -> Dictionary:
	var paths: Array[String] = [save_path, get_backup_path()]
	var first_error: String = ""
	for index: int in paths.size():
		if not FileAccess.file_exists(paths[index]):
			continue
		var inspected: Dictionary = _inspect(paths[index])
		if inspected["ok"]:
			_apply(inspected["sections"])
			var used_backup: bool = index == 1
			return {
				"ok": true,
				"used_backup": used_backup,
				"message": MSG_BACKUP_USED if used_backup else MSG_LOADED,
			}
		if first_error.is_empty():
			first_error = inspected["error"]
	if first_error.is_empty():
		return {"ok": false, "used_backup": false, "message": MSG_NO_SAVE}
	return {"ok": false, "used_backup": false, "message": first_error}


## Writes the save: temporary file first, checked, then the old main save
## becomes the backup (only if it is itself valid), then the temporary file
## becomes the main save.
func save_game() -> Dictionary:
	var sections: Dictionary = {}
	var managers: Dictionary = _live_managers()
	for key: StringName in managers:
		var manager: Object = managers[key]
		sections[String(key)] = manager.call("to_dict")
	var text: String = JSON.stringify(
			{"version": SAVE_VERSION, "managers": sections}, "\t")

	var temp_path: String = get_temp_path()
	var dir_error: Error = DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		return _result(false, MSG_WRITE_FAILED)
	if not _write_text(temp_path, text):
		_remove(temp_path)
		return _result(false, MSG_WRITE_FAILED)
	if not _inspect(temp_path)["ok"]:
		_remove(temp_path)
		return _result(false, MSG_WRITE_FAILED)

	var backup_path: String = get_backup_path()
	var moved_to_backup: bool = false
	# A damaged main save must never replace a good backup.
	if FileAccess.file_exists(save_path) and _inspect(save_path)["ok"]:
		if not _replace_file(save_path, backup_path):
			_remove(temp_path)
			return _result(false, MSG_REPLACE_FAILED_RESTORED)
		moved_to_backup = true

	if not _replace_file(temp_path, save_path):
		_remove(temp_path)
		if moved_to_backup:
			# Copy (not move) so the backup stays in place.
			if DirAccess.copy_absolute(backup_path, save_path) == OK:
				return _result(false, MSG_REPLACE_FAILED_RESTORED)
			return _result(false, MSG_REPLACE_FAILED_LOST)
		return _result(false, MSG_WRITE_FAILED)
	return _result(true, MSG_SAVED)


## Moves from_path over to_path. Windows can refuse to rename onto an
## existing file, so it removes the target and tries once more.
## Separate method so tests can make it fail.
func _replace_file(from_path: String, to_path: String) -> bool:
	if DirAccess.rename_absolute(from_path, to_path) == OK:
		return true
	if FileAccess.file_exists(to_path) and _remove(to_path):
		return DirAccess.rename_absolute(from_path, to_path) == OK
	return false


func _write_text(path: String, text: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	var stored: bool = file.store_string(text)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	return stored and write_error == OK


func _remove(path: String) -> bool:
	return DirAccess.remove_absolute(path) == OK


## Reads and fully validates one file without changing any manager.
## Returns {ok, error, sections}.
func _inspect(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _bad(MSG_UNREADABLE)
	if file.get_length() > MAX_SAVE_BYTES:
		file.close()
		return _bad(MSG_UNREADABLE)
	var text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _bad(MSG_UNREADABLE)
	if not json.data is Dictionary:
		return _bad(MSG_UNREADABLE)
	var root: Dictionary = json.data

	var version: Variant = _to_whole_number(root.get("version"))
	if version == null or version < 1:
		return _bad(MSG_UNREADABLE)
	if version > SAVE_VERSION:
		return _bad(MSG_NEWER)
	if not root.get("managers") is Dictionary:
		return _bad(MSG_UNREADABLE)
	var saved: Dictionary = root["managers"]

	# Validate every present section before anything is applied. A missing
	# section is fine: that manager gets its defaults.
	var sections: Dictionary = {}
	var managers: Dictionary = _live_managers()
	for key: StringName in managers:
		var section_name: String = String(key)
		if not saved.has(section_name):
			continue
		if not saved[section_name] is Dictionary:
			return _bad(MSG_UNREADABLE)
		var section: Dictionary = saved[section_name]
		var manager: Object = managers[key]
		if not manager.call("validate_dict", section):
			return _bad(MSG_UNREADABLE)
		sections[key] = section
	return {"ok": true, "error": "", "sections": sections}


## Call only with sections that _inspect() accepted.
func _apply(sections: Dictionary) -> void:
	var managers: Dictionary = _live_managers()
	for key: StringName in managers:
		var manager: Object = managers[key]
		if sections.has(key):
			if not manager.call("from_dict", sections[key]):
				push_error("SaveManager: '%s' refused data it had validated." % key)
		else:
			manager.call("reset")


func _live_managers() -> Dictionary:
	var live: Dictionary = {}
	for key: StringName in _managers:
		if is_instance_valid(_managers[key]):
			live[key] = _managers[key]
	return live


## Returns an int for ints and whole floats, otherwise null.
func _to_whole_number(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT:
		var number: float = value
		if is_finite(number) and number == floorf(number) \
				and absf(number) <= MAX_SAFE_INT:
			return int(number)
	return null


func _bad(message: String) -> Dictionary:
	return {"ok": false, "error": message, "sections": {}}


func _result(ok: bool, message: String) -> Dictionary:
	return {"ok": ok, "message": message}
