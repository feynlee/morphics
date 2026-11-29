extends Node
## Autoload "Data". Loads the JSON data files. It holds no game rules.
## Every number the game uses comes from the files in res://data.

var rules: Dictionary = {}
var targets: Dictionary = {}       # target id -> target dict
var options: Dictionary = {}       # option id -> option dict
var conditions: Dictionary = {}    # condition id -> condition dict
var morph_rules: Dictionary = {}
var morph_ability_rules: Dictionary = {}
var proto: Dictionary = {}         # data/prototype/m1_battle.json (placeholder numbers)

var _cache: Dictionary = {}


func _ready() -> void:
	rules = load_json("res://data/battle_rules.json")
	for t in load_json("res://data/battle_targets.json").get("targets", []):
		targets[t["id"]] = t
	var opt_file: Dictionary = load_json("res://data/battle_options.json")
	for o in opt_file.get("options", []):
		options[o["id"]] = o
	for c in opt_file.get("conditions", []):
		conditions[c["id"]] = c
	morph_rules = load_json("res://data/morph_rules.json")
	morph_ability_rules = load_json("res://data/morph_ability_rules.json")
	proto = load_json("res://data/prototype/m1_battle.json")


func load_json(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Data: cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Data: %s is not a JSON object" % path)
		return {}
	_cache[path] = parsed
	return parsed


func form(id: String) -> Dictionary:
	return load_json("res://data/forms/%s.json" % id.trim_prefix("form."))


func skill(id: String) -> Dictionary:
	return load_json("res://data/skills/%s.json" % id.trim_prefix("skill."))


func preset(id: String) -> Dictionary:
	return load_json("res://data/presets/%s.json" % id.trim_prefix("preset."))


## Morph cooldown in seconds, clamped to the min and max of the morph rules.
func morph_cooldown() -> float:
	var cd: Dictionary = morph_rules.get("cooldown_s", {})
	var value: float = float(cd.get("default", 7))
	return clampf(value, float(cd.get("min", 5)), float(cd.get("max", 10)))
