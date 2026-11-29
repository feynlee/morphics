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
var occupancy: GridOccupancy = GridOccupancy.new()   # one tile, one unit
var debug_grid: bool = false
var phase: String = "prebattle"           # prebattle, editor or fight
var prebattle: PreBattleUI
var editor: PresetEditor
var round_no: int = 0                    # rounds started in this fight (a round: every living fighter acts once)
var active: Fighter = null               # the fighter whose turn it is
var pending_preset: Dictionary = {}      # the player's preset change, applied at the player's next turn
var _run_id: int = 0                     # changes on a new battle, so an old fight loop stops
var _mid_fight_editor: bool = false
var auto_run: bool = true                # false: tests start no fight loop and call take_turn by hand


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

	prebattle = PreBattleUI.new()
	prebattle.name = "PreBattle"
	prebattle.start_pressed.connect(start_fight)
	prebattle.modify_pressed.connect(open_editor)
	add_child(prebattle)
	editor = PresetEditor.new()
	editor.name = "PresetEditor"
	editor.applied.connect(_on_editor_applied)
	editor.cancelled.connect(_on_editor_cancelled)
	add_child(editor)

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
			# An old fight loop may still be inside a step of this fighter. Mark it dead so that
			# loop stops, and free the node a little later.
			f.dead = true
			f.visible = false
			get_tree().create_timer(2.0).timeout.connect(f.queue_free)
	fighters.clear()
	enemies.clear()
	fx.clear()
	occupancy.clear()
	_run_id += 1
	round_no = 0
	active = null
	pending_preset = {}
	_mid_fight_editor = false
	debug_grid = bool(Data.proto.get("debug", {}).get("grid_overlay_default", false))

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

	# Player
	var pdata: Dictionary = Data.proto["player"]
	player = Fighter.new()
	world.add_child(player)
	player.setup(self, "player", str(pdata["start_form"]), float(pdata["health"]), float(pdata["spirit"]), float(pdata["spirit_regen_per_round"]))
	_place_at_spawn(player, gen["player_spawn"], "player_start")
	player.facing = Vector2.RIGHT
	player.runner = PresetRunner.new(player, str(pdata["start_preset"]))
	# A preset saved in the builder is used for the next battle.
	var saved: Dictionary = PlayerPresets.load_for(str(pdata["start_form"]))
	if not saved.is_empty():
		player.runner.preset = saved
		player.preset_id = str(saved.get("id", ""))
		player.runner.reset()
	fighters.append(player)

	# Enemies
	var edefs: Array = Data.proto["enemies"]
	var spawns: Array = gen["enemy_spawns"]
	for i in range(mini(edefs.size(), spawns.size())):
		var e: Fighter = Fighter.new()
		world.add_child(e)
		var ed: Dictionary = edefs[i]
		e.setup(self, "enemy", str(ed["form"]), float(ed["health"]), float(ed["spirit"]), float(ed.get("spirit_regen_per_round", 0)))
		_place_at_spawn(e, spawns[i], "enemy_start")
		e.facing = Vector2.LEFT
		e.runner = PresetRunner.new(e, str(ed["preset"]))
		enemies.append(e)
		fighters.append(e)

	editor.close()
	if bool(Data.proto.get("prebattle", {}).get("enabled", true)):
		phase = "prebattle"
		prebattle.show_info(_prebattle_text())
	else:
		phase = "prebattle"
		prebattle.visible = false
		start_fight.call_deferred()


## Put a unit on the map. The whole footprint must fit inside the start zone columns
## (as far as the zone is wide enough) and inside the grid.
func _place_at_spawn(f: Fighter, spawn: Vector2i, zone_name: String) -> void:
	var z: Dictionary = Data.rules["zones"][zone_name]
	var ax: int = clampi(spawn.x, int(z["col_min"]), maxi(int(z["col_min"]), int(z["col_max"]) - (f.size.x - 1)))
	var ay: int = clampi(spawn.y, 0, maxi(0, rows - f.size.y))
	if not f.place(Vector2i(ax, ay)):
		push_warning("Battle: no free tiles for %s at start" % f.form_id)


