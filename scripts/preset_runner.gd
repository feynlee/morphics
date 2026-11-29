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
var action_turns: int = 0        # turns spent on the current action
var _retreating: bool = false
var _retreated: bool = false     # the retreat runs once per battle
var _retreat_turns: int = 0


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
	action_turns = 0


func _advance() -> void:
	var n: int = mini((preset.get("rules", []) as Array).size(), int(Data.rules["player_presets"]["max_actions_per_loop"]))
	idx = (idx + 1) % maxi(n, 1)
	action_turns = 0


## One turn of the fighter (data/battle_rules.json turn_model). The fighter takes the next action
## of its loop. It moves as close as it needs to the action's target (up to its tiles per turn
## from speed), then performs the action. One action per turn.
func take_turn() -> void:
	var f: Fighter = fighter
	if f.dead:
		return
	if await _retreat_turn():
		return
	var tries: int = 0
	var limit: int = 1
	while tries <= limit:
		tries += 1
		# Read the loop again each time: an instant morph can replace the preset.
		var rules: Array = preset.get("rules", [])
		var n: int = mini(rules.size(), int(Data.rules["player_presets"]["max_actions_per_loop"]))
		if n == 0:
			return
		limit = n
		idx = idx % n
		var act: Dictionary = rules[idx]
		var res: String = await _run(act)
		if f.dead or f.battle.over:
			return
		if res == "skip":
			# The form cannot use this action at all (no such skill). Skip it, never wait.
			_advance()
			continue
		if res == "instant":
			# A morph is an instant. It does not use the turn. The loop restarted, so go on with it.
			continue
		if res == "running":
			action_turns += 1
			return
		if res == "blocked":
			var mode: String = str(act.get("on_blocked", Data.rules["player_presets"]["default_on_blocked"]))
			if mode == "wait":
				action_turns += 1
				if action_turns < int(Data.rules["player_presets"]["max_wait_turns"]):
					return
		_advance()
		if res == "done":
			return
	# Every action was blocked: keep the preferred distance from the preset's range.
	await _default_positioning()


## Retreat setting (preset_extras in data/prototype/m1_battle.json). Once per battle, when
## Health falls below the setting, walk to the retreat target. Returns true when the turn was
## used to retreat.
func _retreat_turn() -> bool:
	var f: Fighter = fighter
	var rt: Dictionary = preset.get("retreat", {})
	if bool(rt.get("enabled", false)) and not _retreated and not _retreating:
		if f.hp_pct() < float(rt.get("hp_below_pct", 0)):
			_retreating = true
			_retreat_turns = 0
	if not _retreating:
		return false
	var extras: Dictionary = Data.proto["preset_extras"]["retreat"]
	var tgt: Dictionary = f.battle.resolve_target(f, str(extras["target"]), 0.0)
	var arrive: float = 0.4 * float(f.battle.tile_px)
	if tgt.is_empty() or f.battle.target_dist(f, tgt) <= arrive or _retreat_turns >= int(extras["timeout_turns"]):
		_retreating = false
		_retreated = true
		return false
	_retreat_turns += 1
	await _walk_to(tgt, arrive)
	if not f.dead and f.battle.target_dist(f, tgt) <= arrive:
		_retreating = false
		_retreated = true
	return true


## Walk toward a target, one tile at a time, up to the tiles per turn from speed. Returns the
## number of tiles walked. The unit stops when it is within arrive_px or no step helps.
func _walk_to(tgt: Dictionary, arrive_px: float) -> int:
	var f: Fighter = fighter
	var walked: int = 0
	for i in range(Data.move_tiles(f.form_id)):
		if f.dead or _near(tgt, arrive_px):
			break
		var d: Vector2i = f.battle.plan_step(f, tgt, arrive_px)
		if d == Vector2i.ZERO or not await f.battle.step_unit(f, d):
			break
		walked += 1
	return walked


## Walk away from a target until it is at least far_px away (up to the tiles per turn).
func _walk_away(tgt: Dictionary, far_px: float) -> int:
	var f: Fighter = fighter
	var walked: int = 0
	for i in range(Data.move_tiles(f.form_id)):
		if f.dead or f.battle.target_dist(f, tgt) >= far_px:
			break
		var d: Vector2i = f.battle.step_away(f, tgt)
		if d == Vector2i.ZERO or not await f.battle.step_unit(f, d):
			break
		walked += 1
	return walked


