class_name Fighter
extends Node2D
## One fighter on the battle map (the player or an enemy).
## Health and Spirit belong to the fighter, not to the form. A morph swaps the form,
## the skills and the sprite set only (docs/DESIGN.md, player-level pools).

signal died(fighter: Fighter)

var battle: Node = null
var side: String = "player"
var is_auto: bool = false

var form_id: String = ""
var form: Dictionary = {}
var slots: Dictionary = {}          # slot name -> skill dict
var max_hp: float = 1.0
var hp: float = 1.0
var max_spirit: float = 0.0
var spirit: float = 0.0
var spirit_regen: float = 0.0

var facing: Vector2 = Vector2.DOWN
var move_input: Vector2 = Vector2.ZERO
var cell: Vector2i = Vector2i.ZERO      # top left tile of the footprint
var size: Vector2i = Vector2i.ONE       # footprint in tiles (wide x tall), from the form's base
var _pending_morph: String = ""
var step_time_s: float = 0.3
var stepping: bool = false
var step_to: Vector2i = Vector2i.ZERO   # the top left tile of the footprint after the step
var _step_from_pos: Vector2 = Vector2.ZERO
var _step_t: float = 0.0
var _step_dur: float = 0.3
var _last_axis: int = 0                 # 0 = horizontal, 1 = vertical (for diagonal input)

var cooldowns: Dictionary = {}      # skill id -> seconds left. Keeps running while the form is off.
var morph_cd: float = 0.0
var morph_cd_total: float = 7.0
var buffs: Array = []               # {stat, value, t}
var guard_t: float = 0.0
var attack_t: float = 0.0
var hurt_t: float = 0.0
var dash_cells: int = 0
var dead: bool = false

var runner: PresetRunner = null
var preset_id: String = ""

var sprite: AnimatedSprite2D = null
var _cur_anim: String = ""
var _override_clip: String = ""
var _override_t: float = 0.0
var _moving: bool = false
var _bar_y: float = -70.0

const DIR_NAMES: Array = ["right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"]


func setup(p_battle: Node, p_side: String, start_form: String, health: float, spirit_max: float, spirit_regen_per_s: float) -> void:
	battle = p_battle
	side = p_side
	max_hp = health
	hp = health
	max_spirit = spirit_max
	spirit = spirit_max
	spirit_regen = spirit_regen_per_s
	morph_cd_total = Data.morph_cooldown()
	set_form(start_form)


## Swap the form: skills, sprite set, speed. Health and Spirit stay as they are.
func set_form(id: String) -> void:
	form_id = id
	form = Data.form(id)
	var fdata: Dictionary = Data.proto.get("forms", {}).get(id, {})
	size = Data.footprint_tiles(id)
	step_time_s = float(fdata.get("step_time_s", Data.proto["movement"]["step_time_s"]))
	slots.clear()
	var slot_names: Array = Data.proto["combat"]["skill_slots"]
	var skill_ids: Array = form.get("skills", [])
	for i in range(mini(slot_names.size(), skill_ids.size())):
		slots[slot_names[i]] = Data.skill(skill_ids[i])
	_make_sprite(str(fdata.get("scene", "")))


func _make_sprite(scene_path: String) -> void:
	if sprite != null:
		sprite.queue_free()
		sprite = null
	_cur_anim = ""
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		push_warning("Fighter: missing sprite scene %s" % scene_path)
		return
	var packed: PackedScene = load(scene_path)
	sprite = packed.instantiate() as AnimatedSprite2D
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sc: float = float(Data.proto.get("forms", {}).get(form_id, {}).get("sprite_scale", 1.0))
	sprite.scale = Vector2(sc, sc)
	add_child(sprite)
	var frames: SpriteFrames = sprite.sprite_frames
	if frames != null and frames.has_animation("idle_down"):
		var tex: Texture2D = frames.get_frame_texture("idle_down", 0)
		if tex != null:
			_bar_y = sprite.offset.y - tex.get_height() / 2.0 - 2.0


# ---------------------------------------------------------------- per frame

