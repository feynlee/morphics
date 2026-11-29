extends Node
## Tests for the pre-battle window (Start / Modify), the preset builder and the saved preset.
## Run as a scene (needs Godot 4.3+; run once with --import first):
##   godot --headless --path . res://tests/test_prebattle.tscn
## Exit code 0 means all checks passed. The test saves presets to user://test_presets.json
## and deletes that file at the end. It never touches the real saved presets.

var _fails: int = 0
var _checks: int = 0
var b: Node = null


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("ok    ", label)
	else:
		_fails += 1
		print("FAIL  ", label)


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _ready() -> void:
	await get_tree().process_frame
	PlayerPresets.path = "user://test_presets.json"
	PlayerPresets.delete_file()
	var tm: Dictionary = Data.proto["turn_model"]    # display pauses only, short for the tests
	tm["step_anim_s"] = 0.02
	tm["dash_step_anim_s"] = 0.02
	tm["turn_gap_s"] = 0.0
	tm["round_gap_s"] = 0.0
	var scene: PackedScene = load("res://scenes/battle.tscn")
	b = scene.instantiate()
	get_tree().root.add_child(b)
	await get_tree().process_frame
	await get_tree().process_frame
	await _test_window()
	await _test_editor_ui()
	await _test_saved_preset_runs()
	await _test_extras()
	PlayerPresets.delete_file()
	print("%d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_window() -> void:
	b.new_battle(5)
	_check(b.phase == "prebattle" and b.prebattle.visible, "a battle opens on the pre-battle window")
	_check(b.prebattle.start_button.text == "Start" and b.prebattle.modify_button.text == "Modify preset", "the window offers Start and Modify (texts from data)")
	var e: Fighter = b.enemies[0]
	var cell0: Vector2i = e.cell
	await _frames(40)
	_check(e.cell == cell0 and not e.stepping, "nothing moves before Start")
	b.prebattle.start_button.pressed.emit()
	_check(b.phase == "fight" and not b.prebattle.visible, "Start begins the fight and hides the window")
	await _frames(90)
	_check(e.cell != cell0, "after Start the enemy moves (the fight runs)")

	b.new_battle(6)
	b.prebattle.modify_button.pressed.emit()
	await get_tree().process_frame
	_check(b.phase == "editor" and b.editor.visible and not b.prebattle.visible, "Modify opens the preset editor")
	_check(b.editor.row_count() == Data.preset("preset.aggressive")["rules"].size(), "the editor shows the rules of the current preset")
	b.editor.cancel_button.pressed.emit()
	_check(b.phase == "prebattle" and b.prebattle.visible and not b.editor.visible, "Cancel returns to the pre-battle window")


func _test_editor_ui() -> void:
	b.new_battle(7)
	b.prebattle.modify_button.pressed.emit()
	await get_tree().process_frame
	var ed: PresetEditor = b.editor
	var first_row: Node = ed.rows_box.get_child(0)
	var opt_pick: OptionButton = first_row.get_child(1)
	_check(opt_pick.item_count == Data.options.size(), "the option list is built from data/battle_options.json (%d options)" % Data.options.size())
	# Every option offers the targets the data allows, and none for options without a target.
	var all_ok: bool = true
	for oid in Data.options.keys():
		ed.set_option(0, oid)
		await get_tree().process_frame
		var row: Node = ed.rows_box.get_child(0)
		var odef: Dictionary = Data.options[oid]
		var tgt: Node = row.get_child(2)
		if bool(odef.get("takes_target", false)):
			var extra: int = 1 if _has_enemy_target(odef) else 0
			if not (tgt is OptionButton) or (tgt as OptionButton).item_count != (odef["allowed_targets"] as Array).size() + extra:
				all_ok = false
		elif tgt is OptionButton:
			all_ok = false
		var param: String = str(odef.get("param", ""))
		if (param != "") != (row.get_child(5) is OptionButton):
			all_ok = false
	_check(all_ok, "every option shows exactly the targets (and form or preset picker) the data allows")
	var cond_pick: OptionButton = ed.rows_box.get_child(0).get_child(3)
	_check(cond_pick.item_count == Data.conditions.size(), "the condition list is built from the data (%d conditions)" % Data.conditions.size())

	ed.set_condition(0, "self_hp_below_pct")
	await get_tree().process_frame
	_check(ed.rows_box.get_child(0).get_child(4) is SpinBox, "a condition that needs a value shows a value box")
	ed.set_wait(0, true)
	_check(ed.rules[0].get("on_blocked", "") == "wait", "the wait choice is stored per action")

	var n0: int = ed.row_count()
	ed.add_button.pressed.emit()
	await get_tree().process_frame
	_check(ed.row_count() == n0 + 1 and ed.rows_box.get_child_count() == n0 + 1, "Add action adds a row")
	var guard: int = 0
	while ed.add_action() and guard < 40:
		guard += 1
	await get_tree().process_frame
	_check(ed.row_count() == int(Data.rules["player_presets"]["max_actions_per_loop"]) and ed.add_button.disabled, "the loop stops at 20 actions and Add is disabled")
	var second: Variant = ed.rules[1].duplicate(true)
	ed.move_action(1, -1)
	_check(ed.rules[0] == second, "an action can be moved up")
	while ed.row_count() > 0:
		ed.remove_action(0)
	await get_tree().process_frame
	ed.done_button.pressed.emit()
	_check(ed.visible and ed.error_label.text != "", "an empty loop is refused with a message")
	ed.cancel_button.pressed.emit()


func _has_enemy_target(odef: Dictionary) -> bool:
	for tid in odef.get("allowed_targets", []):
		if str(Data.targets.get(tid, {}).get("side", "")) == "enemy":
			return true
	return false


func _test_saved_preset_runs() -> void:
	# Build a preset that only holds position. Save it. The next battle must follow it.
	b.new_battle(8)
	b.prebattle.modify_button.pressed.emit()
	await get_tree().process_frame
	var ed: PresetEditor = b.editor
	while ed.row_count() > 0:
		ed.remove_action(0)
	ed.add_action()
	ed.set_option(0, "hold_position")
	await get_tree().process_frame
	ed.done_button.pressed.emit()
	_check(b.phase == "prebattle" and b.player.preset_id == "preset.player.custom", "Save and use applies the preset and returns to the window")
	_check(PlayerPresets.load_for("form.human").get("rules", []).size() == 1, "the preset is saved to the user data file")

	b.new_battle(9)
	_check(b.player.runner.preset.get("id", "") == "preset.player.custom" and b.player.runner.preset["rules"][0]["option"] == "hold_position", "the next battle uses the saved preset")
	b.prebattle.start_button.pressed.emit()
	var cell0: Vector2i = b.player.cell
	var e: Fighter = b.enemies[0]
	await _frames(240)
	_check(b.player.cell == cell0 and e.hp == e.max_hp, "the saved preset runs: the player only holds position and never attacks")

	# Now save an aggressive preset made from the loaded data preset. The player must fight.
	b.new_battle(10)
	b.prebattle.modify_button.pressed.emit()
	await get_tree().process_frame
	ed = b.editor
	for i in range(ed.load_picker.item_count):
		if str(ed.load_picker.get_item_metadata(i)) == "preset.aggressive":
			ed.load_picker.select(i)
			ed.load_picker.item_selected.emit(i)
	await get_tree().process_frame
	_check(ed.row_count() == Data.preset("preset.aggressive")["rules"].size(), "Load copies the rules of a data preset into the builder")
	ed.done_button.pressed.emit()
	b.new_battle(10)
	b.prebattle.start_button.pressed.emit()
	e = b.enemies[0]
	Engine.time_scale = 8.0
	var frames: int = 0
	while e.hp >= e.max_hp and not b.over and frames < 6000:
		await get_tree().physics_frame
		frames += 1
	Engine.time_scale = 1.0
	_check(e.hp < e.max_hp, "the saved aggressive preset runs: the player walks up and hits the enemy")


func _test_extras() -> void:
	# Retreat and target priorities, run directly.
	b.auto_run = false
	b.new_battle(12)
	b.start_fight()
	b.obstacles.clear()
	b.interactables.clear()
	b._blocked.clear()
	var p: Fighter = b.player
	var e: Fighter = b.enemies[0]
	p.release_tiles()
	e.release_tiles()
	b.occupancy.clear()
	p.set_form("form.hawk")
	e.set_form("form.hawk")
	p.place(Vector2i(6, 2))
	e.place(Vector2i(10, 2))
	p.hp = 30.0
	var r: PresetRunner = PresetRunner.new(p, "preset.aggressive")
	r.preset = {"id": "preset.test", "name": "Test", "range": "close", "retreat": {"enabled": true, "hp_below_pct": 50}, "rules": [{"option": "hold_position", "when": "always"}]}
	r.reset()
	await r.take_turn()
	_check(p.cell.x < 6, "retreat: below the Health setting the fighter heads for the start zone")
	p.hp = 90.0
	r = PresetRunner.new(p, "preset.aggressive")
	r.preset = {"id": "preset.test", "name": "Test", "range": "close", "retreat": {"enabled": true, "hp_below_pct": 50}, "rules": [{"option": "hold_position", "when": "always"}]}
	r.reset()
	await r.take_turn()
	_check(p.cell == Vector2i(6, 2), "retreat: above the Health setting the fighter does not retreat")

	p.release_tiles()
	b.occupancy.clear()
	p.place(Vector2i(4, 2))
	e.place(Vector2i(5, 2))
	r = PresetRunner.new(p, "preset.aggressive")
	r.preset = {"id": "preset.test", "name": "Test", "range": "close", "target_priorities": ["farthest_enemy_in_range", "nearest_enemy_in_range"], "rules": [{"option": "basic_attack", "target": "@priority", "when": "always"}, {"option": "hold_position", "when": "always"}]}
	r.reset()
	await r.take_turn()
	_check(float(p.cooldowns.get(p.slots["basic_attack"]["id"], 0.0)) > 0.0, "target priorities: an action set to the priority list picks a target from it")
	r = PresetRunner.new(p, "preset.aggressive")
	r.preset = {"id": "preset.test", "name": "Test", "range": "close", "target_priorities": [], "rules": [{"option": "basic_attack", "target": "@priority", "when": "always"}, {"option": "hold_position", "when": "always"}]}
	p.cooldowns.clear()
	r.reset()
	await r.take_turn()
	_check(float(p.cooldowns.get(p.slots["basic_attack"]["id"], 0.0)) == 0.0, "target priorities: an empty list gives no target, so the attack is skipped")
