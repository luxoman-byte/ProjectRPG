extends Control
## Circular minimap: real B3 texture plus live player and portal markers.
## Raw B3 (1280x704) is baked into the supplied 160px texture as 160x88 at y=36;
## world coordinates are mapped through that real placement, never invented paths.

const Style = preload("res://scripts/ui/hud_theme.gd")
const TEXTURE_PATH: String = "res://prototype_assets/ui/minimap_green_plaza_draft.png"

const ROOT_SIZE: Vector2 = Vector2(160.0, 160.0)
const CENTER: Vector2 = Vector2(80.0, 80.0)
const MARKER_RADIUS: float = 66.0
const DEFAULT_WORLD_SIZE: Vector2 = Vector2(1280.0, 704.0)
## Placement of the raw B3 image inside the supplied 160x160 circular texture.
const DEFAULT_MAP_RECT: Rect2 = Rect2(0.0, 36.0, 160.0, 88.0)

var _texture: Texture2D
var _north_label: Label
var _world_size: Vector2 = DEFAULT_WORLD_SIZE
var _map_rect: Rect2 = DEFAULT_MAP_RECT
var _portal_world_pos: Vector2 = Vector2.ZERO
var _has_portal_marker: bool = false
var _player_world_pos: Vector2 = Vector2.ZERO
var _has_player_marker: bool = false
var _player_facing: Vector2 = Vector2(0.0, -1.0)
var _player_marker_pos: Vector2 = Vector2.ZERO
var _portal_marker_pos: Vector2 = Vector2.ZERO
var _player_marker_clamped: bool = false
var _portal_marker_clamped: bool = false
var _last_player_input: Vector2 = Vector2(INF, INF)
var _last_player_facing: Vector2 = Vector2(INF, INF)
var _last_portal_input: Vector2 = Vector2(INF, INF)
var _last_portal_present: bool = false


func _init() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = ROOT_SIZE
	_texture = load(TEXTURE_PATH) as Texture2D
	_north_label = Style.make_label("С", 14, Style.INK, 600)
	_north_label.name = "MinimapNorthLabel"
	_north_label.position = Vector2(68.0, 8.0)
	_north_label.size = Vector2(24.0, 24.0)
	_north_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_north_label)
	queue_redraw()


func set_layout(layout: Dictionary) -> void:
	var new_world: Vector2 = DEFAULT_WORLD_SIZE
	var new_map_rect: Rect2 = DEFAULT_MAP_RECT
	if layout.get("world") is Dictionary:
		var world: Dictionary = layout["world"] as Dictionary
		new_world = Vector2(
			float(world.get("width", DEFAULT_WORLD_SIZE.x)),
			float(world.get("height", DEFAULT_WORLD_SIZE.y))
		)
	if new_world.x > 0.0 and new_world.y > 0.0:
		_world_size = new_world
	if layout.get("minimap") is Dictionary:
		var mm: Dictionary = layout["minimap"] as Dictionary
		if mm.get("map_rect") is Array and (mm["map_rect"] as Array).size() >= 4:
			var r: Array = mm["map_rect"] as Array
			new_map_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		elif mm.get("map_rect") is Rect2:
			new_map_rect = mm["map_rect"] as Rect2
	if new_map_rect.size.x > 0.0 and new_map_rect.size.y > 0.0:
		_map_rect = new_map_rect

	var portal_value: Variant = null
	if layout.get("portal") is Dictionary:
		var portal: Dictionary = layout["portal"] as Dictionary
		if portal.has("center_world"):
			portal_value = portal["center_world"]
	if portal_value == null and layout.has("portal_center_world"):
		portal_value = layout["portal_center_world"]
	var parsed_portal: Variant = _parse_vec2(portal_value)
	if parsed_portal is Vector2:
		_has_portal_marker = true
		_portal_world_pos = parsed_portal as Vector2
		_portal_marker_pos = _marker_for_world(_portal_world_pos, "portal")
		_portal_marker_clamped = _is_clamped(_portal_world_pos, _portal_marker_pos)
	else:
		_has_portal_marker = false
		_portal_world_pos = Vector2.ZERO
		_portal_marker_pos = Vector2.ZERO
		_portal_marker_clamped = false
	_last_portal_input = Vector2(INF, INF)
	_last_portal_present = false
	queue_redraw()


