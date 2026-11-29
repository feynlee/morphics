extends Node2D
## The M1 battle scene: one 12 x 6 map, the player (human, can morph) against one enemy.
## All numbers come from data/ (battle_rules.json, morph_rules.json, presets, forms, skills,
## prototype/m1_battle.json). This script builds the map, runs the loop and reads input.

var tile_px: int = 64
var cols: int = 12
var rows: int = 6
var origin: Vector2 = Vector2(0, 80)    # top left of the map on screen

var over: bool = false
var result: String = ""
var seed_value: int = 0

var player: Fighter = null
var enemies: Array = []
var fighters: Array = []
var obstacles: Array = []               # {cell, kind}
var interactables: Array = []           # {cell, kind, pos, uses, def}

var world: Node2D
var fx: FxLayer
var hud: Control

var _blocked: Dictionary = {}           # Vector2i -> true (obstacles and solid interactables)
var _astar: AStarGrid2D
var _msg_cd: float = 0.0


func _ready() -> void:
	var grid: Dictionary = Data.rules["grid"]
	cols = int(grid["cols"])
	rows = int(grid["rows"])
	tile_px = int(grid["tile_px"])
	var view: Vector2 = get_viewport_rect().size
	origin = Vector2(floorf((view.x - cols * tile_px) / 2.0), 80.0)

	world = Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	world.position = origin
	add_child(world)

	fx = FxLayer.new()
	fx.name = "Fx"
	fx.position = origin
	add_child(fx)

	# The HUD bars sit behind the world, so a tall sprite in the top row is not cut off.
	# The result banner sits above everything.
	_add_hud("HudLayer", -1, false)
	_add_hud("BannerLayer", 10, true)

	var seed_arg: int = -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_arg = int(a.substr(7))
	new_battle(seed_arg if seed_arg >= 0 else int(randi() % 1000000))


# ------------------------------------------------------------------ setup

func _add_hud(layer_name: String, layer_index: int, banner: bool) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = layer_name
	layer.layer = layer_index
	add_child(layer)
	var control: Control = Control.new()
	control.set_script(load("res://scripts/hud.gd"))
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.set("battle", self)
	control.set("banner_only", banner)
	layer.add_child(control)
	if not banner:
		hud = control


func new_battle(new_seed: int) -> void:
	seed_value = new_seed
	over = false
	result = ""
	for f in fighters:
		if is_instance_valid(f):
			f.queue_free()
	fighters.clear()
	enemies.clear()
	fx.clear()
	_msg_cd = 0.0

	var gen: Dictionary = MapGen.generate(Data.rules, Data.proto, seed_value)
	obstacles = gen["obstacles"]
	interactables.clear()
	_blocked.clear()
	for o in obstacles:
		_blocked[o["cell"]] = true
	var idefs: Dictionary = Data.proto["interactables"]
	for i in gen["interactables"]:
		var def: Dictionary = idefs.get(i["kind"], {})
		var item: Dictionary = {
			"cell": i["cell"], "kind": i["kind"], "pos": cell_center(i["cell"]),
			"uses": int(def.get("uses", 1)), "def": def,
		}
		interactables.append(item)
		if bool(def.get("blocks_movement", false)):
			_blocked[item["cell"]] = true
	_build_astar()

	# Player
	var pdata: Dictionary = Data.proto["player"]
	player = Fighter.new()
	world.add_child(player)
	player.setup(self, "player", str(pdata["start_form"]), float(pdata["health"]), float(pdata["spirit"]), float(pdata["spirit_regen_per_s"]))
	player.position = cell_center(gen["player_spawn"])
	player.facing = Vector2.RIGHT
	player.runner = PresetRunner.new(player, str(pdata["start_preset"]))
	player.is_auto = false
	fighters.append(player)

	# Enemies
	var edefs: Array = Data.proto["enemies"]
	var spawns: Array = gen["enemy_spawns"]
	for i in range(mini(edefs.size(), spawns.size())):
		var e: Fighter = Fighter.new()
		world.add_child(e)
		var ed: Dictionary = edefs[i]
		e.setup(self, "enemy", str(ed["form"]), float(ed["health"]), float(ed["spirit"]), float(ed.get("spirit_regen_per_s", 0)))
		e.position = cell_center(spawns[i])
		e.facing = Vector2.LEFT
		e.runner = PresetRunner.new(e, str(ed["preset"]))
		e.is_auto = true
		enemies.append(e)
		fighters.append(e)


