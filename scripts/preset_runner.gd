class_name PresetRunner
extends RefCounted
## Runs a style preset (data/presets/*.json) for one fighter.
## A preset is an action loop. The fighter runs the actions in order, then starts again.
## The options, targets and conditions come from data/battle_options.json and
## data/battle_targets.json. The numbers (hold time, arrive distance) come from
## data/prototype/m1_battle.json and data/battle_rules.json.

var fighter: Fighter
var preset: Dictionary = {}
var idx: int = 0
var action_time: float = 0.0     # time spent on the current action
var _hold_left: float = 0.0
var _holding: bool = false


func _init(p_fighter: Fighter, p_preset_id: String) -> void:
	fighter = p_fighter
	set_preset(p_preset_id)


func set_preset(preset_id: String) -> void:
	preset = Data.preset(preset_id)
	fighter.preset_id = preset_id
	reset()


## A preset can limit the forms that may use it (allowed_forms).
func accepts(form_id: String) -> bool:
	var allowed: Array = preset.get("allowed_forms", [])
	return allowed.is_empty() or allowed.has(form_id)


## After a morph (data/morph_ability_rules.json): the current action is cancelled, the loop
## restarts, and a preset the new form cannot use is replaced by the default preset.
func on_form_changed() -> void:
	if not accepts(fighter.form_id):
		set_preset(str(Data.proto.get("default_preset", "preset.aggressive")))
	else:
		reset()


## Short text of the current action, for the HUD.
func current_label() -> String:
	var rules: Array = preset.get("rules", [])
	var n: int = mini(rules.size(), int(Data.rules["player_presets"]["max_actions_per_loop"]))
	if n == 0:
		return ""
	var act: Dictionary = rules[idx % n]
	var text: String = "%d/%d %s" % [idx % n + 1, n, str(act.get("option", ""))]
	if act.has("target"):
		text += " > " + str(act["target"])
	return text


## Cancel the current action and start the loop again (also used after a morph).
func reset() -> void:
	idx = 0
	action_time = 0.0
	_hold_left = 0.0
	_holding = false


func _advance() -> void:
	var n: int = mini((preset.get("rules", []) as Array).size(), int(Data.rules["player_presets"]["max_actions_per_loop"]))
	idx = (idx + 1) % maxi(n, 1)
	action_time = 0.0
	_hold_left = 0.0
	_holding = false


func tick(delta: float) -> void:
	var f: Fighter = fighter
	f.move_input = Vector2.ZERO
	if f.dead:
		return
	var rules: Array = preset.get("rules", [])
	var n: int = mini(rules.size(), int(Data.rules["player_presets"]["max_actions_per_loop"]))
	if n == 0:
		return
	idx = idx % n
	var tries: int = 0
	while tries <= n:
		tries += 1
		var act: Dictionary = rules[idx]
		var res: String = _run(act, delta)
		if res == "skip":
			# The form cannot use this action at all (no such skill). Skip it, never wait.
			_advance()
			continue
		if res == "running":
			action_time += delta
			return
		if res == "blocked":
			var mode: String = str(act.get("on_blocked", Data.rules["player_presets"]["default_on_blocked"]))
			if mode == "wait":
				action_time += delta
				if action_time < float(Data.rules["player_presets"]["max_wait_s"]):
					return
		_advance()
		if res == "done":
			return
	# Every action was blocked: keep the preferred distance from the preset's range.
	_default_positioning()


# ------------------------------------------------------------------ one action