func _physics_process(delta: float) -> void:
	if battle == null or battle.over:
		_update_anim()
		return
	for sid in cooldowns.keys():
		cooldowns[sid] = maxf(0.0, float(cooldowns[sid]) - delta)
	morph_cd = maxf(0.0, morph_cd - delta)
	guard_t = maxf(0.0, guard_t - delta)
	attack_t = maxf(0.0, attack_t - delta)
	hurt_t = maxf(0.0, hurt_t - delta)
	_override_t = maxf(0.0, _override_t - delta)
	for b in buffs:
		b["t"] = float(b["t"]) - delta
	buffs = buffs.filter(func(b: Dictionary) -> bool: return float(b["t"]) > 0.0)
	if not dead:
		spirit = minf(max_spirit, spirit + spirit_regen * delta)

	_moving = false
	if not dead:
		_move_tick(delta)
		_moving = stepping
	_update_anim()
	queue_redraw()


# ---------------------------------------------------------------- grid movement
# A unit moves one tile at a time. It reserves the target tile when the step starts and
# releases the old tile when the step ends. Two units can never hold one tile.

## Tiles the footprint covers when its top left tile is "anchor".
func tiles_at(anchor: Vector2i) -> Array:
	return battle.tiles_of(anchor, size)


## Tiles this unit holds now: its footprint, plus the next footprint while it steps.
func held_tiles() -> Array:
	var out: Array = tiles_at(cell)
	if stepping:
		for t in tiles_at(step_to):
			if not out.has(t):
				out.append(t)
	return out


## Put the unit on the map (battle start). Returns false when its tiles are not free.
func place(anchor: Vector2i) -> bool:
	if not battle.can_place(self, anchor, size):
		return false
	if not battle.occupancy.reserve_all(tiles_at(anchor), get_instance_id()):
		return false
	cell = anchor
	position = battle.foot_pos(cell, size)
	stepping = false
	return true


## Start a one tile step of the whole footprint. All new tiles must be free.
## The new tiles are reserved now. The old tiles are released on arrival.
func try_start_step(dir: Vector2i, duration: float = -1.0) -> bool:
	if dead or stepping:
		return false
	if absi(dir.x) + absi(dir.y) != 1:
		return false
	var target: Vector2i = cell + dir
	if not battle.can_place(self, target, size):
		return false
	if not battle.occupancy.reserve_all(tiles_at(target), get_instance_id()):
		return false
	stepping = true
	step_to = target
	_step_from_pos = position
	_step_t = 0.0
	_step_dur = duration if duration > 0.0 else step_time_s
	facing = Vector2(dir)
	_last_axis = 0 if dir.x != 0 else 1
	return true


func _move_tick(delta: float) -> void:
	if stepping:
		_moving = true
		_step_t += delta
		var k: float = clampf(_step_t / _step_dur, 0.0, 1.0)
		position = _step_from_pos.lerp(battle.foot_pos(step_to, size), k)
		if k < 1.0:
			return
		# Arrived: release the tiles the footprint left.
		var new_tiles: Array = tiles_at(step_to)
		var id: int = get_instance_id()
		for t in tiles_at(cell):
			if not new_tiles.has(t):
				battle.occupancy.release(t, id)
		cell = step_to
		position = battle.foot_pos(cell, size)
		stepping = false
		battle.on_unit_arrived(self)
		if _pending_morph != "":
			var pending: String = _pending_morph
			_pending_morph = ""
			_do_morph(pending)
	if attack_t > 0.0:
		return
	if dash_cells > 0:
		var along: Vector2i = Vector2i(signi(roundi(facing.x)), 0)
		if absf(facing.y) > absf(facing.x):
			along = Vector2i(0, signi(roundi(facing.y)))
		if along != Vector2i.ZERO and try_start_step(along, float(Data.proto["movement"]["dash_step_time_s"])):
			dash_cells -= 1
		else:
			dash_cells = 0
		return
	for dir in _step_dirs(move_input):
		if try_start_step(dir):
			return


## Tile directions to try for an input vector, best first. Never diagonal.
func _step_dirs(v: Vector2) -> Array:
	var out: Array = []
	var ax: float = absf(v.x)
	var ay: float = absf(v.y)
	if ax < 0.05 and ay < 0.05:
		return out
	var h: Vector2i = Vector2i(1 if v.x > 0.0 else -1, 0)
	var vt: Vector2i = Vector2i(0, 1 if v.y > 0.0 else -1)
	var first_horizontal: bool = ax > ay
	if is_equal_approx(ax, ay):
		first_horizontal = _last_axis == 1     # alternate axes on a diagonal
	if first_horizontal:
		out.append(h)
		if ay > 0.3:
			out.append(vt)
	else:
		out.append(vt)
		if ax > 0.3:
			out.append(h)
	return out