# ------------------------------------------------------------------ initiative (data/initiative.json)

## Fighters in turn order: highest initiative first. Ties: the player side, then spawn order.
## Initiative values are not assigned yet (null in the form data), so for now every form is
## equal and the tie-break decides. The order is read again at the start of every round.
func turn_order() -> Array:
	var list: Array = fighters.duplicate()
	list.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		var ia: int = Data.initiative_of(a.form_id)
		var ib: int = Data.initiative_of(b.form_id)
		if ia != ib:
			return ia > ib
		if a.side != b.side:
			return a.side == "player"
		return fighters.find(a) < fighters.find(b))
	return list


func turn_order_text() -> String:
	var parts: Array = []
	for f in turn_order():
		if f.dead:
			continue
		var v: String = str(Data.initiative_of(f.form_id)) if Data.initiative_assigned(f.form_id) else "?"
		parts.append("%s (%s)" % [str(f.form.get("name", "")), v])
	return " > ".join(parts)


# ------------------------------------------------------------------ pre-battle window and preset builder

func _prebattle_text() -> String:
	var e: Fighter = enemies[0] if not enemies.is_empty() else null
	var text: String = "Seed %d\nYou: %s, preset %s" % [seed_value, str(player.form.get("name", "")), str(player.runner.preset.get("name", ""))]
	if e != null:
		text += "\nEnemy: %s, preset %s" % [str(e.form.get("name", "")), str(e.runner.preset.get("name", ""))]
	return text


## Start: begin the fight (after the short countdown from data).
func start_fight() -> void:
	if phase == "fight":
		return
	phase = "fight"
	prebattle.visible = false
	editor.close()
	if auto_run:
		_fight_loop(_run_id)


## Modify: open the preset builder for the player's form.
func open_editor() -> void:
	if phase != "prebattle":
		return
	phase = "editor"
	prebattle.visible = false
	editor.open(player.runner.preset, player.form_id)


func _on_editor_applied(preset: Dictionary) -> void:
	if _mid_fight_editor or phase == "fight":
		_mid_fight_editor = false
		pending_preset = preset
		editor.close()
		return
	player.runner.preset = preset
	player.preset_id = str(preset.get("id", ""))
	player.runner.reset()
	phase = "prebattle"
	prebattle.show_info(_prebattle_text())


func _on_editor_cancelled() -> void:
	if _mid_fight_editor or phase == "fight":
		_mid_fight_editor = false
		editor.close()
		return
	phase = "prebattle"
	prebattle.show_info(_prebattle_text())


# ------------------------------------------------------------------ map helpers

func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * float(tile_px)


func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(floori(p.x / tile_px), 0, cols - 1), clampi(floori(p.y / tile_px), 0, rows - 1))


## Tiles covered by a footprint of "size" tiles with its top left tile at "anchor".
func tiles_of(anchor: Vector2i, size: Vector2i) -> Array:
	var out: Array = []
	for dx in range(size.x):
		for dy in range(size.y):
			out.append(anchor + Vector2i(dx, dy))
	return out


## Where the feet of a unit stand: middle of the footprint across, middle of the bottom row.
func foot_pos(anchor: Vector2i, size: Vector2i) -> Vector2:
	return Vector2((float(anchor.x) + size.x / 2.0) * tile_px, (float(anchor.y) + size.y - 0.5) * tile_px)