func set_player(world_pos: Vector2, facing: Vector2 = Vector2(0.0, -1.0), present: bool = true) -> void:
	if not present:
		if _has_player_marker:
			_has_player_marker = false
			_last_player_input = Vector2(INF, INF)
			queue_redraw()
		return
	var safe_facing: Vector2 = facing
	if safe_facing.length_squared() < 0.0001:
		safe_facing = _player_facing if _player_facing.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	safe_facing = safe_facing.normalized()
	var position_changed: bool = not _has_player_marker or world_pos.distance_squared_to(_last_player_input) > 0.000001
	var facing_changed: bool = safe_facing.distance_squared_to(_last_player_facing) > 0.000001
	if not position_changed and not facing_changed:
		return
	_has_player_marker = true
	_player_world_pos = world_pos
	_player_facing = safe_facing
	_last_player_input = world_pos
	_last_player_facing = safe_facing
	_player_marker_pos = _marker_for_world(world_pos, "player")
	_player_marker_clamped = _is_clamped(world_pos, _player_marker_pos)
	queue_redraw()


func set_portal(world_pos: Vector2, present: bool = true) -> void:
	if not present:
		if _has_portal_marker:
			_has_portal_marker = false
			_last_portal_input = Vector2(INF, INF)
			queue_redraw()
		return
	if _has_portal_marker and world_pos.distance_squared_to(_last_portal_input) <= 0.000001:
		return
	_has_portal_marker = true
	_portal_world_pos = world_pos
	_last_portal_input = world_pos
	_portal_marker_pos = _marker_for_world(world_pos, "portal")
	_portal_marker_clamped = _is_clamped(world_pos, _portal_marker_pos)
	queue_redraw()


func world_to_map(world_pos: Vector2) -> Vector2:
	if _world_size.x <= 0.0 or _world_size.y <= 0.0:
		return CENTER
	return Vector2(
		_map_rect.position.x + (world_pos.x / _world_size.x) * _map_rect.size.x,
		_map_rect.position.y + (world_pos.y / _world_size.y) * _map_rect.size.y
	)


func get_marker_positions() -> Dictionary:
	return {
		"player": _player_marker_pos,
		"portal": _portal_marker_pos,
		"player_visible": _has_player_marker,
		"portal_visible": _has_portal_marker,
		"player_clamped": _player_marker_clamped,
		"portal_clamped": _portal_marker_clamped,
	}


func get_player_world_position() -> Vector2:
	return _player_world_pos


func get_portal_world_position() -> Vector2:
	return _portal_world_pos


func _marker_for_world(world_pos: Vector2, _kind: String) -> Vector2:
	return _clamp_to_marker_circle(world_to_map(world_pos))


func _is_clamped(world_pos: Vector2, marker_pos: Vector2) -> bool:
	return world_to_map(world_pos).distance_to(marker_pos) > 0.01


func _clamp_to_marker_circle(local_pos: Vector2) -> Vector2:
	var offset: Vector2 = local_pos - CENTER
	if offset.length() > MARKER_RADIUS:
		offset = offset.normalized() * MARKER_RADIUS
	return CENTER + offset


func _parse_vec2(value: Variant) -> Variant:
	if value is Vector2:
		return value as Vector2
	if value is Vector2i:
		var vi: Vector2i = value as Vector2i
		return Vector2(float(vi.x), float(vi.y))
	if value is Array:
		var arr: Array = value as Array
		if arr.size() >= 2:
			var x_ok: bool = arr[0] is int or arr[0] is float
			var y_ok: bool = arr[1] is int or arr[1] is float
			if x_ok and y_ok:
				return Vector2(float(arr[0]), float(arr[1]))
	if value is Dictionary:
		var d: Dictionary = value as Dictionary
		if d.has("x") and d.has("y"):
			return Vector2(float(d["x"]), float(d["y"]))
	return null


