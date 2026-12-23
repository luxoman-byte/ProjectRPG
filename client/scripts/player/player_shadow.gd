extends Node2D
## Soft painted-look ground shadow for Luna. Presentation only: no collider, no gameplay size.

const CAMERA_ZOOM: float = 1.25
const DEFAULT_BODY_SCREEN_HEIGHT: int = 105
const MIN_BODY_SCREEN_HEIGHT: int = 90
const MID_BODY_SCREEN_HEIGHT: int = 105
const MAX_BODY_SCREEN_HEIGHT: int = 120
const REFERENCE_BODY_SCREEN_HEIGHT: float = 105.0
const REFERENCE_SHADOW_RADIUS_WORLD: float = 29.0
const SHADOW_Y_SQUASH: float = 0.42
const SHADOW_LAYER_COUNT: int = 18
const SHADOW_LAYER_ALPHA: float = 0.016
const SHADOW_COLOR: Color = Color(0.035, 0.075, 0.125, 1.0)

var _body_screen_height: int = DEFAULT_BODY_SCREEN_HEIGHT
var _shadow_radius_world: float = REFERENCE_SHADOW_RADIUS_WORLD


func _ready() -> void:
	_shadow_radius_world = _radius_for_height(_body_screen_height)
	queue_redraw()


func set_body_screen_height(px: int) -> void:
	## Keeps the shadow proportional to the current logical body height.
	var resolved: int = _resolve_body_height(px)
	_body_screen_height = resolved
	_shadow_radius_world = _radius_for_height(resolved)
	queue_redraw()


func get_body_screen_height() -> int:
	return _body_screen_height


func get_shadow_radius() -> float:
	## Horizontal semi-axis in world units (about 29 world px at height 105).
	return _shadow_radius_world


func _draw() -> void:
	# Flatten the concentric circles into a soft ellipse in world units.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, SHADOW_Y_SQUASH))
	var layer_color: Color = Color(
		SHADOW_COLOR.r, SHADOW_COLOR.g, SHADOW_COLOR.b, SHADOW_LAYER_ALPHA
	)
	for layer_index: int in range(SHADOW_LAYER_COUNT, 0, -1):
		var radius_ratio: float = float(layer_index) / float(SHADOW_LAYER_COUNT)
		draw_circle(Vector2.ZERO, _shadow_radius_world * radius_ratio, layer_color)


func _radius_for_height(px: int) -> float:
	var world_body_height: float = float(px) / CAMERA_ZOOM
	var reference_world_body_height: float = REFERENCE_BODY_SCREEN_HEIGHT / CAMERA_ZOOM
	return world_body_height * (REFERENCE_SHADOW_RADIUS_WORLD / reference_world_body_height)


func _resolve_body_height(px: int) -> int:
	if px <= MIN_BODY_SCREEN_HEIGHT:
		return MIN_BODY_SCREEN_HEIGHT
	if px >= MAX_BODY_SCREEN_HEIGHT:
		return MAX_BODY_SCREEN_HEIGHT
	var distance_to_min: int = absi(px - MIN_BODY_SCREEN_HEIGHT)
	var distance_to_mid: int = absi(px - MID_BODY_SCREEN_HEIGHT)
	var distance_to_max: int = absi(px - MAX_BODY_SCREEN_HEIGHT)
	if distance_to_min <= distance_to_mid and distance_to_min <= distance_to_max:
		return MIN_BODY_SCREEN_HEIGHT
	if distance_to_mid <= distance_to_max:
		return MID_BODY_SCREEN_HEIGHT
	return MAX_BODY_SCREEN_HEIGHT