func _build_astar() -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, cols, rows)
	_astar.cell_size = Vector2(tile_px, tile_px)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	for c in _blocked.keys():
		_astar.set_point_solid(c, true)


# ------------------------------------------------------------------ map helpers

func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * float(tile_px)


func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(floori(p.x / tile_px), 0, cols - 1), clampi(floori(p.y / tile_px), 0, rows - 1))


func can_stand(f: Fighter, p: Vector2) -> bool:
	var r: float = f.radius_px
	if p.x - r < 0.0 or p.y - r < 0.0 or p.x + r > cols * tile_px or p.y + r > rows * tile_px:
		return false
	var c0: Vector2i = Vector2i(floori((p.x - r) / tile_px), floori((p.y - r) / tile_px))
	var c1: Vector2i = Vector2i(floori((p.x + r) / tile_px), floori((p.y + r) / tile_px))
	for cx in range(c0.x, c1.x + 1):
		for cy in range(c0.y, c1.y + 1):
			if _blocked.has(Vector2i(cx, cy)):
				return false
	for o in fighters:
		if o == f or o.dead:
			continue
		var d_new: float = p.distance_to(o.position)
		if d_new < r + o.radius_px and d_new < f.position.distance_to(o.position):
			return false
	return true


## Direction (unit vector) for the first step of a walkable path from "from" to "to".
func path_dir(from: Vector2, to: Vector2) -> Vector2:
	var a: Vector2i = world_to_cell(from)
	var b: Vector2i = world_to_cell(to)
	var straight: Vector2 = (to - from).normalized()
	if a == b:
		return straight
	if _astar.is_point_solid(b):
		var best: Vector2i = b
		var best_d: float = INF
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = b + d
			if n.x < 0 or n.y < 0 or n.x >= cols or n.y >= rows or _astar.is_point_solid(n):
				continue
			var dist: float = Vector2(n - a).length()
			if dist < best_d:
				best_d = dist
				best = n
		if best == b:
			return straight
		b = best
		if a == b:
			return straight
	if _astar.is_point_solid(a):
		return straight
	var path: Array = _astar.get_id_path(a, b)
	if path.size() < 2:
		return straight
	var wp: Vector2 = cell_center(path[1])
	return (wp - from).normalized()


# ------------------------------------------------------------------ targets (data/battle_targets.json)

func alive_enemies_of(f: Fighter) -> Array:
	var out: Array = []
	for o in fighters:
		if o.side != f.side and not o.dead:
			out.append(o)
	return out


func alive_allies_of(f: Fighter) -> Array:
	var out: Array = []
	for o in fighters:
		if o.side == f.side and not o.dead:
			out.append(o)
	return out


func _fighter_target(t: Fighter) -> Dictionary:
	return {"pos": t.position, "fighter": t}


## Pick a target for a preset rule. Returns {} when there is none.
## Result keys: pos (always), fighter (when the target is a fighter), interactable (a dict).
func resolve_target(f: Fighter, id: String, range_px: float) -> Dictionary:
	var tdef: Dictionary = Data.targets.get(id, {})
	if tdef.is_empty():
		push_warning("Battle: unknown target '%s'" % id)
		return {}
	var kind: String = str(tdef.get("side", ""))
	match kind:
		"self":
			return _fighter_target(f)
		"ally", "enemy":
			var base: String = id
			var need_range: bool = id.ends_with("_in_range")
			if need_range:
				base = id.trim_suffix("_in_range")
			var pool: Array = alive_allies_of(f) if kind == "ally" else alive_enemies_of(f)
			var cands: Array = []
			for o in pool:
				if base == "nearest_ally" and o == f:
					continue
				if need_range and f.position.distance_to(o.position) > range_px:
					continue
				cands.append(o)
			if cands.is_empty():
				return {}
			var best: Fighter = cands[0]
			for o in cands:
				if _better(f, o, best, base):
					best = o
			return _fighter_target(best)
		"interactable":
			var best_it: Dictionary = {}
			var best_d: float = INF
			for it in interactables:
				if int(it["uses"]) <= 0:
					continue
				var d: float = f.position.distance_to(it["pos"])
				if d < best_d:
					best_d = d
					best_it = it
			if best_it.is_empty():
				return {}
			return {"pos": best_it["pos"], "interactable": best_it}
		"obstacle":
			var best_o: Dictionary = {}
			var best_od: float = INF
			for o in obstacles:
				var d2: float = f.position.distance_to(cell_center(o["cell"]))
				if d2 < best_od:
					best_od = d2
					best_o = o
			if best_o.is_empty():
				return {}
			return {"pos": cell_center(best_o["cell"])}
		"position":
			var zone_name: String = "player_start" if f.side == "player" else "enemy_start"
			var z: Dictionary = Data.rules["zones"][zone_name]
			var cx: float = (float(z["col_min"]) + float(z["col_max"]) + 1.0) / 2.0
			return {"pos": Vector2(cx * tile_px, rows * tile_px / 2.0)}
	return {}