func release_tiles() -> void:
	battle.occupancy.release_all(held_tiles(), get_instance_id())
	stepping = false


func _dir_name() -> String:
	var idx: int = int(roundf(facing.angle() / (PI / 4.0)))
	return DIR_NAMES[posmod(idx, 8)]


func _update_anim() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var clip: String = "idle"
	if dead:
		clip = "death"
	elif _override_t > 0.0:
		clip = _override_clip
	elif _moving:
		clip = "walk"
	var anim: String = "%s_%s" % [clip, _dir_name()]
	if anim == _cur_anim:
		return
	if not sprite.sprite_frames.has_animation(anim):
		return
	_cur_anim = anim
	sprite.play(anim)


func _play_once(clip: String, seconds: float) -> void:
	_override_clip = clip
	_override_t = seconds
	_cur_anim = ""


# ---------------------------------------------------------------- stats and effects

func damage_mult() -> float:
	var m: float = 1.0
	for b in buffs:
		if b["stat"] == "damage_mult":
			m *= float(b["value"])
	return m


func hp_pct() -> float:
	return hp / maxf(max_hp, 0.001) * 100.0


func take_damage(amount: float, _source: Fighter = null) -> void:
	if dead or amount <= 0.0:
		return
	var final_amount: float = amount
	if guard_t > 0.0:
		final_amount *= float(Data.proto["combat"]["guard"]["damage_mult"])
	hp = maxf(0.0, hp - final_amount)
	hurt_t = float(Data.proto["combat"]["hurt_flash_s"])
	battle.float_text(position + Vector2(0, _bar_y), str(int(roundf(final_amount))), Color(1.0, 0.45, 0.4))
	if sprite != null:
		sprite.modulate = Color(2.2, 2.2, 2.2)
		var tw: Tween = create_tween()
		tw.tween_property(sprite, "modulate", Color(1, 1, 1), hurt_t)
	if hp <= 0.0:
		dead = true
		release_tiles()
		move_input = Vector2.ZERO
		_cur_anim = ""
		died.emit(self)
	else:
		_play_once("hit", 0.3)


func heal(amount: float) -> void:
	if dead:
		return
	hp = minf(max_hp, hp + amount)
	battle.float_text(position + Vector2(0, _bar_y), "+%d" % int(roundf(amount)), Color(0.5, 1.0, 0.6))


func start_guard() -> void:
	guard_t = float(Data.proto["combat"]["guard"]["duration_s"])


# ---------------------------------------------------------------- skills

func skill_range_px(skill: Dictionary) -> float:
	var combat: Dictionary = Data.proto["combat"]
	var by_skill: Dictionary = combat.get("range_tiles_by_skill", {})
	var tiles: float = 0.0
	if by_skill.has(skill.get("id", "")):
		tiles = float(by_skill[skill["id"]])
	else:
		tiles = float(combat["range_tiles_by_skill_type"].get(skill.get("type", ""), 0.0))
	return tiles * float(battle.tile_px)


func slot_ready(slot: String) -> bool:
	if not slots.has(slot):
		return false
	var skill: Dictionary = slots[slot]
	return float(cooldowns.get(skill["id"], 0.0)) <= 0.0 and spirit >= float(skill.get("cost", 0))


## Use the skill in a slot. Returns false when it cannot run now (cooldown, cost, range).
func use_skill(slot: String, target: Fighter) -> bool:
	if dead or attack_t > 0.0 or not slots.has(slot):
		return false
	var skill: Dictionary = slots[slot]
	if not slot_ready(slot):
		return false
	var stype: String = str(skill.get("type", ""))
	if stype == "attack":
		if target == null or target.dead or target.side == side:
			return false        # an attack only hits the other side
		if battle.unit_dist(self, target) > skill_range_px(skill):
			return false
	spirit -= float(skill.get("cost", 0))
	cooldowns[skill["id"]] = float(skill.get("cooldown", 0))
	if target != null and target != self:
		var to: Vector2 = target.position - position
		if to.length() > 1.0:
			facing = to.normalized()
	var lock: float = float(Data.proto["combat"]["attack_lock_s"])
	if stype == "attack":
		attack_t = lock
		_play_once(str(Data.proto["combat"]["attack_anim"]), lock)
		var delay: float = float(Data.proto["combat"]["hit_delay_s"])
		get_tree().create_timer(delay).timeout.connect(_resolve_attack.bind(skill, target))
	else:
		_apply_effects(skill, target)
	return true