## "By priority list": the first target in the preset's list that resolves and that the option allows.
func _resolve_priority(odef: Dictionary, range_px: float) -> Dictionary:
	for tid in preset.get("target_priorities", []):
		if (odef.get("allowed_targets", []) as Array).has(tid):
			var found: Dictionary = fighter.battle.resolve_target(fighter, str(tid), range_px)
			if not found.is_empty():
				return found
	return {}


# ------------------------------------------------------------------ one action

## Returns "done", "instant" (a morph: the turn goes on), "running" (the action goes on next turn), "blocked" (on_blocked applies) or
## "skip" (the form cannot use it). Move then act: the unit walks toward the target first.
func _run(act: Dictionary) -> String:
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
		if str(act.get("target", "")) == str(Data.proto["preset_extras"]["target_priorities"]["token"]):
			tgt = _resolve_priority(odef, range_px)
		else:
			tgt = f.battle.resolve_target(f, str(act.get("target", "")), range_px)
		if tgt.is_empty():
			return "blocked"
	if not _condition_ok(str(act.get("when", "always")), act, tgt, range_px):
		return "blocked"

	var tile: float = float(f.battle.tile_px)
	var ai: Dictionary = Data.proto["ai"]
	var timeout: int = int(ai["action_timeout_turns"])
	match option:
		"basic_attack", "skill_1", "skill_2", "ultimate":
			if not f.slot_ready(option):
				return "blocked"
			var target_fighter: Fighter = tgt.get("fighter") as Fighter
			var skill: Dictionary = f.slots[option]
			var needs_reach: bool = str(skill.get("type", "")) == "attack" and target_fighter != null
			if needs_reach and f.battle.unit_dist(f, target_fighter) > f.skill_range_px(skill):
				var walked: int = await _walk_to(tgt, f.skill_range_px(skill))
				if f.dead:
					return "done"
				if f.battle.unit_dist(f, target_fighter) > f.skill_range_px(skill):
					# Not there yet. Keep walking next turn, unless it never gets closer.
					return "running" if walked > 0 and action_turns + 1 < timeout else "blocked"
			if not f.use_skill(option, target_fighter):
				return "blocked"
			if f.dash_cells > 0:
				await f.run_dash()
			return "done"
		"move_toward":
			var arrive: float = float(ai["arrive_tiles"]) * tile
			if action_turns >= timeout:
				return "done"
			await _walk_to(tgt, arrive)
			return "done" if _near(tgt, arrive) else "running"
		"move_away":
			var far_px: float = float(ai["range_tiles_by_preset_range"]["far"]) * tile
			if action_turns >= timeout:
				return "done"
			var away_walked: int = await _walk_away(tgt, far_px)
			if away_walked == 0 or f.battle.target_dist(f, tgt) >= far_px:
				return "done"    # far enough, or cornered: nothing farther to step to
			return "running"
		"move_to_position":
			if action_turns >= timeout:
				return "done"
			await _walk_to(tgt, 0.4 * tile)
			return "done" if _near(tgt, 0.4 * tile) else "running"
		"use_interactable":
			var use_px: float = float(Data.proto["use_range_tiles"]) * tile
			if f.battle.target_dist(f, tgt) > use_px:
				if action_turns >= timeout:
					return "done"
				await _walk_to(tgt, use_px)
				if f.dead:
					return "done"
			if f.battle.target_dist(f, tgt) <= use_px:
				var it: Dictionary = tgt.get("interactable", {})
				return "done" if f.battle.use_interactable(f, it) else "blocked"
			return "running"
		"guard":
			_face_nearest_enemy()
			f.start_guard()
			return "done"
		"hold_position":
			_face_nearest_enemy()
			return "done"
		"morph":
			return "instant" if f.try_morph(str(act.get("form", ""))) else "blocked"
		"switch_preset":
			var new_id: String = str(act.get("preset", ""))
			if new_id == "" or new_id == f.preset_id:
				return "blocked"
			set_preset(new_id)
			return "done"
	return "blocked"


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


## No action was possible. Keep the distance the preset prefers (close, mid, far).
func _default_positioning() -> void:
	var f: Fighter = fighter
	var tgt: Dictionary = f.battle.resolve_target(f, "nearest_enemy", 0.0)
	if tgt.is_empty():
		return
	var tile: float = float(f.battle.tile_px)
	var pref: float = float(Data.proto["ai"]["range_tiles_by_preset_range"].get(str(preset.get("range", "close")), 1.2)) * tile
	var dist: float = f.battle.target_dist(f, tgt)
	if dist > pref * 1.15:
		await _walk_to(tgt, pref)
	elif dist < pref * 0.7 and str(preset.get("range", "close")) != "close":
		await _walk_away(tgt, pref)
	else:
		_face_nearest_enemy()
