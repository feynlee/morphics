class_name MapGen
extends RefCounted
## Builds one battle map from data/battle_rules.json and the seed.
## Result: { "obstacles": [{cell, kind}], "interactables": [{cell, kind}],
##           "player_spawn": Vector2i, "enemy_spawns": [Vector2i] }


static func generate(rules: Dictionary, proto: Dictionary, seed_value: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var cols: int = int(rules["grid"]["cols"])
	var rows: int = int(rules["grid"]["rows"])
	var gen: Dictionary = rules["generation"]
	var mid: Dictionary = rules["zones"]["middle"]
	var keep_open: bool = bool(gen.get("keep_path_open", true))

	var n_obstacles: int = rng.randi_range(int(gen["obstacle_count"]["min"]), int(gen["obstacle_count"]["max"]))
	var n_inter: int = rng.randi_range(int(gen["interactable_count"]["min"]), int(gen["interactable_count"]["max"]))

	# Middle cells, shuffled with the seeded random source.
	var cells: Array = []
	for c in range(int(mid["col_min"]), int(mid["col_max"]) + 1):
		for r in range(rows):
			cells.append(Vector2i(c, r))
	_shuffle(cells, rng)

	var blocked: Dictionary = {}     # Vector2i -> true
	var obstacles: Array = []
	var interactables: Array = []
	var taken: Dictionary = {}       # any occupied middle cell

	var obstacle_defs: Array = proto.get("obstacles", [])
	for cell in cells:
		if obstacles.size() >= n_obstacles:
			break
		blocked[cell] = true
		if keep_open and not lane_exists(blocked, rules):
			blocked.erase(cell)
			continue
		taken[cell] = true
		obstacles.append({"cell": cell, "kind": _weighted_pick(obstacle_defs, rng)})

	# Interactables: distinct kinds, in a seeded order.
	var kinds: Array = (rules.get("interactables", []) as Array).duplicate()
	_shuffle(kinds, rng)
	var defs: Dictionary = proto.get("interactables", {})
	for kind in kinds:
		if interactables.size() >= n_inter:
			break
		var def: Dictionary = defs.get(kind, {})
		for cell in cells:
			if taken.has(cell):
				continue
			var solid: bool = bool(def.get("blocks_movement", false))
			if solid:
				blocked[cell] = true
				if keep_open and not lane_exists(blocked, rules):
					blocked.erase(cell)
					continue
			taken[cell] = true
			interactables.append({"cell": cell, "kind": kind})
			break

	var ps: Dictionary = rules["zones"]["player_start"]
	var es: Dictionary = rules["zones"]["enemy_start"]
	var enemy_count: int = (proto.get("enemies", []) as Array).size()
	var spawns: Array = []
	var used: Dictionary = {}
	for i in range(enemy_count):
		var cell: Vector2i = Vector2i(rng.randi_range(int(es["col_min"]), int(es["col_max"])), rng.randi_range(0, rows - 1))
		var guard: int = 0
		while used.has(cell) and guard < 100:
			cell = Vector2i(rng.randi_range(int(es["col_min"]), int(es["col_max"])), rng.randi_range(0, rows - 1))
			guard += 1
		used[cell] = true
		spawns.append(cell)
	var player_cell: Vector2i = Vector2i(rng.randi_range(int(ps["col_min"]), int(ps["col_max"])), rng.randi_range(0, rows - 1))
	return {
		"obstacles": obstacles,
		"interactables": interactables,
		"player_spawn": player_cell,
		"enemy_spawns": spawns,
		"cols": cols,
		"rows": rows,
	}


## True when a square unit of clearance_tiles x clearance_tiles (data/battle_rules.json generation)
## can cross the whole map from the left edge to the right edge, moving one tile at a time. The
## walk is reversible, so it can cross from right to left too. A 1 x 1 clearance is the plain path.
static func lane_exists(blocked: Dictionary, rules: Dictionary) -> bool:
	var cols: int = int(rules["grid"]["cols"])
	var rows: int = int(rules["grid"]["rows"])
	var n: int = int(rules["generation"].get("clearance_tiles", 1))
	if n > cols or n > rows:
		return false
	var seen: Dictionary = {}
	var queue: Array = []
	for y in range(rows - n + 1):
		var a: Vector2i = Vector2i(0, y)
		if _box_free(blocked, a, n):
			seen[a] = true
			queue.append(a)
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur.x == cols - n:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + d
			if nxt.x < 0 or nxt.y < 0 or nxt.x > cols - n or nxt.y > rows - n:
				continue
			if seen.has(nxt) or not _box_free(blocked, nxt, n):
				continue
			seen[nxt] = true
			queue.append(nxt)
	return false


static func _box_free(blocked: Dictionary, anchor: Vector2i, n: int) -> bool:
	for i in range(n):
		for j in range(n):
			if blocked.has(anchor + Vector2i(i, j)):
				return false
	return true


## True when a walkable 4-way path joins the player start zone and the enemy start zone.
static func path_exists(blocked: Dictionary, rules: Dictionary) -> bool:
	var cols: int = int(rules["grid"]["cols"])
	var rows: int = int(rules["grid"]["rows"])
	var ps: Dictionary = rules["zones"]["player_start"]
	var es: Dictionary = rules["zones"]["enemy_start"]
	var seen: Dictionary = {}
	var queue: Array = []
	for c in range(int(ps["col_min"]), int(ps["col_max"]) + 1):
		for r in range(rows):
			var cell: Vector2i = Vector2i(c, r)
			if not blocked.has(cell):
				seen[cell] = true
				queue.append(cell)
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur.x >= int(es["col_min"]) and cur.x <= int(es["col_max"]):
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + d
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= cols or nxt.y >= rows:
				continue
			if blocked.has(nxt) or seen.has(nxt):
				continue
			seen[nxt] = true
			queue.append(nxt)
	return false


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func _weighted_pick(defs: Array, rng: RandomNumberGenerator) -> String:
	if defs.is_empty():
		return "rock"
	var total: float = 0.0
	for d in defs:
		total += float(d.get("weight", 1))
	var roll: float = rng.randf() * total
	for d in defs:
		roll -= float(d.get("weight", 1))
		if roll <= 0.0:
			return str(d["id"])
	return str(defs[defs.size() - 1]["id"])
