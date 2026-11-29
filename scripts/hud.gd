extends Control
## The HUD: player Health and Spirit, the morph cooldown ring, skill cooldowns, preset and
## result text. It only reads the battle state.

var battle: Node = null
var banner_only: bool = false   # true: draw the result banner only (on a layer above the fighters)

const COL_BG: Color = Color(0, 0, 0, 0.55)


func _process(_delta: float) -> void:
	queue_redraw()


func _text(pos: Vector2, text: String, size: int = 12, col: Color = Color(1, 1, 1)) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw() -> void:
	if battle == null or battle.player == null:
		return
	var p: Fighter = battle.player
	var view: Vector2 = get_viewport_rect().size
	if banner_only:
		_banner(view)
		return

	draw_rect(Rect2(0, 0, view.x, 76), Color(0.05, 0.06, 0.09))
	draw_rect(Rect2(0, 76, view.x, 2), Color(0, 0, 0, 0.5))

	# Health and Spirit (player-level pools: they do not change on morph)
	_bar(Vector2(12, 14), Vector2(200, 16), p.hp / maxf(p.max_hp, 0.001), Color(0.85, 0.25, 0.3), "HEALTH  %d / %d" % [int(ceilf(p.hp)), int(p.max_hp)])
	_bar(Vector2(12, 38), Vector2(200, 12), p.spirit / maxf(p.max_spirit, 0.001), Color(0.3, 0.55, 0.95), "SPIRIT  %d / %d" % [int(p.spirit), int(p.max_spirit)])

	# Morph cooldown ring
	var c: Vector2 = Vector2(252, 38)
	draw_circle(c, 24.0, COL_BG)
	var frac: float = 1.0 - p.morph_cd / maxf(p.morph_cd_total, 0.001)
	var is_ready: bool = p.morph_cd <= 0.0
	var ring_col: Color = Color(0.45, 0.95, 0.55) if is_ready else Color(1.0, 0.7, 0.25)
	draw_arc(c, 20.0, 0.0, TAU, 32, Color(1, 1, 1, 0.12), 4.0)
	draw_arc(c, 20.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 32, ring_col, 4.0)
	_text(c + Vector2(-5, 5), "Q" if is_ready else "%.0f" % ceilf(p.morph_cd), 14, ring_col)
	_text(Vector2(224, 72), str(p.form.get("name", "")), 11, Color(1, 1, 1, 0.85))

	# Skill slots of the current form
	var x: float = 300.0
	for slot in ["basic_attack", "skill_1", "skill_2", "ultimate"]:
		if not p.slots.has(slot):
			continue
		var skill: Dictionary = p.slots[slot]
		var cd: float = float(p.cooldowns.get(skill["id"], 0.0))
		var total: float = maxf(float(skill.get("cooldown", 0.0)), 0.001)
		draw_rect(Rect2(x, 12, 104, 38), COL_BG)
		draw_rect(Rect2(x, 12, 104, 38), Color(1, 1, 1, 0.2), false, 1.0)
		if cd > 0.0:
			draw_rect(Rect2(x, 12, 104.0 * clampf(cd / total, 0.0, 1.0), 38), Color(0, 0, 0, 0.55))
		_text(Vector2(x + 5, 27), str(skill.get("name", "")), 11)
		_text(Vector2(x + 5, 44), "ready" if cd <= 0.0 else "%.0f s" % ceilf(cd), 11, Color(0.6, 1, 0.6) if cd <= 0.0 else Color(1, 0.75, 0.4))
		x += 108.0

	# Preset and mode
	var pname: String = str(p.runner.preset.get("name", "")) if p.runner != null else ""
	var mode: String = "Round %d" % battle.round_no
	if battle.active != null:
		mode += "   Turn: %s" % str(battle.active.form.get("name", ""))
	var names: Array = []
	var list: Array = Data.proto["player"]["presets"]
	for i in range(list.size()):
		names.append("%d %s" % [i + 1, str(Data.preset(list[i]).get("name", ""))])
	_text(Vector2(300, 62), "Preset: %s   %s" % [pname, mode], 11, Color(0.8, 0.9, 1.0))
	_text(Vector2(300, 74), "[%s]" % ", ".join(names), 10, Color(0.8, 0.9, 1.0, 0.6))
	var queued: String = ""
	if not battle.pending_preset.is_empty():
		queued += "preset %s  " % str(battle.pending_preset.get("name", ""))
	if battle.pending_morph != "":
		queued += "morph %s  " % str(Data.form(battle.pending_morph).get("name", ""))
	if queued != "":
		_text(Vector2(8, 50), "Next turn: " + queued, 10, Color(1, 0.9, 0.5))
	if p.runner != null:
		_text(Vector2(8, 62), "Action: " + p.runner.current_label(), 10, Color(1, 1, 1, 0.7))
	if not battle.enemies.is_empty():
		var e: Fighter = battle.enemies[0]
		var ename: String = str(e.runner.preset.get("name", "")) if e.runner != null else ""
		_text(Vector2(8, 74), "Enemy %s: %s" % [ename, e.runner.current_label()], 10, Color(1, 0.7, 0.7, 0.8))

	# Footer
	var controls: Dictionary = Data.proto.get("controls", {})
	_text(Vector2(8, view.y - 30), "Morph: %s   Preset: %s   Builder: %s" % [controls.get("morph", ""), controls.get("preset", ""), controls.get("builder", "")], 11, Color(1, 1, 1, 0.6))
	_text(Vector2(view.x - 250, view.y - 30), "Order: " + battle.turn_order_text(), 11, Color(1, 1, 1, 0.6))
	_text(Vector2(8, view.y - 14), "Seed %d   R: new battle   G: grid debug overlay" % battle.seed_value, 11, Color(1, 1, 1, 0.6))



func _banner(view: Vector2) -> void:
	if battle.over:
		draw_rect(Rect2(0, view.y / 2.0 - 40, view.x, 80), Color(0, 0, 0, 0.7))
		var win: bool = battle.result == "VICTORY"
		draw_string(ThemeDB.fallback_font, Vector2(0, view.y / 2.0 + 6), battle.result, HORIZONTAL_ALIGNMENT_CENTER, view.x, 36, Color(0.5, 1, 0.6) if win else Color(1, 0.45, 0.45))
		draw_string(ThemeDB.fallback_font, Vector2(0, view.y / 2.0 + 30), "Press R for a new battle", HORIZONTAL_ALIGNMENT_CENTER, view.x, 14, Color(1, 1, 1, 0.85))


func _bar(pos: Vector2, bar_size: Vector2, frac: float, col: Color, label: String) -> void:
	draw_rect(Rect2(pos, bar_size), COL_BG)
	draw_rect(Rect2(pos, Vector2(bar_size.x * clampf(frac, 0.0, 1.0), bar_size.y)), col)
	draw_rect(Rect2(pos, bar_size), Color(1, 1, 1, 0.25), false, 1.0)
	_text(pos + Vector2(4, bar_size.y - 3), label, 10)
