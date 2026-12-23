class_name PlazaNavigation
extends Node2D
## Manual walkability from client/data/green_plaza_layout.json.
## The same eroded 8px raster drives StaticBody2D boundaries, AStarGrid2D and
## the F5 debug overlay, so the visual nav area and real movement cannot drift.

const CELL_SIZE: float = 8.0
const DEBUG_Z_INDEX: int = 50

var layout: Dictionary = {}
var world_size: Vector2 = Vector2(1280.0, 704.0)
var _cols: int = 0
var _rows: int = 0
var _walkable: PackedByteArray = PackedByteArray()
var _eroded: PackedByteArray = PackedByteArray()
var _polygons: Array[PackedVector2Array] = []
var _blockers: Array[PackedVector2Array] = []
var _wall_cells: PackedInt32Array = PackedInt32Array()
var _astar: AStarGrid2D = AStarGrid2D.new()
var _static_body: StaticBody2D = null
var _debug_enabled: bool = false
var _debug_route: PackedVector2Array = PackedVector2Array()
var debug_player: Node2D = null
var wall_count: int = 0
var walkable_cell_count: int = 0
var _built: bool = false


func setup(p_layout: Dictionary) -> void:
	layout = p_layout
	var world: Dictionary = layout.get("world", {}) as Dictionary
	world_size = Vector2(float(world.get("width", 1280)), float(world.get("height", 704)))
	_cols = ceili(world_size.x / CELL_SIZE)
	_rows = ceili(world_size.y / CELL_SIZE)
	_polygons.clear()
	var raw_polygons: Array = layout.get("walkable_polygons", []) as Array
	for raw: Variant in raw_polygons:
		var poly: PackedVector2Array = _to_vector_array(raw as Array)
		if poly.size() >= 3:
			_polygons.append(poly)
	_blockers.clear()
	var raw_blocked: Array = layout.get("blocked_polygons", []) as Array
	for raw_item: Variant in raw_blocked:
		if raw_item is Dictionary:
			var blocker_points: PackedVector2Array = _to_vector_array((raw_item as Dictionary).get("points", []) as Array)
			if blocker_points.size() >= 3:
				_blockers.append(blocker_points)
	_build_mask()
	_build_astar()
	_build_collisions()
	_built = true
	queue_redraw()


func _to_vector_array(raw: Array) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	for item: Variant in raw:
		if item is Array and (item as Array).size() >= 2:
			var pair: Array = item as Array
			result.append(Vector2(float(pair[0]), float(pair[1])))
		elif item is Dictionary:
			var point: Dictionary = item as Dictionary
			result.append(Vector2(float(point.get("x", 0.0)), float(point.get("y", 0.0))))
	return result


func _build_mask() -> void:
	_walkable.resize(_cols * _rows)
	_eroded.resize(_cols * _rows)
	for row: int in range(_rows):
		for col: int in range(_cols):
			var center: Vector2 = Vector2((float(col) + 0.5) * CELL_SIZE, (float(row) + 0.5) * CELL_SIZE)
			var inside: bool = false
			for poly: PackedVector2Array in _polygons:
				if Geometry2D.is_point_in_polygon(center, poly):
					inside = true
					break
			if inside:
				for blocker: PackedVector2Array in _blockers:
					if Geometry2D.is_point_in_polygon(center, blocker):
						inside = false
						break
			_walkable[row * _cols + col] = 1 if inside else 0
	# One-cell erosion keeps a 6.5 world-px foot capsule clear of blocked cells.
	walkable_cell_count = 0
	for row: int in range(_rows):
		for col: int in range(_cols):
			var free: bool = true
			for dr: int in range(-1, 2):
				for dc: int in range(-1, 2):
					var rr: int = row + dr
					var cc: int = col + dc
					if rr < 0 or cc < 0 or rr >= _rows or cc >= _cols or _walkable[rr * _cols + cc] == 0:
						free = false
						break
				if not free:
					break
			_eroded[row * _cols + col] = 1 if free else 0
			if free:
				walkable_cell_count += 1


func _build_astar() -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, _cols, _rows)
	_astar.cell_size = Vector2(CELL_SIZE, CELL_SIZE)
	_astar.offset = Vector2.ZERO
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	for row: int in range(_rows):
		for col: int in range(_cols):
			if _eroded[row * _cols + col] == 0:
				_astar.set_point_solid(Vector2i(col, row), true)