func _draw() -> void:
	# Circular map disc and actual supplied world texture.
	draw_circle(CENTER, 80.0, Style.TEAL_DEEP)
	if _texture != null:
		draw_texture_rect(_texture, Rect2(Vector2.ZERO, ROOT_SIZE), false)
	else:
		draw_arc(CENTER, 66.0, 0.0, TAU, 64, Style.tint(Style.GOLD, 0.6), 1.5, true)
		draw_line(CENTER + Vector2(-34.0, 0.0), CENTER + Vector2(34.0, 0.0), Style.tint(Style.GOLD, 0.45), 2.0, true)
		draw_line(CENTER + Vector2(0.0, -34.0), CENTER + Vector2(0.0, 34.0), Style.tint(Style.GOLD, 0.45), 2.0, true)

	# Portal diamond marker, then player arrow above it.
	if _has_portal_marker:
		_draw_portal_marker(_portal_marker_pos, 0.72 if _portal_marker_clamped else 1.0)
	if _has_player_marker:
		_draw_player_marker(_player_marker_pos, _player_facing, 0.78 if _player_marker_clamped else 1.0)

	# Gold frame / inner dark divider.
	draw_arc(CENTER, 75.5, 0.0, TAU, 72, Style.GOLD_DARK, 6.2, true)
	draw_arc(CENTER, 75.5, 0.0, TAU, 72, Style.GOLD, 3.6, true)
	draw_arc(CENTER, 77.0, 0.0, TAU, 72, Style.tint(Style.GOLD_LIGHT, 0.8), 1.0, true)
	draw_arc(CENTER, 71.4, 0.0, TAU, 72, Style.tint(Style.TEAL_DEEP, 0.8), 1.6, true)
	# Small aqua gems at cardinals.
	for i: int in 4:
		var angle: float = float(i) * (PI * 0.5) - PI * 0.5
		var gem: Vector2 = CENTER + Vector2(cos(angle), sin(angle)) * 75.5
		draw_circle(gem, 3.0, Style.GOLD_DARK)
		draw_circle(gem, 2.0, Style.AQUA if i % 2 == 1 else Style.AQUA_LIGHT)

	# North badge backing; the "С" itself is a live Label child.
	draw_circle(Vector2(80.0, 20.0), 11.2, Style.GOLD_DARK)
	draw_circle(Vector2(80.0, 20.0), 9.7, Style.PAPER)


func _draw_portal_marker(p: Vector2, alpha: float) -> void:
	var dark: Color = Style.tint(Style.INK, alpha)
	var fill: Color = Style.tint(Style.AQUA, alpha)
	var light: Color = Style.tint(Style.AQUA_LIGHT, alpha)
	var outer: PackedVector2Array = PackedVector2Array([
		p + Vector2(0.0, -7.4), p + Vector2(7.4, 0.0), p + Vector2(0.0, 7.4), p + Vector2(-7.4, 0.0)
	])
	draw_colored_polygon(outer, dark)
	var inner: PackedVector2Array = PackedVector2Array([
		p + Vector2(0.0, -5.0), p + Vector2(5.0, 0.0), p + Vector2(0.0, 5.0), p + Vector2(-5.0, 0.0)
	])
	draw_colored_polygon(inner, fill)
	draw_line(p + Vector2(-2.2, -1.6), p + Vector2(0.5, -2.9), light, 1.1, true)


func _draw_player_marker(p: Vector2, facing: Vector2, alpha: float) -> void:
	var dir: Vector2 = facing.normalized() if facing.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var halo: Color = Style.tint(Style.TEAL_DEEP, 0.62 * alpha)
	draw_circle(p, 9.2, halo)
	var outer: PackedVector2Array = PackedVector2Array([
		p + dir * 10.0,
		p - dir * 6.5 + side * 6.4,
		p - dir * 3.0,
		p - dir * 6.5 - side * 6.4,
	])
	draw_colored_polygon(outer, Style.tint(Style.INK, alpha))
	var inner: PackedVector2Array = PackedVector2Array([
		p + dir * 7.4,
		p - dir * 4.2 + side * 4.4,
		p - dir * 2.1,
		p - dir * 4.2 - side * 4.4,
	])
	draw_colored_polygon(inner, Style.tint(Style.CREAM, alpha))
	draw_circle(p, 2.1, Style.tint(Style.AQUA, alpha))
