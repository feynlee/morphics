class_name PlayerPresets
extends RefCounted
## Saved player presets, one per form, in the user data folder (not in the repo).
## File: user://player_presets.json  { "version": 1, "presets": { "<form id>": { preset } } }

static var path: String = "user://player_presets.json"


static func load_all() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var presets: Variant = (parsed as Dictionary).get("presets", {})
	return presets if typeof(presets) == TYPE_DICTIONARY else {}


static func load_for(form_id: String) -> Dictionary:
	var all: Dictionary = load_all()
	var p: Variant = all.get(form_id, {})
	return p if typeof(p) == TYPE_DICTIONARY else {}


## Save the preset for a form. Returns false when the file cannot be written.
static func save_for(form_id: String, preset: Dictionary) -> bool:
	var all: Dictionary = load_all()
	all[form_id] = preset
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PlayerPresets: cannot write %s" % path)
		return false
	file.store_string(JSON.stringify({"version": 1, "presets": all}, "  "))
	return true


static func delete_file() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