func _is_eroded(row: int, col: int) -> bool:
	if row < 0 or col < 0 or row >= _rows or col >= _cols:
		return false
	return _eroded[row * _cols + col] == 1


func _build_collisions() -> void:
	_static_body = StaticBody2D.new()
	_static_body.name = "WalkableBoundaryBody"
	_static_body.collision_layer = 1
	_static_body.collision_mask = 1
	add_child(_static_body)
	_wall_cells.clear()
	for row: int in range(_rows):
		for col: int in range(_cols):
			if _is_eroded(row, col):
				continue
			var touches: bool = false
			for dr: int in range(-1, 2):
				for dc: int in range(-1, 2):
					if (dr != 0 or dc != 0) and _is_eroded(row + dr, col + dc):
						touches = true
						break
				if touches:
					break
			if not touches:
				continue
			_wall_cells.append(row * _cols + col)
			var shape_node: CollisionShape2D = CollisionShape2D.new()
			shape_node.name = "Boundary_%d_%d" % [row, col]
			var rect: RectangleShape2D = RectangleShape2D.new()
			rect.size = Vector2(CELL_SIZE, CELL_SIZE)
			shape_node.shape = rect
			shape_node.position = Vector2((float(col) + 0.5) * CELL_SIZE, (float(row) + 0.5) * CELL_SIZE)
			_static_body.add_child(shape_node)
	wall_count = int(_wall_cells.size())


func _cell_for(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE))


func _cell_center(cell: Vector2i) -> Vector2:
	return Vector2((float(cell.x) + 0.5) * CELL_SIZE, (float(cell.y) + 0.5) * CELL_SIZE)


func is_world_position_walkable(point: Vector2) -> bool:
	if not _built:
		return false
	var cell: Vector2i = _cell_for(point)
	return _is_eroded(cell.y, cell.x)


func find_path(from_world: Vector2, to_world: Vector2) -> PackedVector2Array:
	## Returns walkable cell centers from nearest usable start cell to target.
	## Empty array means no route (or target is blocked/outside the walkable union).
	var result: PackedVector2Array = PackedVector2Array()
	if not _built or not is_world_position_walkable(to_world):
		return result
	var start_cell: Vector2i = _cell_for(from_world)
	var goal_cell: Vector2i = _cell_for(to_world)
	if not _astar.is_in_boundsv(start_cell) or not _astar.is_in_boundsv(goal_cell):
		return result
	if _astar.is_point_solid(start_cell) or _astar.is_point_solid(goal_cell):
		return result
	var ids: Array[Vector2i] = _astar.get_id_path(start_cell, goal_cell, false)
	if ids.is_empty():
		return result
	for id: Vector2i in ids:
		result.append(_cell_center(id))
	return _compress_collinear(result)


