extends Node
## Grid movement tests: one tile, one unit, for 1x1, 1x2 (tall) and 2x1 (long) footprints.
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

	_check(Data.footprint_tiles("form.human") == Vector2i(1, 2), "footprint from data: human is tall 1x2")
	_check(Data.footprint_tiles("form.wolf") == Vector2i(2, 1), "footprint from data: wolf is long 2x1")
	_check(Data.footprint_tiles("form.hawk") == Vector2i(1, 1), "footprint from data: hawk is standard 1x1")

	# Two single tile units into the same tile.
	var p: Array = _setup(b, "form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(6, 2))
	var first: bool = p[0].try_start_step(Vector2i.RIGHT)
	var second: bool = p[1].try_start_step(Vector2i.LEFT)
	_check(first and not second, "two 1x1 units cannot enter one tile (first wins, second is refused)")

	# A tall 1x2 blocks a 1x1 from every side. The blocker covers (5,2) and (5,3).
	p = _setup(b, "form.hawk", Vector2i(4, 3), "form.human", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.RIGHT), "tall 1x2 blocks: step into its lower tile from the left")
	p = _setup(b, "form.hawk", Vector2i(4, 2), "form.human", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.RIGHT), "tall 1x2 blocks: step into its upper tile from the left")
	p = _setup(b, "form.hawk", Vector2i(5, 1), "form.human", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.DOWN), "tall 1x2 blocks: step into its top from above")
	p = _setup(b, "form.hawk", Vector2i(5, 4), "form.human", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.UP), "tall 1x2 blocks: step into its bottom from below")
	p = _setup(b, "form.hawk", Vector2i(4, 3), "form.human", Vector2i(5, 2))
	_check(p[0].try_start_step(Vector2i.DOWN), "control: a 1x1 can step to a free tile next to the tall unit")

	# A long 2x1 blocks a 1x1 from every side. The blocker covers (5,2) and (6,2).
	p = _setup(b, "form.hawk", Vector2i(5, 1), "form.wolf", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.DOWN), "long 2x1 blocks: step into its left tile from above")
	p = _setup(b, "form.hawk", Vector2i(6, 3), "form.wolf", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.UP), "long 2x1 blocks: step into its right tile from below")
	p = _setup(b, "form.hawk", Vector2i(7, 2), "form.wolf", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.LEFT), "long 2x1 blocks: step into its right tile from the right")
	p = _setup(b, "form.hawk", Vector2i(4, 2), "form.wolf", Vector2i(5, 2))
	_check(not p[0].try_start_step(Vector2i.RIGHT), "long 2x1 blocks: step into its left tile from the left")

	# The whole footprint moves, and every new tile must be free.
	p = _setup(b, "form.hawk", Vector2i(7, 2), "form.wolf", Vector2i(5, 2))
	_check(not p[1].try_start_step(Vector2i.RIGHT), "long 2x1 cannot step right when a unit holds its next tile")
	_check(b.occupancy.held_cells().size() == 3, "a refused step reserves nothing (3 tiles held: 2 wolf + 1 hawk)")
	p = _setup(b, "form.hawk", Vector2i(0, 0), "form.wolf", Vector2i(5, 2))
	_check(p[1].try_start_step(Vector2i.RIGHT), "long 2x1 steps right when the next tile is free")
	_check(b.occupancy.held_cells().size() == 4, "while stepping, the long unit holds 3 tiles (+1 hawk)")
	await get_tree().create_timer(0.5).timeout
	_check(b.occupancy.held_cells().size() == 3, "after the step, the long unit holds 2 tiles again (+1 hawk)")
	_check(not b.occupancy.is_free(Vector2i(7, 2)) and b.occupancy.is_free(Vector2i(5, 2)), "the old tile is released and the new tile is held")

	p = _setup(b, "form.hawk", Vector2i(0, 0), "form.human", Vector2i(5, 2))
	_check(p[1].try_start_step(Vector2i.DOWN), "tall 1x2 steps down when the next tile is free")
	await get_tree().create_timer(0.5).timeout
	_check(p[1].cell == Vector2i(5, 3), "tall unit arrived at its new anchor tile")

	# A unit cannot step onto an obstacle.
	b._blocked[Vector2i(5, 2)] = true
	p = _setup(b, "form.hawk", Vector2i(4, 2), "form.hawk", Vector2i(9, 5))
	_check(not p[0].try_start_step(Vector2i.RIGHT), "a unit cannot step onto an obstacle tile")
	b._blocked.clear()

	# Morph needs room for the new footprint.
	p = _setup(b, "form.hawk", Vector2i(5, 5), "form.hawk", Vector2i(0, 0))
	_check(b.find_anchor(p[0], Vector2i(1, 2)) == Vector2i(5, 4), "morph: a tall form grows upward from the feet tile")
	p = _setup(b, "form.hawk", Vector2i(5, 5), "form.hawk", Vector2i(5, 4))
	_check(b.find_anchor(p[0], Vector2i(1, 2)).x < 0, "morph: no room when the tile above is held")

	# Input path: synthetic key events go through the same function as real keys.
	b.new_battle(11)
	b.start_fight()
	var before: bool = b.debug_grid
	b._unhandled_key_input(_key(KEY_G))
	_check(b.debug_grid != before, "key G toggles the grid debug overlay")
	_check(b.player.form_id == "form.human" and b.player.size == Vector2i(1, 2), "the player starts as the tall human")
	b._unhandled_key_input(_key(KEY_Q))
	_check(b.player.form_id == "form.human" and b.pending_morph == "form.wolf", "key Q queues the morph, it does not start at once")
	b.apply_pending()
	_check(b.player.form_id == "form.wolf" and b.player.size == Vector2i(2, 1), "the queued morph starts at the player's next turn: the long wolf")
	_check(b.occupancy.held_cells().size() == 4, "after the morph the player holds 2 tiles (+2 enemy tiles)")
	_check(b.player.morph_cd > 6.0, "the morph cooldown starts at about 7 s (from data/morph_rules.json)")
	b._unhandled_key_input(_key(KEY_Q))
	b.apply_pending()
	_check(b.player.form_id == "form.wolf" and b.pending_morph != "", "a morph during the cooldown waits in the queue")
	b.player.morph_cd = 0.0
	b.apply_pending()
	_check(b.player.form_id == "form.hawk" and b.player.size == Vector2i(1, 1), "morph to the 1x1 hawk when the cooldown is over")
	b.queue_free()


func _key(code: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = true
	return ev