## True when candidate "o" beats "best" for the target rule "base".
func _better(f: Fighter, o: Fighter, best: Fighter, base: String) -> bool:
	if base.begins_with("nearest_"):
		return f.position.distance_to(o.position) < f.position.distance_to(best.position)
	if base.begins_with("farthest_"):
		return f.position.distance_to(o.position) > f.position.distance_to(best.position)
	if base.begins_with("lowest_hp_"):
		return o.hp < best.hp
	if base.begins_with("highest_hp_"):
		return o.hp > best.hp
	if base.begins_with("strongest_"):
		# Power is not designed yet. Use the largest health pool as a stand-in.
		return o.max_hp > best.max_hp
	return false


# ------------------------------------------------------------------ interactables (data/prototype/m1_battle.json)

## Use an item (trigger "use"). Returns false when it cannot be used now.
func use_interactable(user: Fighter, it: Dictionary) -> bool:
	if it.is_empty() or int(it["uses"]) <= 0:
		return false
	var def: Dictionary = it["def"]
	if str(def.get("trigger", "use")) != "use":
		return false
	if user.position.distance_to(it["pos"]) > float(Data.proto["use_range_tiles"]) * tile_px:
		return false
	_fire_interactable(it, user)
	return true


func _fire_interactable(it: Dictionary, user: Fighter) -> void:
	var def: Dictionary = it["def"]
	var eff: Dictionary = def.get("effect", {})
	var amount: float = float(eff.get("amount", 0))
	match str(eff.get("kind", "")):
		"damage_area":
			var radius: float = float(eff.get("radius_tiles", 1.0)) * tile_px
			add_ring(it["pos"], 0.5, radius, Color(1.0, 0.6, 0.2))
			for o in fighters.duplicate():
				if not o.dead and o.position.distance_to(it["pos"]) <= radius:
					o.take_damage(amount, user)
		"heal":
			user.heal(amount)
			add_ring(it["pos"], 0.5, 40.0, Color(0.4, 0.9, 1.0))
		"damage":
			user.take_damage(amount, user)
			add_ring(it["pos"], 0.4, 36.0, Color(0.8, 0.4, 1.0))
		_:
			push_warning("Battle: interactable effect '%s' is not handled" % str(eff.get("kind", "")))
	it["uses"] = int(it["uses"]) - 1
	if int(it["uses"]) <= 0 and bool(def.get("blocks_movement", false)):
		_blocked.erase(it["cell"])
		_astar.set_point_solid(it["cell"], false)


func _process_steps() -> void:
	for it in interactables:
		if int(it["uses"]) <= 0 or str(it["def"].get("trigger", "")) != "step":
			continue
		for o in fighters:
			if not o.dead and world_to_cell(o.position) == it["cell"]:
				_fire_interactable(it, o)
				break


# ------------------------------------------------------------------ effects

func add_ring(pos: Vector2, dur: float, radius: float, color: Color) -> void:
	fx.add_ring(pos, dur, radius, color)


