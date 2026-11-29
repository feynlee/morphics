class_name GridOccupancy
extends RefCounted
## Which unit holds which tile. One tile, one unit.
## A unit reserves the tile it starts moving into, and releases its old tile when it
## arrives. While a unit steps it holds both tiles, so no other unit can enter either.

var _owner: Dictionary = {}     # Vector2i -> unit id (int)


func clear() -> void:
	_owner.clear()


func owner_of(cell: Vector2i) -> int:
	return int(_owner.get(cell, 0))


## True when the tile is free, or already held by this unit.
func is_free(cell: Vector2i, unit_id: int = 0) -> bool:
	var o: int = owner_of(cell)
	return o == 0 or o == unit_id


## Reserve a tile. Returns false when another unit holds it.
func reserve(cell: Vector2i, unit_id: int) -> bool:
	if not is_free(cell, unit_id):
		return false
	_owner[cell] = unit_id
	return true


## Release a tile, only if this unit holds it.
func release(cell: Vector2i, unit_id: int) -> void:
	if owner_of(cell) == unit_id:
		_owner.erase(cell)


func held_cells() -> Dictionary:
	return _owner.duplicate()


## Reserve every tile in the list, or none. Returns false when any tile is held by another unit.
func reserve_all(cells: Array, unit_id: int) -> bool:
	for c in cells:
		if not is_free(c, unit_id):
			return false
	for c in cells:
		_owner[c] = unit_id
	return true


func release_all(cells: Array, unit_id: int) -> void:
	for c in cells:
		release(c, unit_id)