func _compress_collinear(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() <= 2:
		return points
	var result: PackedVector2Array = PackedVector2Array()
	result.append(points[0])
	for i: int in range(1, points.size() - 1):
		var a: Vector2 = points[i] - points[i - 1]
		var b: Vector2 = points[i + 1] - points[i]
		if not a.is_equal_approx(b):
			result.append(points[i])
	result.append(points[points.size() - 1])
	return result


func route_length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


func get_start_world() -> Vector2:
	var player_data: Dictionary = layout.get("player", {}) as Dictionary
	var start: Variant = player_data.get("start_world", [644.0, 396.0])
	if start is Array and (start as Array).size() >= 2:
		return Vector2(float((start as Array)[0]), float((start as Array)[1]))
	return Vector2(644.0, 396.0)


func get_portal_definition() -> Dictionary:
	return layout.get("portal", {}) as Dictionary


func set_debug_enabled(enabled: bool) -> void:
	_debug_enabled = enabled
	queue_redraw()


func is_debug_enabled() -> bool:
	return _debug_enabled


func set_debug_route(points: PackedVector2Array) -> void:
	_debug_route = points.duplicate()
	queue_redraw()


func get_debug_route() -> PackedVector2Array:
	return _debug_route.duplicate()


func _process(_delta: float) -> void:
	if _debug_enabled:
		queue_redraw()


func _draw() -> void:
	if not _debug_enabled or not _built:
		return
	# Walkable navigation area and the collision boundary generated from it.
	for row: int in range(_rows):
		for col: int in range(_cols):
			var idx: int = row * _cols + col
			if _eroded[idx] == 1:
				draw_rect(Rect2(Vector2(col, row) * CELL_SIZE, Vector2(CELL_SIZE, CELL_SIZE)), Color(0.25, 1.0, 0.48, 0.15), true)
	for idx: int in _wall_cells:
		var row: int = idx / _cols
		var col: int = idx % _cols
		draw_rect(Rect2(Vector2(col, row) * CELL_SIZE, Vector2(CELL_SIZE, CELL_SIZE)), Color(1.0, 0.28, 0.25, 0.42), true)
	# Explicit obstacle footprints from the authored data.
	var blocked: Array = layout.get("blocked_polygons", []) as Array
	for raw_item: Variant in blocked:
		if not raw_item is Dictionary:
			continue
		var item: Dictionary = raw_item as Dictionary
		var pts: PackedVector2Array = _to_vector_array(item.get("points", []) as Array)
		if pts.size() < 2:
			continue
		var kind: String = str(item.get("kind", ""))
		var color: Color = Color(1.0, 0.42, 0.22, 0.86)
		if kind == "water":
			color = Color(0.20, 0.82, 1.0, 0.95)
		elif kind.begins_with("tree"):
			color = Color(0.55, 1.0, 0.3, 0.9)
		elif kind == "bounds":
			color = Color(1.0, 0.88, 0.24, 0.95)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, color, 2.0, true)
	# World bounds.
	draw_rect(Rect2(Vector2.ZERO, world_size), Color(1.0, 0.88, 0.24, 0.95), false, 3.0)
	# Portal interaction zone.
	var portal: Dictionary = get_portal_definition()
	var portal_area_raw: Array = portal.get("interaction_area_polygon", []) as Array
	var portal_poly: PackedVector2Array = _to_vector_array(portal_area_raw)
	if portal_poly.size() >= 3:
		var closed_portal: PackedVector2Array = portal_poly.duplicate()
		closed_portal.append(portal_poly[0])
		draw_colored_polygon(portal_poly, Color(0.20, 0.68, 1.0, 0.18))
		draw_polyline(closed_portal, Color(0.38, 0.88, 1.0, 0.98), 3.0, true)
	var portal_center: Variant = portal.get("center_world", null)
	if portal_center is Array and (portal_center as Array).size() >= 2:
		var c: Vector2 = Vector2(float((portal_center as Array)[0]), float((portal_center as Array)[1]))
		draw_arc(c, 26.0, 0.0, TAU, 32, Color(0.55, 0.95, 1.0, 0.95), 3.0, true)
	# Click path.
	if _debug_route.size() >= 2:
		draw_polyline(_debug_route, Color(1.0, 0.92, 0.3, 0.98), 3.0, true)
		for point: Vector2 in _debug_route:
			draw_circle(point, 3.0, Color(1.0, 0.94, 0.35, 1.0))
	# Real foot anchor cross.
	if debug_player != null and is_instance_valid(debug_player):
		var foot: Vector2 = debug_player.global_position
		draw_circle(foot, 9.0, Color(1.0, 0.25, 0.82, 0.25))
		draw_arc(foot, 9.0, 0.0, TAU, 24, Color(1.0, 0.4, 0.9, 1.0), 2.0, true)
		draw_line(foot + Vector2(-13.0, 0.0), foot + Vector2(13.0, 0.0), Color(1.0, 0.4, 0.9, 1.0), 2.0, true)
		draw_line(foot + Vector2(0.0, -13.0), foot + Vector2(0.0, 13.0), Color(1.0, 0.4, 0.9, 1.0), 2.0, true)


func get_debug_statistics() -> Dictionary:
	return {
		"cell_size": CELL_SIZE, "grid": Vector2i(_cols, _rows), "walkable_cells": walkable_cell_count,
		"wall_cells": wall_count, "wall_shapes": _static_body.get_child_count() if _static_body != null else 0,
		"walkable_polygons": _polygons.size(), "debug_enabled": _debug_enabled,
	}