func float_text(pos: Vector2, text: String, color: Color) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.position = pos - Vector2(14, 14)
	fx.add_child(label)
	var tw: Tween = label.create_tween().set_parallel(true)
	tw.tween_property(label, "position:y", label.position.y - 26.0, 0.8)
	tw.tween_property(label, "modulate:a", 0.0, 0.8)
	tw.chain().tween_callback(label.queue_free)


# ------------------------------------------------------------------ loop and input

func _physics_process(delta: float) -> void:
	_msg_cd = maxf(0.0, _msg_cd - delta)
	if over or player == null:
		return
	if player.is_auto:
		player.runner.tick(delta)
	else:
		_manual_input()
	for e in enemies:
		e.runner.tick(delta)
	_process_steps()
	_check_end()


func _process(_delta: float) -> void:
	queue_redraw()


func _manual_input() -> void:
	var v: Vector2 = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y += 1.0
	player.move_input = v
	if Input.is_physical_key_pressed(KEY_J) or Input.is_physical_key_pressed(KEY_SPACE):
		_manual_skill("basic_attack")
	if Input.is_physical_key_pressed(KEY_K):
		_manual_skill("skill_1")
	if Input.is_physical_key_pressed(KEY_L):
		_manual_skill("skill_2")
	if Input.is_physical_key_pressed(KEY_I):
		_manual_skill("ultimate")


func _manual_skill(slot: String) -> void:
	var tgt: Dictionary = resolve_target(player, "nearest_enemy", 0.0)
	var target: Fighter = tgt.get("fighter") as Fighter
	# Only attacks aim at the nearest enemy. A dash goes the way the player is facing.
	if player.slots.has(slot) and str(player.slots[slot].get("type", "")) != "attack":
		target = null
	if player.use_skill(slot, target):
		return
	if _msg_cd > 0.0 or not player.slots.has(slot) or not player.slot_ready(slot) or player.attack_t > 0.0:
		return
	var skill: Dictionary = player.slots[slot]
	if str(skill.get("type", "")) == "attack":
		_msg_cd = 0.6
		float_text(player.position + Vector2(0, -60), str(Data.proto["combat"]["out_of_range_text"]), Color(0.9, 0.9, 0.9))


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_R:
		new_battle(int(randi() % 1000000))
		return
	if over or player == null:
		return
	match key.physical_keycode:
		KEY_Q:
			_morph_step(1)
		KEY_F:
			_morph_step(-1)
		KEY_E:
			var tgt: Dictionary = resolve_target(player, "nearest_interactable", 0.0)
			if not use_interactable(player, tgt.get("interactable", {})):
				float_text(player.position + Vector2(0, -60), "Nothing to use here", Color(0.9, 0.9, 0.9))
		KEY_1:
			_set_preset(0)
		KEY_2:
			_set_preset(1)
		KEY_T:
			player.is_auto = not player.is_auto
			player.move_input = Vector2.ZERO
			player.runner.reset()


func _set_preset(i: int) -> void:
	var list: Array = Data.proto["player"]["presets"]
	if i < list.size() and player.preset_id != list[i]:
		player.runner.set_preset(str(list[i]))


func _morph_step(dir: int) -> void:
	var owned: Array = Data.proto["player"]["owned_forms"]
	var i: int = owned.find(player.form_id)
	var next_id: String = str(owned[posmod(i + dir, owned.size())])
	if not player.try_morph(next_id):
		if player.morph_cd > 0.0:
			float_text(player.position + Vector2(0, -60), "Morph in %.1fs" % player.morph_cd, Color(0.9, 0.9, 0.9))


func _check_end() -> void:
	if player.dead:
		over = true
		result = "DEFEAT"
	elif alive_enemies_of(player).is_empty():
		over = true
		result = "VICTORY"
	if over:
		player.move_input = Vector2.ZERO
		for e in enemies:
			e.move_input = Vector2.ZERO


# ------------------------------------------------------------------ drawing (terrain only)