func _resolve_attack(skill: Dictionary, target: Fighter) -> void:
	if dead or battle.over or not is_instance_valid(target) or target.dead:
		return
	# A little slack, so a target that stepped back a few pixels is still hit.
	if battle.unit_dist(self, target) > skill_range_px(skill) * 1.3:
		return
	_apply_effects(skill, target)


func _apply_effects(skill: Dictionary, target: Fighter) -> void:
	var stype: String = str(skill.get("type", ""))
	for eff in skill.get("effects", []):
		var amount: float = float(eff.get("amount", 0))
		match str(eff.get("kind", "")):
			"damage":
				if target != null:
					target.take_damage(amount * damage_mult(), self)
			"heal":
				var who: Fighter = self
				if target != null and target.side == side:
					who = target
				who.heal(amount)
			"push":
				if stype == "move":
					dash_cells += maxi(1, roundi(amount * float(Data.proto["combat"]["push_tiles_per_amount"])))
			"status":
				var map: Dictionary = Data.proto["combat"].get("status_effects", {})
				if map.has(stype):
					buffs.append({"stat": map[stype]["stat"], "value": map[stype]["value"], "t": amount})
					battle.float_text(position + Vector2(0, _bar_y), str(skill.get("name", "Buff")), Color(1.0, 0.9, 0.4))
			_:
				push_warning("Fighter: effect kind '%s' is not handled" % str(eff.get("kind", "")))


# ---------------------------------------------------------------- morph

func morph_ready() -> bool:
	return morph_cd <= 0.0 and not dead


func try_morph(new_form: String) -> bool:
	if not morph_ready() or new_form == form_id:
		return false
	if stepping:
		# The footprint is mid-step. Morph when the step ends.
		_pending_morph = new_form
		return true
	return _do_morph(new_form)


## Morph needs room: the new footprint must fit on free tiles around the old feet tile.
func _do_morph(new_form: String) -> bool:
	if dead:
		return false
	var new_size: Vector2i = Data.footprint_tiles(new_form)
	var anchor: Vector2i = battle.find_anchor(self, new_size)
	if anchor.x < 0:
		battle.float_text(position + Vector2(0, _bar_y), "No room to morph", Color(0.9, 0.9, 0.9))
		return false
	var id: int = get_instance_id()
	battle.occupancy.release_all(tiles_at(cell), id)
	morph_cd = morph_cd_total
	set_form(new_form)
	cell = anchor
	battle.occupancy.reserve_all(tiles_at(cell), id)
	position = battle.foot_pos(cell, size)
	# Morph rules: current action cancelled, loop restarts. Health, Spirit, statuses stay.
	if runner != null:
		runner.on_form_changed()
	dash_cells = 0
	attack_t = 0.0
	_play_effect()
	return true


func _play_effect() -> void:
	var secs: float = float(Data.proto["combat"]["morph_effect_s"])
	battle.add_ring(position, secs, 48.0, Color(1.0, 1.0, 1.0))
	if sprite == null:
		return
	sprite.scale = Vector2(1.3, 1.3)
	sprite.modulate = Color(3.0, 3.0, 3.0)
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(sprite, "scale", Vector2.ONE, secs)
	tw.tween_property(sprite, "modulate", Color(1, 1, 1), secs)


# ---------------------------------------------------------------- draw (health bar over the head)

func _draw() -> void:
	if dead:
		return
	var w: float = 40.0
	var top: Vector2 = Vector2(-w / 2.0, _bar_y - 6.0)
	draw_rect(Rect2(top, Vector2(w, 4.0)), Color(0, 0, 0, 0.7))
	var col: Color = Color(0.35, 0.85, 0.4) if side == "player" else Color(0.9, 0.3, 0.3)
	draw_rect(Rect2(top, Vector2(w * hp / maxf(max_hp, 0.001), 4.0)), col)
	if guard_t > 0.0:
		draw_arc(Vector2(0, -20), 22.0, 0.0, TAU, 24, Color(0.5, 0.8, 1.0, 0.9), 2.0)
