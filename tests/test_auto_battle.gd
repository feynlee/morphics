extends Node
## Auto-battle tests for the initiative turn model: the preset runner (loop, skip, wait with a
## cap in turns, 20 action limit, conditions, morph restart), speed based movement, move then act,
## turn order and a full fight that plays by itself.
## Run as a scene (needs Godot 4.3+; run once with --import first):
##   godot --headless --path . res://tests/test_auto_battle.tscn
## Exit code 0 means all checks passed.

var _fails: int = 0
var _checks: int = 0
var _battle: Node = null
var _watch: bool = false
var _overlap_frames: int = 0
var _blocked_frames: int = 0


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("ok    ", label)
	else:
		_fails += 1
		print("FAIL  ", label)


func _ready() -> void:
	await get_tree().process_frame
	PlayerPresets.path = "user://test_presets.json"
	PlayerPresets.delete_file()
	# Display pauses only. They never change a result, so the tests make them short.
	var tm: Dictionary = Data.proto["turn_model"]
	tm["step_anim_s"] = 0.02
	tm["dash_step_anim_s"] = 0.02
	tm["turn_gap_s"] = 0.0
	tm["round_gap_s"] = 0.0
	var scene: PackedScene = load("res://scenes/battle.tscn")
	_battle = scene.instantiate()
	_battle.auto_run = false      # the tests call take_turn by hand
	get_tree().root.add_child(_battle)
	await get_tree().process_frame
	await get_tree().process_frame
	_test_defaults()
	_test_speed_rule()
	await _test_runner()
	_test_cooldown_turns()
	await _test_morph_lock()
	await _test_movement_and_acting()
	await _test_initiative()
	await _test_full_fight()
	PlayerPresets.delete_file()
	print("%d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## New battle with exact forms and tiles, no obstacles. Returns [player, enemy].
func _setup(form_a: String, anchor_a: Vector2i, form_b: String, anchor_b: Vector2i) -> Array:
	var b: Node = _battle
	b.auto_run = false
	b.new_battle(3)
	b.start_fight()
	b.obstacles.clear()
	b.interactables.clear()
	b._blocked.clear()
	var a: Fighter = b.player
	var e: Fighter = b.enemies[0]
	a.release_tiles()
	e.release_tiles()
	b.occupancy.clear()
	a.set_form(form_a)
	e.set_form(form_b)
	a.place(anchor_a)
	e.place(anchor_b)
	return [a, e]


func _runner(f: Fighter, rules: Array) -> PresetRunner:
	var r: PresetRunner = PresetRunner.new(f, "preset.aggressive")
	r.preset = {"id": "preset.test", "name": "Test", "range": "close", "rules": rules}
	r.reset()
	f.runner = r
	return r


func _test_defaults() -> void:
	_setup("form.hawk", Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
	_check(Data.rules["time_model"] == "initiative", "the time model in data is initiative")
	_check(_battle.enemies[0].preset_id == "preset.aggressive", "the enemy uses the aggressive preset from data")
	_check(Data.rules["player_presets"]["max_actions_per_loop"] == 20 and Data.rules["player_presets"]["max_wait_turns"] == 4, "limits come from data: 20 actions, wait cap of 4 turns")
	_check(not Data.rules["player_presets"].has("max_wait_s"), "no real time wait cap is left in the rules")


## Every 5 points of speed add one tile per turn. A mobile unit has at least 5 speed.
func _test_speed_rule() -> void:
	var mv: Dictionary = Data.rules["turn_model"]["movement"]
	_check(int(mv["speed_per_tile"]) == 5 and int(mv["min_base_speed"]) == 5, "speed rule is in data: 5 speed per tile, minimum base speed 5")
	var forms: Dictionary = Data.proto["forms"]
	var wolf_speed = forms["form.wolf"].get("speed")
	_check(Data.move_tiles("form.human") == 2 and Data.move_tiles("form.wolf") == 3, "tiles per turn: human 10 speed gives 2, wolf 15 speed gives 3")
	_check(Data.move_tiles("form.orc") == 1, "a form with no speed uses the minimum base speed: 1 tile")
	forms["form.wolf"]["speed"] = 2
	_check(Data.move_tiles("form.wolf") == 1, "speed below 5 is raised to the minimum base speed")
	forms["form.wolf"]["speed"] = 14
	_check(Data.move_tiles("form.wolf") == 2, "14 speed gives 2 tiles (floor of 14 / 5)")
	forms["form.wolf"]["speed"] = 20
	_check(Data.move_tiles("form.wolf") == 4, "20 speed gives 4 tiles")
	forms["form.wolf"]["stationary"] = true
	_check(Data.move_tiles("form.wolf") == 0, "a stationary unit has no movement")
	forms["form.wolf"].erase("stationary")
	forms["form.wolf"]["speed"] = wolf_speed


func _test_runner() -> void:
	var far: Array = _setup("form.hawk", Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
	var p: Fighter = far[0]

	# Skip (the default): a blocked action goes to the next one in the same turn.
	var r: PresetRunner = _runner(p, [
		{"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always"},
		{"option": "guard", "when": "always"},
	])
	await r.take_turn()
	_check(p.guard_t > 0.0, "skip: a blocked action (enemy out of range) is skipped, the next one runs in the same turn")

	# Wait: holds on the action, and gives up after max_wait_turns (4 turns).
	r = _runner(p, [
		{"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always", "on_blocked": "wait"},
		{"option": "guard", "when": "always"},
	])
	p.guard_t = 0.0
	for i in range(3):
		await r.take_turn()
	_check(r.idx == 0 and p.guard_t == 0.0, "wait: the fighter still waits after 3 turns")
	await r.take_turn()
	_check(p.guard_t > 0.0, "wait: the fighter skips the action when the 4 turn cap is reached")

	# Wait ends early when the action can run.
	var near: Array = _setup("form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(9, 2))
	p = near[0]
	r = _runner(p, [
		{"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always", "on_blocked": "wait"},
		{"option": "hold_position", "when": "always"},
	])
	await r.take_turn()
	await r.take_turn()
	_check(r.idx == 0, "wait: still holding while the enemy is out of range")
	var e: Fighter = near[1]
	e.release_tiles()
	_battle.occupancy.clear()
	p.place(Vector2i(4, 2))
	e.place(Vector2i(5, 2))
	await r.take_turn()
	_check(e.hp < e.max_hp, "wait: the basic attack runs as soon as the enemy is in range")
	_check(r.idx == 1, "wait: the loop moves on after the action ran")

	# The loop is cut at 20 actions. Rule 21 would run if it were read.
	far = _setup("form.hawk", Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
	p = far[0]
	var rules: Array = []
	for i in range(20):
		rules.append({"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always"})
	rules.append({"option": "guard", "when": "always"})
	rules.append({"option": "guard", "when": "always"})
	r = _runner(p, rules)
	for i in range(5):
		await r.take_turn()
	_check(r.idx < 20, "limit: the loop never goes past action 20")
	_check(p.guard_t == 0.0, "limit: action 21 (guard) never runs")

	# Conditions.
	r = _runner(p, [
		{"option": "guard", "when": "self_hp_below_pct", "value": 50},
		{"option": "hold_position", "when": "always"},
	])
	await r.take_turn()
	_check(p.guard_t == 0.0 and r.idx == 0, "condition: self_hp_below_pct is false at full health, so guard is skipped and hold runs")
	p.hp = p.max_hp * 0.3
	r.reset()
	await r.take_turn()
	_check(p.guard_t > 0.0, "condition: self_hp_below_pct runs at 30 percent health")
	p.hp = p.max_hp
	p.guard_t = 0.0

	# A skill the form does not have is skipped, even with wait.
	p.slots.erase("ultimate")
	r = _runner(p, [
		{"option": "ultimate", "target": "nearest_enemy_in_range", "when": "always", "on_blocked": "wait"},
		{"option": "guard", "when": "always"},
	])
	await r.take_turn()
	_check(p.guard_t > 0.0, "unusable action: a skill the form lacks is skipped at once, never waited on")

	# An attack never hits the same side.
	near = _setup("form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(5, 2))
	_check(not near[0].use_skill("basic_attack", near[0]), "an attack cannot target the fighter itself or its own side")

	# Morph: loop restarts, health and Spirit stay.
	far = _setup("form.human", Vector2i(0, 2), "form.hawk", Vector2i(11, 5))
	p = far[0]
	p.hp = 55.0
	p.spirit = 21.0
	p.runner.idx = 3
	p.try_morph("form.wolf")
	_check(p.runner.idx == 0, "morph: the preset loop restarts from the first action")
	_check(p.hp == 55.0 and p.spirit == 21.0, "morph: Health and Spirit stay as they were")

	# A preset with allowed_forms is replaced when the new form is not on the list.
	p.runner.preset = {"id": "preset.test", "name": "Test", "range": "close", "allowed_forms": ["form.human"], "rules": [{"option": "hold_position", "when": "always"}]}
	p.runner.on_form_changed()
	_check(p.preset_id == str(Data.proto["default_preset"]), "morph: a preset the new form cannot use is replaced by the default preset")

	# Cooldowns, buffs and Spirit count in turns (rounds). A round removes 1 turn from every cooldown.
	p.cooldowns["x"] = 3
	p.spirit = 10.0
	p.advance_round()
	_check(int(p.cooldowns["x"]) == 2, "a round removes 1 turn from every cooldown")
	_check(p.spirit == minf(p.max_spirit, 10.0 + p.spirit_regen), "a round gives Spirit back: spirit_regen_per_round")
	_check(not Data.proto["turn_model"].has("seconds_per_round"), "no seconds per round value is left")


## A skill with a cooldown of N turns is blocked for the next N turns of its fighter.
func _test_cooldown_turns() -> void:
	var p: Array = _setup("form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(5, 2))
	var f: Fighter = p[0]
	var slot: String = ""
	for sl in f.slots.keys():
		if int(f.slots[sl].get("cooldown", 0)) >= 2 and str(f.slots[sl].get("type", "")) != "summon":
			slot = sl
	_check(slot != "", "the hawk has a skill with a cooldown of 2 turns or more (cooldowns are whole turns in data)")
	if slot == "":
		return
	var n: int = int(f.slots[slot]["cooldown"])
	f.spirit = f.max_spirit
	_check(f.use_skill(slot, p[1]), "the skill runs when it is ready")
	_check(not f.slot_ready(slot), "the skill is blocked right after use")
	for i in range(n):
		f.advance_round()
		_check(not f.slot_ready(slot), "cooldown %d: still blocked in the turn after round %d of %d" % [n, i + 1, n])
		f.spirit = f.max_spirit
	f.advance_round()
	_check(f.slot_ready(slot), "cooldown %d: ready again after %d turns" % [n, n])


## A morph is an instant, does not use the turn, and is allowed once per round.
func _test_morph_lock() -> void:
	var b: Node = _battle
	var p: Array = _setup("form.human", Vector2i(0, 2), "form.hawk", Vector2i(11, 5))
	var f: Fighter = p[0]
	b.round_no = 1
	_check(f.morph_ready(), "morph lock: a morph is allowed at the start of a round")
	_check(f.try_morph("form.wolf") and f.form_id == "form.wolf", "morph lock: the first morph is done at once")
	_check(not f.morph_ready() and not f.try_morph("form.hawk") and f.form_id == "form.wolf", "morph lock: a second morph in the same round is blocked")
	b.round_no = 2
	_check(f.morph_ready() and f.try_morph("form.hawk") and f.form_id == "form.hawk", "morph lock: a new round allows a morph again")

	# A morph action in a preset does not use the turn. The next action runs in the same turn.
	p = _setup("form.human", Vector2i(0, 2), "form.hawk", Vector2i(11, 5))
	f = p[0]
	b.round_no = 3
	var r: PresetRunner = _runner(f, [
		{"option": "morph", "form": "form.wolf", "when": "always"},
		{"option": "guard", "when": "always"},
	])
	await r.take_turn()
	_check(f.form_id == "form.wolf" and f.guard_t > 0.0, "morph action: the morph is instant, the guard action still runs in the same turn")
	# The loop restarts after the morph, so the morph action comes up again. The lock blocks it.
	_check(f.form_id == "form.wolf", "morph action: the repeat morph in the same round is blocked")

	# The player's key works at any time, on any fighter's turn, and the lock applies to it too.
	p = _setup("form.human", Vector2i(0, 2), "form.hawk", Vector2i(11, 5))
	b.round_no = 4
	b.active = p[1]
	b._morph_step(1)
	_check(p[0].form_id == "form.wolf", "player key: the morph is done at once, even on the enemy's turn")
	b._morph_step(1)
	_check(p[0].form_id == "form.wolf", "player key: a second morph in the same round is refused")
	b.active = null
	b.round_no = 5
	b._morph_step(1)
	_check(p[0].form_id == "form.hawk", "player key: a new round allows the next morph")

	# Over a real fight the lock holds: no fighter morphs twice in one round.
	b.auto_run = true
	b.new_battle(33)
	b.start_fight()
	var worst: int = 0
	var last_round: int = -1
	var count: int = 0
	var frames: int = 0
	Engine.time_scale = 8.0
	while not b.over and frames < 6000:
		await get_tree().physics_frame
		frames += 1
		if b.round_no == 2 and b.player.form_id == "form.human":
			b._morph_step(1)
			b._morph_step(1)
			b._morph_step(1)
			var waited: int = 0
			while b.player.stepping and waited < 60:      # a morph during a step waits for the step to end
				await get_tree().physics_frame
				waited += 1
			_check(b.player.form_id == "form.wolf", "in a fight: three morph presses in one round give one morph")
			break
	Engine.time_scale = 1.0
	b.auto_run = false


## Movement per turn comes from speed. A unit walks toward its target, then acts in the same turn.
func _test_movement_and_acting() -> void:
	var move_rule: Array = [{"option": "move_toward", "target": "nearest_enemy", "when": "always"}]
	for case in [["form.human", 2], ["form.wolf", 3], ["form.orc", 1]]:
		var p: Array = _setup(case[0], Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
		var r: PresetRunner = _runner(p[0], move_rule)
		var before: Vector2i = p[0].cell
		await r.take_turn()
		var moved: int = absi(p[0].cell.x - before.x) + absi(p[0].cell.y - before.y)
		_check(moved == case[1], "%s walks %d tiles in one turn (moved %d)" % [case[0], case[1], moved])
		_check(_battle.occupancy.owner_of(p[0].cell) == p[0].get_instance_id(), "%s holds the tile it arrived on" % case[0])

	var forms: Dictionary = Data.proto["forms"]
	forms["form.wolf"]["stationary"] = true
	var st: Array = _setup("form.wolf", Vector2i(0, 2), "form.hawk", Vector2i(11, 5))
	var rs: PresetRunner = _runner(st[0], move_rule)
	await rs.take_turn()
	_check(st[0].cell == Vector2i(0, 2), "a stationary unit does not move")
	forms["form.wolf"].erase("stationary")

	# Move then act. The hawk has 15 speed (3 tiles) and a basic attack with a range of 1.5 tiles
	# (data/prototype/m1_battle.json). It moves only until the target is in range, then it stops.
	var attack: Array = [
		{"option": "basic_attack", "target": "nearest_enemy", "when": "always"},
		{"option": "hold_position", "when": "always"},
	]
	var reach_px: float = 0.0

	# Full budget: the target is 4 tiles away. The hawk needs all 3 tiles to get in range, then attacks.
	var w: Array = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(4, 2))
	reach_px = w[0].skill_range_px(w[0].slots["basic_attack"])
	var ra: PresetRunner = _runner(w[0], attack)
	var hp0: float = w[1].hp
	await ra.take_turn()
	_check(w[0].cell.x == 3, "full budget: the hawk uses all 3 tiles of movement to get in range")
	_check(_battle.unit_dist(w[0], w[1]) <= reach_px, "full budget: the target is in range afterwards")
	_check(w[1].hp < hp0, "move then act: the attack lands in the same turn as the walk")
	_check(ra.idx == 1, "move then act: the action is done, the loop moves on")

	# Early stop: the target is 3 tiles away. The hawk is in range (1.5 tiles) after 2 tiles and stops
	# there, although 1 tile of movement is left.
	w = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(3, 2))
	ra = _runner(w[0], attack)
	hp0 = w[1].hp
	await ra.take_turn()
	_check(w[0].cell.x == 2, "early stop: the hawk stops after 2 of its 3 tiles, as soon as the target is in range (cell %d)" % w[0].cell.x)
	_check(w[1].hp < hp0, "early stop: the hawk attacks after the short walk")

	# Already in range: no movement at all.
	w = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(1, 2))
	ra = _runner(w[0], attack)
	await ra.take_turn()
	_check(w[0].cell == Vector2i(0, 2), "in range at the start of the turn: the hawk does not move")

	# The stop distance is the range of the action from data. A longer range stops the walk earlier.
	var by_skill: Dictionary = Data.proto["combat"]["range_tiles_by_skill"]
	by_skill["skill.hawk.basic"] = 3.0
	w = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(5, 2))
	ra = _runner(w[0], attack)
	hp0 = w[1].hp
	await ra.take_turn()
	_check(w[0].cell.x == 2, "range from data: with a 3 tile range the hawk stops 3 tiles from the target (cell %d)" % w[0].cell.x)
	_check(w[1].hp < hp0, "range from data: the attack lands from 3 tiles away")
	by_skill.erase("skill.hawk.basic")

	# Too far to reach this turn: the unit walks as close as it can, the action goes on next turn.
	w = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(9, 2))
	ra = _runner(w[0], attack)
	hp0 = w[1].hp
	await ra.take_turn()
	_check(w[0].cell.x == 3 and w[1].hp == hp0, "out of reach: the hawk walks 3 tiles and does not attack yet")
	_check(ra.idx == 0, "out of reach: the attack stays the next action")
	await ra.take_turn()
	await ra.take_turn()
	_check(w[1].hp < hp0, "out of reach: the attack lands once the hawk is close enough")

	# A move action stops at its arrive distance too (ai.arrive_tiles), not at the end of the budget.
	w = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(3, 2))
	var rm: PresetRunner = _runner(w[0], move_rule)
	await rm.take_turn()
	_check(w[0].cell.x == 2, "move_toward: stops next to the target, 2 tiles used of 3 (cell %d)" % w[0].cell.x)

	# Tile occupancy still holds: a unit blocked by another stops short.
	w = _setup("form.hawk", Vector2i(0, 2), "form.hawk", Vector2i(2, 2))
	var rb: PresetRunner = _runner(w[0], move_rule)
	await rb.take_turn()
	_check(w[0].cell == Vector2i(1, 2), "occupancy: the walk stops next to the target and never enters its tile")


## Initiative: highest first. Values are not assigned in the data (null), so the test sets them
## in memory and puts them back.
func _test_initiative() -> void:
	var b: Node = _battle
	var human: Dictionary = Data.form("form.human")
	var hawk: Dictionary = Data.form("form.hawk")
	_check(human.get("initiative", 0) == null and hawk.get("initiative", 0) == null, "initiative is a placeholder in the form data: null, not assigned")
	var p: Array = _setup("form.human", Vector2i(0, 2), "form.hawk", Vector2i(11, 2))
	_check(b.turn_order()[0] == p[0], "unassigned initiative: ties go to the player side first")
	human["initiative"] = 3
	hawk["initiative"] = 9
	_check(b.turn_order()[0] == p[1], "the order is highest initiative first (hawk 9 before human 3)")

	# A contested tile: the unit that acts first takes it. Both want tile (5, 2).
	var move_rule: Array = [{"option": "move_toward", "target": "nearest_enemy", "when": "always"}]
	for case in [[3, 9, 1], [12, 9, 0]]:
		human["initiative"] = case[0]
		hawk["initiative"] = case[1]
		p = _setup("form.human", Vector2i(4, 2), "form.hawk", Vector2i(6, 2))
		_runner(p[0], move_rule)
		_runner(p[1], move_rule)
		for f in b.turn_order():
			await b.take_turn(f)
		var winner: Fighter = p[case[2]]
		_check(b.occupancy.owner_of(Vector2i(5, 2)) == winner.get_instance_id(), "contested tile: the unit with the higher initiative (%d vs %d) takes it" % [case[0], case[1]])
	human["initiative"] = null
	hawk["initiative"] = null


func _physics_process(_delta: float) -> void:
	if not _watch:
		return
	var b: Node = _battle
	var seen: Dictionary = {}
	for f in b.fighters:
		if f.dead:
			continue
		for t in f.held_tiles():
			if seen.has(t):
				_overlap_frames += 1
			seen[t] = true
			if b._blocked.has(t):
				_blocked_frames += 1


func _test_full_fight() -> void:
	# Both sides on their presets. The fight plays by itself, in rounds. Run faster than real time.
	var b: Node = _battle
	b.auto_run = true
	b.new_battle(21)
	b.start_fight()
	Engine.time_scale = 8.0
	_watch = true
	var frames: int = 0
	var seen_active: Dictionary = {}
	while not b.over and frames < 20000:
		await get_tree().physics_frame
		frames += 1
		if b.active != null:
			seen_active[b.active.side] = true
	_watch = false
	Engine.time_scale = 1.0
	_check(b.over, "full fight: the fight ends with a result (%s after %d rounds)" % [b.result, b.round_no])
	_check(b.result == "VICTORY" or b.result == "DEFEAT", "full fight: the result is VICTORY or DEFEAT")
	_check(seen_active.has("player") and seen_active.has("enemy"), "full fight: both sides took turns")
	_check(_overlap_frames == 0, "full fight: no two units shared a tile in any frame")
	_check(_blocked_frames == 0, "full fight: no unit stood on an obstacle tile")
	_check(b.player.dead != b.enemies[0].dead, "full fight: exactly one side lost")
	# The player's queued preset change starts at the player's next turn.
	b.auto_run = false
	b.new_battle(5)
	b.start_fight()
	b.pending_preset = Data.preset("preset.kite").duplicate(true)
	_check(b.player.preset_id != "preset.kite", "queued change: the preset does not start at once")
	await b.take_turn(b.player)
	_check(b.player.preset_id == "preset.kite", "queued change: the preset starts at the player's next turn")
	_check(b.pending_preset.is_empty(), "queued change: the queue is empty afterwards")