## Returns "done", "running", "blocked" (on_blocked applies) or "skip" (the form cannot use it).
func _run(act: Dictionary, delta: float) -> String:
	var f: Fighter = fighter
	var option: String = str(act.get("option", ""))
	var odef: Dictionary = Data.options.get(option, {})
	if odef.is_empty():
		push_warning("PresetRunner: unknown option '%s'" % option)
		return "blocked"
	if option in Data.proto["combat"]["skill_slots"] and not f.slots.has(option):
		return "skip"
	var range_px: float = _option_range_px(option)

	var tgt: Dictionary = {}
	if bool(odef.get("takes_target", false)):
		tgt = f.battle.resolve_target(f, str(act.get("target", "")), range_px)
		if tgt.is_empty():
			return "blocked"
	if not _condition_ok(str(act.get("when", "always")), act, tgt, range_px):
		return "blocked"

	var tile: float = float(f.battle.tile_px)
	var ai: Dictionary = Data.proto["ai"]
	match option:
		"basic_attack", "skill_1", "skill_2", "ultimate":
			var target_fighter: Fighter = tgt.get("fighter") as Fighter
			return "done" if f.use_skill(option, target_fighter) else "blocked"
		"move_toward":
			var arrive: float = float(ai["arrive_tiles"]) * tile
			if _near(tgt, arrive) or action_time > float(ai["action_timeout_s"]):
				return "done"
			f.move_input = Vector2(f.battle.plan_step(f, tgt, arrive))
			return "running"
		"move_away":
			var far_px: float = float(ai["range_tiles_by_preset_range"]["far"]) * tile
			if f.battle.target_dist(f, tgt) >= far_px or action_time > float(ai["action_timeout_s"]):
				return "done"
			var away: Vector2i = f.battle.step_away(f, tgt)
			if away == Vector2i.ZERO:
				return "done"    # cornered: nothing farther to step to
			f.move_input = Vector2(away)
			return "running"
		"move_to_position":
			if _near(tgt, 0.4 * tile) or action_time > float(ai["action_timeout_s"]):
				return "done"
			f.move_input = Vector2(f.battle.plan_step(f, tgt, 0.4 * tile))
			return "running"
		"use_interactable":
			var use_px: float = float(Data.proto["use_range_tiles"]) * tile
			if f.battle.target_dist(f, tgt) <= use_px:
				var it: Dictionary = tgt.get("interactable", {})
				return "done" if f.battle.use_interactable(f, it) else "blocked"
			if action_time > float(ai["action_timeout_s"]):
				return "done"
			f.move_input = Vector2(f.battle.plan_step(f, tgt, use_px))
			return "running"
		"guard":
			return _hold(delta, true)
		"hold_position":
			return _hold(delta, false)
		"morph":
			return "done" if f.try_morph(str(act.get("form", ""))) else "blocked"
		"switch_preset":
			var new_id: String = str(act.get("preset", ""))
			if new_id == "" or new_id == f.preset_id:
				return "blocked"
			set_preset(new_id)
			return "done"
	return "blocked"


func _hold(delta: float, guard: bool) -> String:
	if not _holding:
		_holding = true
		_hold_left = float(Data.proto["ai"]["hold_s"])
		if guard:
			fighter.start_guard()
	_hold_left -= delta
	_face_nearest_enemy()
	if _hold_left <= 0.0:
		return "done"
	return "running"


func _near(tgt: Dictionary, px: float) -> bool:
	return fighter.battle.target_dist(fighter, tgt) <= px


func _option_range_px(option: String) -> float:
	var f: Fighter = fighter
	if f.slots.has(option):
		var own: float = f.skill_range_px(f.slots[option])
		if own > 0.0:
			return own
	if f.slots.has("basic_attack"):
		return f.skill_range_px(f.slots["basic_attack"])
	return 0.0


func _condition_ok(cond: String, act: Dictionary, tgt: Dictionary, range_px: float) -> bool:
	var f: Fighter = fighter
	var value: float = float(act.get("value", 0))
	match cond:
		"always":
			return true
		"enemy_in_range":
			return not f.battle.resolve_target(f, "nearest_enemy_in_range", range_px).is_empty()
		"self_hp_below_pct":
			return f.hp_pct() < value
		"self_hp_above_pct":
			return f.hp_pct() > value
		"target_hp_below_pct":
			var t1: Fighter = tgt.get("fighter") as Fighter
			return t1 != null and t1.hp_pct() < value
		"target_hp_above_pct":
			var t2: Fighter = tgt.get("fighter") as Fighter
			return t2 != null and t2.hp_pct() > value
		"enemy_count_above":
			return f.battle.alive_enemies_of(f).size() > int(value)
		"morph_ready":
			return f.morph_ready()
		"skill_ready":
			return f.slot_ready(str(act.get("option", "")))
	push_warning("PresetRunner: unknown condition '%s'" % cond)
	return false


func _face_nearest_enemy() -> void:
	var tgt: Dictionary = fighter.battle.resolve_target(fighter, "nearest_enemy", 0.0)
	if not tgt.is_empty():
		var to: Vector2 = tgt["pos"] - fighter.position
		if to.length() > 1.0:
			fighter.facing = to.normalized()


## No action moved the fighter. Keep the distance the preset prefers (close, mid, far).
func _default_positioning() -> void:
	var f: Fighter = fighter
	var tgt: Dictionary = f.battle.resolve_target(f, "nearest_enemy", 0.0)
	if tgt.is_empty():
		return
	var tile: float = float(f.battle.tile_px)
	var pref: float = float(Data.proto["ai"]["range_tiles_by_preset_range"].get(str(preset.get("range", "close")), 1.2)) * tile
	var dist: float = f.battle.target_dist(f, tgt)
	if dist > pref * 1.15:
		f.move_input = Vector2(f.battle.plan_step(f, tgt, pref))
	elif dist < pref * 0.7 and str(preset.get("range", "close")) != "close":
		f.move_input = Vector2(f.battle.step_away(f, tgt))
	else:
		_face_nearest_enemy()
