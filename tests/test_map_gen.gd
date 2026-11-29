extends Node
## Map generator tests: at most 4 obstacles, and a square unit can always cross the map.
## 4 x 4 is not a footprint class (data/footprints.json tops out at massive 3 x 3), so the test
## checks the clearance number from data (4) and also the largest real footprint, 3 x 3.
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
	_check(int(gen["obstacle_count"]["max"]) == 4 and int(gen["clearance_tiles"]) == 4, "the rules are in data: at most 4 obstacles, clearance 4 x 4")
	var over_cap: int = 0
	var no_lane: int = 0
	var no_lane_3: int = 0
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
		if not _walk_box(blocked, rules, 4):
			no_lane += 1
		if not _walk_box(blocked, rules, 3):
			no_lane_3 += 1
	_check(over_cap == 0, "%d maps: never more than 4 obstacles (most seen: %d)" % [seeds, most])
	_check(no_lane == 0, "%d maps: a 4 x 4 unit can cross from left to right and back (clearance from data)" % seeds)
	_check(no_lane_3 == 0, "%d maps: a 3 x 3 unit (the largest existing footprint) can cross too" % seeds)

	# The check itself: a wall of obstacles in one column must fail it. A gap too small must fail.
	var wall: Dictionary = {}
	for y in range(6):
		wall[Vector2i(5, y)] = true
	_check(not MapGen.lane_exists(wall, rules), "control: a full wall is reported as blocking")
	var narrow: Dictionary = {}
	for y in [0, 1, 4, 5]:
		narrow[Vector2i(5, y)] = true      # leaves a gap of 2 rows (2 and 3)
	_check(not MapGen.lane_exists(narrow, rules), "control: a gap of 2 rows blocks a 4 x 4 unit")
	var gap4: Dictionary = {}
	for y in [0, 1]:
		gap4[Vector2i(5, y)] = true        # leaves rows 2 to 5, a gap of 4
	_check(MapGen.lane_exists(gap4, rules), "control: a gap of 4 rows lets a 4 x 4 unit pass")
	print("%d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Independent walk of a square box over the grid (does not call MapGen.lane_exists).
func _walk_box(blocked: Dictionary, rules: Dictionary, n: int) -> bool:
	var cols: int = int(rules["grid"]["cols"])
	var rows: int = int(rules["grid"]["rows"])
	var seen: Dictionary = {}
	var stack: Array = []
	for y in range(rows - n + 1):
		stack.append(Vector2i(0, y))
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		if seen.has(cur) or cur.x < 0 or cur.y < 0 or cur.x > cols - n or cur.y > rows - n:
			continue
		var free: bool = true
		for i in range(n):
			for j in range(n):
				if blocked.has(cur + Vector2i(i, j)):
					free = false
		if not free:
			continue
		seen[cur] = true
		if cur.x == cols - n:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			stack.append(cur + d)
	return false
