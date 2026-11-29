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


## Footprint of a form in tiles (wide x tall). Class from the form's base and footprint_by_tag,
## then the class-to-tiles table in data/footprints.json.
func footprint_tiles(form_id: String) -> Vector2i:
	var f: Dictionary = form(form_id)
	var base: Dictionary = load_json("res://data/bases/%s.json" % str(f.get("base", "")).trim_prefix("base."))
	var cls: String = str(base.get("footprint", "standard"))
	var by_tag: Dictionary = base.get("footprint_by_tag", {})
	for t in f.get("extra_tags", []):
		var tag: String = str(t.get("tag", ""))
		if by_tag.has(tag):
			cls = str(by_tag[tag])
	var table: Dictionary = load_json("res://data/footprints.json").get("classes", {})
	var wh: Array = table.get(cls, [1, 1])
	return Vector2i(int(wh[0]), int(wh[1]))


## Initiative of a form. Highest acts first. null (not assigned yet) counts as the unset value
## from data/initiative.json.
func initiative_of(form_id: String) -> int:
	var rules_file: Dictionary = load_json("res://data/initiative.json")
	var v: Variant = form(form_id).get("initiative", null)
	if v == null:
		return int(rules_file.get("unset_value", 0))
	return int(v)


func initiative_assigned(form_id: String) -> bool:
	return form(form_id).get("initiative", null) != null


## Tiles a unit can walk in one turn: floor(speed / speed_per_tile). Speed is a placeholder in
## data/prototype/m1_battle.json. A mobile unit never has less than min_base_speed. A stationary
## unit has stationary_tiles (0). The numbers come from data/battle_rules.json turn_model.movement.
func move_tiles(form_id: String) -> int:
	var mv: Dictionary = rules["turn_model"]["movement"]
	var fdata: Dictionary = proto.get("forms", {}).get(form_id, {})
	if bool(fdata.get("stationary", false)):
		return int(mv["stationary_tiles"])
	var speed: float = maxf(float(fdata.get("speed", mv["min_base_speed"])), float(mv["min_base_speed"]))
	return int(floor(speed / float(mv["speed_per_tile"])))
