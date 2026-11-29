extends Node
## Grid movement tests: one tile, one unit. Every unit is 1x1 (Ziyue, 2026-11-29).
## Run as a scene, so the Data autoload exists (needs Godot 4.3+; run once with --import first):
##   godot --headless --path . res://tests/test_grid_movement.tscn
## Exit code 0 means all checks passed.

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("ok    ", label)
	else:
		_fails += 1
		print("FAIL  ", label)


func _ready() -> void:
	# add_child on the root fails while the root is still setting up its children.
	await get_tree().process_frame
	PlayerPresets.path = "user://test_presets.json"
	PlayerPresets.delete_file()
	_test_occupancy()
	await _test_battle()
	print("%d checks, %d failed" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_occupancy() -> void:
	var occ: GridOccupancy = GridOccupancy.new()
	_check(occ.reserve_all([Vector2i(1, 1), Vector2i(1, 2)], 11), "occupancy: unit A reserves a 1x2 footprint")
	_check(not occ.reserve_all([Vector2i(1, 2), Vector2i(1, 3)], 22), "occupancy: unit B cannot take a tile A holds")
	_check(occ.is_free(Vector2i(1, 3), 22), "occupancy: a failed reserve_all keeps nothing (atomic)")
	_check(occ.reserve_all([Vector2i(1, 2)], 11), "occupancy: the same unit can reserve its own tile again")
	occ.release(Vector2i(1, 1), 22)
	_check(occ.owner_of(Vector2i(1, 1)) == 11, "occupancy: another unit cannot release A's tile")
	occ.release_all([Vector2i(1, 1), Vector2i(1, 2)], 11)
	_check(occ.reserve_all([Vector2i(1, 2), Vector2i(1, 3)], 22), "occupancy: B can enter after A releases")


## Clear the map, then put two fighters on exact tiles in the given forms.
func _setup(b: Node, form_a: String, anchor_a: Vector2i, form_b: String, anchor_b: Vector2i) -> Array:
	var a: Fighter = b.player
	var e: Fighter = b.enemies[0]
	a.release_tiles()
	e.release_tiles()
	b.occupancy.clear()
	a.set_form(form_a)
	e.set_form(form_b)
	var ok_a: bool = a.place(anchor_a)
	var ok_b: bool = e.place(anchor_b)
	if not ok_a or not ok_b:
		_check(false, "setup: could not place %s at %s and %s at %s" % [form_a, anchor_a, form_b, anchor_b])
	return [a, e]


func _test_battle() -> void:
	var scene: PackedScene = load("res://scenes/battle.tscn")
	var b: Node = scene.instantiate()
	get_tree().root.add_child(b)
	await get_tree().process_frame
	await get_tree().process_frame
	b.auto_run = false               # no fight loop, only the units' own step animation
	b.new_battle(7)
	b.obstacles.clear()
	b.interactables.clear()
	b._blocked.clear()

	for form_id in ["form.human", "form.wolf", "form.hawk", "form.orc", "form.elf", "form.dwarf", "form.raptor", "form.stone_tortoise", "form.prism_stag", "form.ember_fox", "form.gale_heron"]:
		_check(Data.footprint_tiles(form_id) == Vector2i(1, 1), "footprint from data: %s is 1x1" % form_id)
	_check(Data.load_json("res://data/footprints.json")["classes"].keys() == ["standard"], "the footprint table has one active class: standard")

	# Art: the human uses the modular base (64 x 64). A form with no scene is a plain box.
	var human: Fighter = b.player
	human.set_form("form.human")
	_check(human.sprite != null and human.sprite.sprite_frames.has_animation("idle_down"), "the human loads the modular base sprite with idle_down")
	var tex: Texture2D = human.sprite.sprite_frames.get_frame_texture("idle_down", 0)
	_check(tex.get_width() == 64 and tex.get_height() == 64, "the human frame is 64 x 64")
	for anim in ["idle_down", "idle_down_right", "idle_right", "idle_up_right", "idle_up", "idle_up_left", "idle_left", "idle_down_left"]:
		_check(human.sprite.sprite_frames.has_animation(anim), "the human has %s" % anim)
	human.set_form("form.wolf")
	_check(human.sprite == null, "a form with no scene has no sprite (drawn as a box)")
	human.set_form("form.human")

	# Two units into the same tile.
	var p: Array = _setup(b, "form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(6, 2))
	var first: bool = p[0].try_start_step(Vector2i.RIGHT)
	var second: bool = p[1].try_start_step(Vector2i.LEFT)
	_check(first and not second, "two units cannot enter one tile (first wins, second is refused)")

	# A unit blocks the tile it stands on from every side.
	for case in [[Vector2i(4, 2), Vector2i.RIGHT], [Vector2i(6, 2), Vector2i.LEFT], [Vector2i(5, 1), Vector2i.DOWN], [Vector2i(5, 3), Vector2i.UP]]:
		p = _setup(b, "form.hawk", case[0], "form.human", Vector2i(5, 2))
		_check(not p[0].try_start_step(case[1]), "a unit cannot step into a tile another unit holds (from %s)" % str(case[0]))
	p = _setup(b, "form.hawk", Vector2i(4, 2), "form.human", Vector2i(5, 2))
	_check(p[0].try_start_step(Vector2i.DOWN), "control: a unit can step to a free tile next to another unit")

	# A refused step reserves nothing. A step reserves the new tile at once and frees the old one on arrival.
	p = _setup(b, "form.hawk", Vector2i(6, 2), "form.human", Vector2i(5, 2))
	_check(not p[1].try_start_step(Vector2i.RIGHT), "a unit cannot step right when a unit holds its next tile")
	_check(b.occupancy.held_cells().size() == 2, "a refused step reserves nothing (2 tiles held)")
	p = _setup(b, "form.hawk", Vector2i(0, 0), "form.human", Vector2i(5, 2))
	_check(p[1].try_start_step(Vector2i.RIGHT), "a unit steps right when the next tile is free")
	_check(b.occupancy.held_cells().size() == 3, "while stepping, the unit holds 2 tiles (+1 other unit)")
	await get_tree().create_timer(0.5).timeout
	_check(b.occupancy.held_cells().size() == 2, "after the step, the unit holds 1 tile again (+1 other unit)")
	_check(not b.occupancy.is_free(Vector2i(6, 2)) and b.occupancy.is_free(Vector2i(5, 2)), "the old tile is released and the new tile is held")

	# A unit cannot step onto an obstacle.
	b._blocked[Vector2i(5, 2)] = true
	p = _setup(b, "form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(9, 5))
	_check(not p[0].try_start_step(Vector2i.RIGHT), "a unit cannot step onto an obstacle tile")
	b._blocked.clear()

	# Morph keeps the unit on its tile (1x1 to 1x1) and needs no extra room.
	p = _setup(b, "form.hawk", Vector2i(5, 5), "form.hawk", Vector2i(0, 0))
	_check(b.find_anchor(p[0], Vector2i(1, 1)) == Vector2i(5, 5), "morph: the unit keeps its tile")

	# Input path: synthetic key events go through the same function as real keys.
	b.new_battle(11)
	b.start_fight()
	var before: bool = b.debug_grid
	b._unhandled_key_input(_key(KEY_G))
	_check(b.debug_grid != before, "key G toggles the grid debug overlay")
	_check(b.player.form_id == "form.human" and b.player.size == Vector2i(1, 1), "the player starts as the human, 1x1")
	b._unhandled_key_input(_key(KEY_Q))
	_check(b.player.form_id == "form.wolf" and b.player.size == Vector2i(1, 1), "key Q morphs the human into the wolf at once")
	_check(b.occupancy.held_cells().size() == 2, "after the morph the player holds 1 tile (+1 enemy tile)")
	b._unhandled_key_input(_key(KEY_Q))
	_check(b.player.form_id == "form.wolf", "a second morph in the same round is refused")
	b.round_no += 1
	b._unhandled_key_input(_key(KEY_Q))
	_check(b.player.form_id == "form.hawk" and b.player.size == Vector2i(1, 1), "morph to the 1x1 hawk in a new round")
	b.queue_free()


func _key(code: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	return ev
