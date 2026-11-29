class_name FxLayer
extends Node2D
## Short visual effects on top of the fighters: expanding rings (morph, explosion).

var rings: Array = []   # {pos, t, dur, radius, color}


func _init() -> void:
	z_index = 50


func add_ring(pos: Vector2, dur: float, radius: float, color: Color) -> void:
	rings.append({"pos": pos, "t": 0.0, "dur": maxf(dur, 0.05), "radius": radius, "color": color})


func clear() -> void:
	rings.clear()
	for child in get_children():
		child.queue_free()


func _process(delta: float) -> void:
	for r in rings:
		r["t"] = float(r["t"]) + delta
	rings = rings.filter(func(r: Dictionary) -> bool: return float(r["t"]) < float(r["dur"]))
	queue_redraw()


func _draw() -> void:
	for r in rings:
		var k: float = float(r["t"]) / float(r["dur"])
		var col: Color = r["color"]
		col.a = 1.0 - k
		draw_arc(r["pos"] + Vector2(0, -16), float(r["radius"]) * (0.3 + 0.7 * k), 0.0, TAU, 32, col, 3.0)