func _draw() -> void:
	draw_set_transform(origin, 0.0, Vector2.ONE)
	var t: float = float(tile_px)
	var zones: Dictionary = Data.rules["zones"]
	for c in range(cols):
		for r in range(rows):
			var shade: bool = (c + r) % 2 == 0
			var col: Color = Color(0.30, 0.42, 0.29) if shade else Color(0.27, 0.38, 0.26)
			draw_rect(Rect2(c * t, r * t, t, t), col)
	var ps: Dictionary = zones["player_start"]
	var es: Dictionary = zones["enemy_start"]
	draw_rect(Rect2(float(ps["col_min"]) * t, 0, (float(ps["col_max"]) - float(ps["col_min"]) + 1.0) * t, rows * t), Color(0.3, 0.5, 1.0, 0.13))
	draw_rect(Rect2(float(es["col_min"]) * t, 0, (float(es["col_max"]) - float(es["col_min"]) + 1.0) * t, rows * t), Color(1.0, 0.3, 0.3, 0.13))
	for c in range(cols + 1):
		draw_line(Vector2(c * t, 0), Vector2(c * t, rows * t), Color(0, 0, 0, 0.18), 1.0)
	for r in range(rows + 1):
		draw_line(Vector2(0, r * t), Vector2(cols * t, r * t), Color(0, 0, 0, 0.18), 1.0)

	var odefs: Dictionary = {}
	for d in Data.proto["obstacles"]:
		odefs[d["id"]] = d
	for o in obstacles:
		_draw_obstacle(cell_center(o["cell"]), str(o["kind"]), Color.html(str(odefs.get(o["kind"], {}).get("color", "#777777"))))
	for it in interactables:
		_draw_interactable(it)
	draw_rect(Rect2(0, 0, cols * t, rows * t), Color(0, 0, 0, 0.6), false, 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_obstacle(p: Vector2, kind: String, col: Color) -> void:
	var dark: Color = col.darkened(0.35)
	match kind:
		"rock":
			draw_circle(p, 25.0, dark)
			draw_circle(p + Vector2(-2, -3), 22.0, col)
			draw_circle(p + Vector2(-8, -9), 7.0, col.lightened(0.25))
		"log":
			draw_rect(Rect2(p + Vector2(-28, -11), Vector2(56, 22)), dark)
			draw_rect(Rect2(p + Vector2(-26, -11), Vector2(52, 18)), col)
			draw_circle(p + Vector2(26, 0), 9.0, col.lightened(0.2))
		_:
			draw_rect(Rect2(p + Vector2(-29, -29), Vector2(58, 58)), dark)
			draw_rect(Rect2(p + Vector2(-26, -29), Vector2(52, 52)), col)
			draw_rect(Rect2(p + Vector2(-26, -29), Vector2(52, 52)), dark, false, 2.0)


func _draw_interactable(it: Dictionary) -> void:
	var p: Vector2 = it["pos"]
	var def: Dictionary = it["def"]
	var col: Color = Color.html(str(def.get("color", "#ffffff")))
	var spent: bool = int(it["uses"]) <= 0
	match str(it["kind"]):
		"explosive_barrel":
			if spent:
				draw_circle(p, 18.0, Color(0.1, 0.08, 0.08, 0.7))
			else:
				draw_rect(Rect2(p + Vector2(-16, -20), Vector2(32, 40)), col.darkened(0.3))
				draw_rect(Rect2(p + Vector2(-14, -20), Vector2(28, 36)), col)
				draw_rect(Rect2(p + Vector2(-16, -8), Vector2(32, 5)), Color(0.15, 0.1, 0.1))
				draw_rect(Rect2(p + Vector2(-16, 6), Vector2(32, 5)), Color(0.15, 0.1, 0.1))
		"healing_spring":
			draw_circle(p, 24.0, col.darkened(0.5))
			draw_circle(p, 20.0 if not spent else 12.0, col if not spent else col.darkened(0.4))
			draw_arc(p, 12.0, 0.0, TAU, 20, Color(1, 1, 1, 0.6), 1.5)
		"pit_trap":
			draw_circle(p, 22.0, Color(0.5, 0.4, 0.3) if not spent else col)
			draw_circle(p, 17.0, col)
		_:
			draw_circle(p, 18.0, col)
	if not spent and player != null and not player.dead and str(def.get("trigger", "")) == "use":
		if player.position.distance_to(p) <= float(Data.proto["use_range_tiles"]) * tile_px:
			draw_string(ThemeDB.fallback_font, p + Vector2(-4, -26), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 0.5))
