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
var radius_px: float = 19.0
var speed_px: float = 192.0

var cooldowns: Dictionary = {}      # skill id -> seconds left. Keeps running while the form is off.
var morph_cd: float = 0.0
var morph_cd_total: float = 7.0
var buffs: Array = []               # {stat, value, t}
var guard_t: float = 0.0
var attack_t: float = 0.0
var hurt_t: float = 0.0
var dash_left: float = 0.0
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
	var tile: float = battle.tile_px
	var fdata: Dictionary = Data.proto.get("forms", {}).get(id, {})
	speed_px = float(fdata.get("move_speed_tiles_per_s", 3.0)) * tile
	radius_px = float(fdata.get("radius_tiles", 0.3)) * tile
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
		if dash_left > 0.0:
			var step: float = minf(dash_left, float(Data.proto["combat"]["dash_speed_px_per_s"]) * delta)
			var moved: float = _try_move(facing * step)
			dash_left -= maxf(step, 0.0) if moved > 0.0 else dash_left
		elif attack_t <= 0.0:
			var dir: Vector2 = move_input.limit_length(1.0)
			if dir.length() > 0.05:
				facing = dir.normalized()
				_try_move(dir * speed_px * delta)
				_moving = true
	_update_anim()
	queue_redraw()


## Move with simple axis-separated collision. Returns the distance moved.
func _try_move(step: Vector2) -> float:
	var start: Vector2 = position
	var nx: Vector2 = position + Vector2(step.x, 0.0)
	if battle.can_stand(self, nx):
		position = nx
	var ny: Vector2 = position + Vector2(0.0, step.y)
	if battle.can_stand(self, ny):
		position = ny
	return position.distance_to(start)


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
		if target == null or target.dead:
			return false
		if position.distance_to(target.position) > skill_range_px(skill):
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
	if position.distance_to(target.position) > skill_range_px(skill) * 1.3:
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
					dash_left += amount * float(Data.proto["combat"]["push_tiles_per_amount"]) * float(battle.tile_px)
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
	morph_cd = morph_cd_total
	set_form(new_form)
	# Morph rules: current action cancelled, loop restarts. Health, Spirit, statuses stay.
	if runner != null:
		runner.reset()
	dash_left = 0.0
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