func tile_walkable(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows and not _blocked.has(c)


## True when every tile of the footprint is on the map, has no obstacle, and (unless
## ignore_units) is free or already held by this unit.
func can_place(f: Fighter, anchor: Vector2i, size: Vector2i, ignore_units: bool = false) -> bool:
	var id: int = f.get_instance_id()
	for t in tiles_of(anchor, size):
		if not tile_walkable(t):
			return false
		if not ignore_units and not occupancy.is_free(t, id):
			return false
	return true


## Top left tile for a new footprint that keeps the unit's feet tile (bottom left tile).
## Returns (-1, -1) when it does not fit. Used by morph.
func find_anchor(f: Fighter, new_size: Vector2i) -> Vector2i:
	var feet: Vector2i = Vector2i(f.cell.x, f.cell.y + f.size.y - 1)
	for j in range(new_size.y - 1, -1, -1):
		for i in range(new_size.x):
			var a: Vector2i = feet - Vector2i(i, j)
			if can_place(f, a, new_size):
				return a
	return Vector2i(-1, -1)


## Distance in px between the nearest tile centers of two units (adjacent tiles = 1 tile).
func unit_dist(a: Fighter, b: Fighter) -> float:
	var best: float = INF
	for ta in a.held_tiles():
		for tb in b.held_tiles():
			best = minf(best, cell_center(ta).distance_to(cell_center(tb)))
	return best


## Distance in px from a unit to a target dict (a fighter, or a point).
func target_dist(f: Fighter, tgt: Dictionary) -> float:
	var other: Fighter = tgt.get("fighter") as Fighter
	if other != null:
		return unit_dist(f, other)
	return _dist_tiles_to_point(f.held_tiles(), tgt["pos"])


func _dist_tiles_to_point(tiles: Array, p: Vector2) -> float:
	var best: float = INF
	for t in tiles:
		best = minf(best, cell_center(t).distance_to(p))
	return best


const _DIRS: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## First step (a tile direction) of the shortest path that brings the unit's footprint
## within "arrive_px" of the target. Plans around other units first, then ignores them.
## Returns (0, 0) when already there or no path exists.
func plan_step(f: Fighter, tgt: Dictionary, arrive_px: float) -> Vector2i:
	var start: Vector2i = f.cell
	if _anchor_reaches(f, start, tgt, arrive_px):
		return Vector2i.ZERO
	for ignore_units in [false, true]:
		var first: Dictionary = {start: Vector2i.ZERO}
		var queue: Array = [start]
		var head: int = 0
		while head < queue.size():
			var cur: Vector2i = queue[head]
			head += 1
			for d in _DIRS:
				var nxt: Vector2i = cur + d
				if first.has(nxt) or not can_place(f, nxt, f.size, ignore_units):
					continue
				first[nxt] = d if cur == start else first[cur]
				if _anchor_reaches(f, nxt, tgt, arrive_px):
					return first[nxt]
				queue.append(nxt)
	return Vector2i.ZERO


func _anchor_reaches(f: Fighter, anchor: Vector2i, tgt: Dictionary, arrive_px: float) -> bool:
	var other: Fighter = tgt.get("fighter") as Fighter
	var mine: Array = tiles_of(anchor, f.size)
	if other != null:
		var best: float = INF
		for ta in mine:
			for tb in other.held_tiles():
				best = minf(best, cell_center(ta).distance_to(cell_center(tb)))
		return best <= arrive_px
	return _dist_tiles_to_point(mine, tgt["pos"]) <= arrive_px


## One step that moves the footprint farther from the target. (0, 0) when none helps.
func step_away(f: Fighter, tgt: Dictionary) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var best_d: float = target_dist(f, tgt) + 1.0
	for d in _DIRS:
		var a: Vector2i = f.cell + d
		if not can_place(f, a, f.size):
			continue
		var dist: float = _dist_anchor_to_target(f, a, tgt)
		if dist > best_d:
			best_d = dist
			best = d
	return best


func _dist_anchor_to_target(f: Fighter, anchor: Vector2i, tgt: Dictionary) -> float:
	var other: Fighter = tgt.get("fighter") as Fighter
	var mine: Array = tiles_of(anchor, f.size)
	if other == null:
		return _dist_tiles_to_point(mine, tgt["pos"])
	var best: float = INF
	for ta in mine:
		for tb in other.held_tiles():
			best = minf(best, cell_center(ta).distance_to(cell_center(tb)))
	return best


## Called by a unit when a step ends. Step items (pit trap) fire on any covered tile.
func on_unit_arrived(f: Fighter) -> void:
	var covered: Array = f.held_tiles()
	for it in interactables:
		if int(it["uses"]) <= 0 or str(it["def"].get("trigger", "")) != "step":
			continue
		if covered.has(it["cell"]):
			_fire_interactable(it, f)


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
				if need_range and unit_dist(f, o) > range_px:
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
				var d: float = _dist_tiles_to_point(f.held_tiles(), it["pos"])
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
				var d2: float = _dist_tiles_to_point(f.held_tiles(), cell_center(o["cell"]))
				if d2 < best_od:
					best_od = d2
					best_o = o
			if best_o.is_empty():
				return {}
			return {"pos": cell_center(best_o["cell"])}
		"position":
			var zone_name: String = "player_start" if f.side == "player" else "enemy_start"
			var z: Dictionary = Data.rules["zones"][zone_name]
			return {"pos": cell_center(Vector2i(int(z["col_min"]), rows / 2))}
	return {}


## True when candidate "o" beats "best" for the target rule "base".
func _better(f: Fighter, o: Fighter, best: Fighter, base: String) -> bool:
	if base.begins_with("nearest_"):
		return unit_dist(f, o) < unit_dist(f, best)
	if base.begins_with("farthest_"):
		return unit_dist(f, o) > unit_dist(f, best)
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
	if _dist_tiles_to_point(user.held_tiles(), it["pos"]) > float(Data.proto["use_range_tiles"]) * tile_px:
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
				if not o.dead and _dist_tiles_to_point(o.held_tiles(), it["pos"]) <= radius:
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

## Walk one tile and wait for the step animation. Returns false when the step cannot start.
## The tile is reserved at once, so no other unit can take it during the animation.
func step_unit(f: Fighter, dir: Vector2i, anim_s: float = -1.0) -> bool:
	if not f.try_start_step(dir, anim_s):
		return false
	while is_instance_valid(f) and f.stepping and not f.dead:
		await get_tree().physics_frame
	return true


## Display pause only. It never changes a result.
func _pause(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
	else:
		await get_tree().physics_frame      # never loop without yielding a frame


## The fight: rounds of turns in initiative order (data/battle_rules.json turn_model). It plays by
## itself. It never waits for the player.
func _fight_loop(id: int) -> void:
	var tm: Dictionary = Data.proto["turn_model"]
	while not over and id == _run_id:
		round_no += 1
		for f in turn_order():
			if over or id != _run_id:
				return
			if f.dead:
				continue
			await take_turn(f)
			if id != _run_id:
				return
			_check_end()
			if over:
				return
			await _pause(float(tm["turn_gap_s"]))
		if id != _run_id:
			return
		for f in fighters:
			f.advance_round()
		await _pause(float(tm["round_gap_s"]))
	active = null


## One turn of one fighter. The player's queued preset and morph changes apply first.
func take_turn(f: Fighter) -> void:
	active = f
	f.acting = true
	f.guard_t = 0.0        # a guard lasts until the fighter's next turn
	if f == player:
		apply_pending()
	await f.runner.take_turn()
	f.acting = false


## Apply the player's queued preset change at the start of the player's turn.
func apply_pending() -> void:
	if not pending_preset.is_empty():
		player.runner.preset = pending_preset
		player.preset_id = str(pending_preset.get("id", ""))
		player.runner.reset()
		pending_preset = {}


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if phase == "editor" or _mid_fight_editor:
		return        # the builder handles its own input
	if phase == "prebattle" and key.physical_keycode != KEY_R and key.physical_keycode != KEY_G:
		if key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER:
			start_fight()
		elif key.physical_keycode == KEY_M:
			open_editor()
		return
	if key.physical_keycode == KEY_R:
		new_battle(int(randi() % 1000000))
		return
	if key.physical_keycode == KEY_G:
		debug_grid = not debug_grid
		return
	if over or player == null:
		return
	match key.physical_keycode:
		KEY_Q:
			_morph_step(1)
		KEY_F:
			_morph_step(-1)
		KEY_M:
			if not _mid_fight_editor:
				_mid_fight_editor = true
				editor.open(player.runner.preset, player.form_id)
		KEY_1:
			_queue_preset(0)
		KEY_2:
			_queue_preset(1)
		KEY_3:
			_queue_preset(2)
		KEY_4:
			_queue_preset(3)


## Queue a ready made preset. It starts at the player's next turn.
func _queue_preset(i: int) -> void:
	var list: Array = Data.proto["player"]["presets"]
	if i < list.size() and player.preset_id != list[i]:
		pending_preset = Data.preset(str(list[i])).duplicate(true)


## Morph to the next owned form at once (data/morph_rules.json). A morph is an instant. It does not
## use the turn and the player may do it at any time. Only one morph is allowed per round.
func _morph_step(dir: int) -> void:
	var owned: Array = Data.proto["player"]["owned_forms"]
	var i: int = owned.find(player.form_id)
	var next_id: String = str(owned[posmod(i + dir, owned.size())])
	if not player.morph_ready():
		float_text(player.position + Vector2(0, -60), "Already morphed this round", Color(0.9, 0.9, 0.9))
		return
	player.try_morph(next_id)


func _check_end() -> void:
	if player.dead:
		over = true
		result = "DEFEAT"
	elif alive_enemies_of(player).is_empty():
		over = true
		result = "VICTORY"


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
		draw_line(Vector2(c * t, 0), Vector2(c * t, rows * t), Color(0, 0, 0, 0.35), 1.0)
	for r in range(rows + 1):
		draw_line(Vector2(0, r * t), Vector2(cols * t, r * t), Color(0, 0, 0, 0.35), 1.0)

	var odefs: Dictionary = {}
	for d in Data.proto["obstacles"]:
		odefs[d["id"]] = d
	for o in obstacles:
		_draw_obstacle(cell_center(o["cell"]), str(o["kind"]), Color.html(str(odefs.get(o["kind"], {}).get("color", "#777777"))))
	for it in interactables:
		_draw_interactable(it)
	draw_rect(Rect2(0, 0, cols * t, rows * t), Color(0, 0, 0, 0.6), false, 2.0)
	if debug_grid:
		_draw_debug_grid()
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
		if _dist_tiles_to_point(player.held_tiles(), p) <= float(Data.proto["use_range_tiles"]) * tile_px:
			draw_string(ThemeDB.fallback_font, p + Vector2(-4, -26), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 0.5))


## Debug overlay (key G): tile coordinates, tiles held by units, tiles reserved by a step.
func _draw_debug_grid() -> void:
	var t: float = float(tile_px)
	var font: Font = ThemeDB.fallback_font
	for c in range(cols):
		for r in range(rows):
			var cell: Vector2i = Vector2i(c, r)
			draw_string(font, Vector2(c * t + 3, r * t + 11), "%d,%d" % [c, r], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.45))
			if _blocked.has(cell):
				draw_line(Vector2(c * t + 4, r * t + 4), Vector2((c + 1) * t - 4, (r + 1) * t - 4), Color(1, 0.3, 0.3, 0.8), 2.0)
				draw_line(Vector2((c + 1) * t - 4, r * t + 4), Vector2(c * t + 4, (r + 1) * t - 4), Color(1, 0.3, 0.3, 0.8), 2.0)
	var held: Dictionary = occupancy.held_cells()
	for cell in held.keys():
		var owner_unit: Fighter = instance_from_id(int(held[cell])) as Fighter
		var col: Color = Color(0.3, 0.6, 1.0, 0.35)
		if owner_unit != null and owner_unit.side == "enemy":
			col = Color(1.0, 0.35, 0.3, 0.35)
		draw_rect(Rect2(cell.x * t + 2, cell.y * t + 2, t - 4, t - 4), col)
	for f in fighters:
		if f.dead:
			continue
		if f.stepping:
			for st in f.tiles_at(f.step_to):
				draw_rect(Rect2(st.x * t + 3, st.y * t + 3, t - 6, t - 6), Color(1, 0.9, 0.3, 0.9), false, 2.0)
		draw_circle(f.position, 3.0, Color.WHITE)
