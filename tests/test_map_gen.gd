extends Node
## Map generator tests: at most 4 obstacles, and a walkable path always joins the two start zones.
## Every unit is 1x1 (Ziyue, 2026-11-29), so there is no multi-tile clearance rule.
##   godot --headless --path . res://tests/test_map_gen.tscn

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("ok    ", label)
	else:
		_fails += 1
		print("FAIL  ", label)


func _ready() -> void:
	await get_tree().process_frame
	var rules: Dictionary = Data.rules
	var gen: Dictionary = rules["generation"]
	_check(int(gen["obstacle_count"]["max"]) == 4, "the obstacle cap is in data: at most 4")
	_check(not gen.has("clearance_tiles"), "the multi-tile clearance rule is gone from the data")
	var over_cap: int = 0
	var no_path: int = 0
	var most: int = 0
	var seeds: int = 300
	for seed_value in range(seeds):
		var m: Dictionary = MapGen.generate(rules, Data.proto, seed_value)
		var blocked: Dictionary = {}
		for o in m["obstacles"]:
			blocked[o["cell"]] = true
		most = maxi(most, m["obstacles"].size())
		if m["obstacles"].size() > 4:
			over_cap += 1
		for it in m["interactables"]:
			if bool(Data.proto["interactables"].get(it["kind"], {}).get("blocks_movement", false)):
				blocked[it["cell"]] = true
		if not MapGen.path_exists(blocked, rules):
			no_path += 1
	_check(over_cap == 0, "%d maps: never more than 4 obstacles (most seen: %d)" % [seeds, most])
	_check(no_path == 0, "%d maps: a walkable path always joins the two start zones" % seeds)

	var wall: Dictionary = {}
	for y in range(6):
		wall[Vector2i(5, y)] = true
	_check(not MapGen.path_exists(wall, rules), "control: a full wall is reported as blocking")
	var gap: Dictionary = {}
	for y in range(5):
		gap[Vector2i(5, y)] = true
	_check(MapGen.path_exists(gap, rules), "control: a gap of one tile lets a unit pass")
	print("%d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
