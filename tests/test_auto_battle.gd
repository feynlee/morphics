extends Node
## Auto-battle tests: the preset runner (loop, skip, wait with a cap, 20 action limit,
## conditions, morph restart) and a full fight with both sides on auto.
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
	var scene: PackedScene = load("res://scenes/battle.tscn")
	_battle = scene.instantiate()
	get_tree().root.add_child(_battle)
	await get_tree().process_frame
	await get_tree().process_frame
	_battle.set_physics_process(false)    # the tests tick the runners by hand
	_test_defaults()
	_test_runner()
	await _test_full_fight()
	print("%d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## New battle with exact forms and tiles, no obstacles. Returns [player, enemy].
func _setup(form_a: String, anchor_a: Vector2i, form_b: String, anchor_b: Vector2i) -> Array:
	var b: Node = _battle
	b.new_battle(3)
	b.start_left = 0.0
	b.set_physics_process(false)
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
	return r


func _test_defaults() -> void:
	_setup("form.hawk", Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
	_check(not _battle.player.is_auto, "the player starts in manual mode (start_mode in data)")
	_check(_battle.enemies[0].is_auto, "the enemy runs on auto")
	_check(_battle.enemies[0].preset_id == "preset.aggressive", "the enemy uses the aggressive preset from data")
	_check(Data.rules["player_presets"]["max_actions_per_loop"] == 20 and Data.rules["player_presets"]["max_wait_s"] == 10, "limits come from data: 20 actions, 10 s wait cap")


func _test_runner() -> void:
	var far: Array = _setup("form.hawk", Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
	var p: Fighter = far[0]
	var dt: float = 1.0

	# Skip (the default): a blocked action goes to the next one in the same tick.
	var r: PresetRunner = _runner(p, [
		{"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always"},
		{"option": "hold_position", "when": "always"},
	])
	r.tick(0.016)
	_check(r.idx == 1, "skip: a blocked action (enemy out of range) is skipped, the next one runs")

	# Wait: holds on the action, and gives up after max_wait_s (10 s).
	r = _runner(p, [
		{"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always", "on_blocked": "wait"},
		{"option": "hold_position", "when": "always"},
	])
	for i in range(9):
		r.tick(dt)
	_check(r.idx == 0, "wait: the fighter still waits after 9 s")
	r.tick(dt)
	_check(r.idx == 1, "wait: the fighter skips the action when the 10 s cap is reached")

	# Wait ends early when the action can run.
	var near: Array = _setup("form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(9, 2))
	p = near[0]
	r = _runner(p, [
		{"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always", "on_blocked": "wait"},
		{"option": "hold_position", "when": "always"},
	])
	r.tick(dt)
	r.tick(dt)
	_check(r.idx == 0, "wait: still holding while the enemy is out of range")
	var e: Fighter = near[1]
	e.release_tiles()
	_battle.occupancy.clear()
	p.place(Vector2i(4, 2))
	e.place(Vector2i(5, 2))
	r.tick(dt)
	_check(float(p.cooldowns.get(p.slots["basic_attack"]["id"], 0.0)) > 0.0, "wait: the basic attack runs as soon as the enemy is in range")
	_check(r.idx == 1, "wait: the loop moves on after the action ran")

	# The loop is cut at 20 actions. Rule 21 would run if it were read.
	far = _setup("form.hawk", Vector2i(0, 0), "form.hawk", Vector2i(11, 5))
	p = far[0]
	var rules: Array = []
	for i in range(20):
		rules.append({"option": "basic_attack", "target": "nearest_enemy_in_range", "when": "always"})
	rules.append({"option": "hold_position", "when": "always"})
	rules.append({"option": "hold_position", "when": "always"})
	r = _runner(p, rules)
	for i in range(5):
		r.tick(0.016)
	_check(r.idx < 20, "limit: the loop never goes past action 20")
	_check(not r._holding, "limit: action 21 (hold_position) never runs")

	# Conditions.
	r = _runner(p, [
		{"option": "hold_position", "when": "self_hp_below_pct", "value": 50},
		{"option": "guard", "when": "always"},
	])
	r.tick(0.016)
	_check(r.idx == 1, "condition: self_hp_below_pct is false at full health, so the action is skipped")
	p.hp = p.max_hp * 0.3
	r.reset()
	r.tick(0.016)
	_check(r.idx == 0, "condition: self_hp_below_pct runs at 30 percent health")
	p.hp = p.max_hp

	# A skill the form does not have is skipped, even with wait.
	p.slots.erase("ultimate")
	r = _runner(p, [
		{"option": "ultimate", "target": "nearest_enemy_in_range", "when": "always", "on_blocked": "wait"},
		{"option": "hold_position", "when": "always"},
	])
	r.tick(0.016)
	_check(r.idx == 1, "unusable action: a skill the form lacks is skipped at once, never waited on")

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
	# Both sides on auto, the player on its start preset. Run faster than real time.
	var b: Node = _battle
	b.new_battle(21)
	b.start_left = 0.0
	b.set_physics_process(true)
	b.player.is_auto = true
	Engine.time_scale = 8.0
	_watch = true
	var frames: int = 0
	while not b.over and frames < 12000:
		await get_tree().physics_frame
		frames += 1
	_watch = false
	Engine.time_scale = 1.0
	_check(b.over, "full fight: the auto fight ends with a result (%s after %.0f s of game time)" % [b.result, frames / 60.0])
	_check(b.result == "VICTORY" or b.result == "DEFEAT", "full fight: the result is VICTORY or DEFEAT")
	_check(_overlap_frames == 0, "full fight: no two units shared a tile in any frame")
	_check(_blocked_frames == 0, "full fight: no unit stood on an obstacle tile")
	_check(b.player.dead != b.enemies[0].dead, "full fight: exactly one side lost")
