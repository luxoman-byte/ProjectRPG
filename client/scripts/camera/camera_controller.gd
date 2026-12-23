class_name PrototypeCamera
extends Camera2D
## Fixed high-angle illusion camera for the painted 2D world (Prototype 0.1).
##
## The camera never rotates, orbits, zooms interactively or uses drag margins.
## It follows the player's foot anchor so that the feet land at (50% W, 57.5% H)
## of the logical viewport whenever the world bounds permit it. The "high-angle"
## look comes only from the painted environment; this node is 2D and has no
## pitch, FOV, orbit or 3D camera behind it.
##
## World coordinates are logical canvas pixels. The playable world is the RAW
## painted rectangle Rect2(0, 0, 1280, 704); its bottom is 704, never 720.
## The visible world span is viewport_logical / zoom: 1024x576 at 1280x720 and
## 1024x640 at 1440x900 (logical 1280x800 with canvas_items + expand).
##
## Two modes: HARD (default, zero lag) and SMOOTHED (frame-rate independent
## exponential approach, alpha = 1 - exp(-smoothing_speed * delta), no overshoot).

enum FollowMode { HARD, SMOOTHED }

const BASE_VIEWPORT_SIZE: Vector2 = Vector2(1280.0, 720.0)
const MIN_ZOOM_VALUE: float = 0.01

@export_group("Composition")
## Constant magnification of the prototype. It is not changed at runtime.
@export var zoom_value: float = 1.25
## Where the player's feet should land, as a ratio of the logical viewport.
@export var feet_screen_ratio: Vector2 = Vector2(0.5, 0.575)
## Playable world rectangle. It is the hard camera limit (RAW B3: 1280x704).
@export var world_rect: Rect2 = Rect2(0.0, 0.0, 1280.0, 704.0)

@export_group("Following")
## Exponential approach speed (1/s) used by FollowMode.SMOOTHED.
@export var smoothing_speed: float = 10.0
## Optional scene wiring. When set and setup() was not called, the node is
## resolved once in _ready() and snapped to immediately.
@export var target_path: NodePath = NodePath("")

var _target: Node2D = null
var _mode: FollowMode = FollowMode.HARD
## Authoritative, always clamped world-space camera center. Camera2D's own
## smoothing is disabled; this value is the single source of truth.
var _camera_center: Vector2 = Vector2.ZERO


func _init() -> void:
	# Run after ordinary gameplay nodes that move targets from _process(delta).
	process_priority = 100
	_apply_fixed_properties()
	_update_camera_limits(BASE_VIEWPORT_SIZE)


func _ready() -> void:
	_resolve_target_path()
	_apply_fixed_properties()
	_update_camera_limits(_read_viewport_logical_size())
	if enabled and is_inside_tree():
		make_current()
	snap_to_target()


func _process(delta: float) -> void:
	_tick(delta)


## Assigns the followed Node2D (the player's foot/body anchor) and the world
## bounds. A zero-size rect keeps the exported world_rect. Placement is immediate.
func setup(target_node: Node2D, p_world_rect: Rect2 = Rect2()) -> void:
	_target = target_node
	if p_world_rect.size.x != 0.0 and p_world_rect.size.y != 0.0:
		world_rect = p_world_rect.abs()
	snap_to_target()


## Sets only the followed node and snaps the camera to it immediately.
func set_target(target_node: Node2D) -> void:
	_target = target_node
	snap_to_target()


## Toggles HARD -> SMOOTHED -> HARD and returns the new mode.
func cycle_mode() -> FollowMode:
	if _mode == FollowMode.HARD:
		set_follow_mode(FollowMode.SMOOTHED)
	else:
		set_follow_mode(FollowMode.HARD)
	return _mode


## Switches the follow mode. Switching to HARD snaps immediately. Switching
## HARD -> SMOOTHED starts from the center that is already on screen.
func set_follow_mode(new_mode: FollowMode) -> void:
	if new_mode != FollowMode.HARD and new_mode != FollowMode.SMOOTHED:
		push_warning("PrototypeCamera: unknown follow mode %s." % str(new_mode))
		return
	if _mode == new_mode:
		return
	_mode = new_mode
	if _mode == FollowMode.HARD:
		snap_to_target()


func get_follow_mode() -> FollowMode:
	return _mode


## Stable Cyrillic label for the debug HUD.
func get_mode_name() -> String:
	if _mode == FollowMode.SMOOTHED:
		return "B · Плавное слежение"
	return "A · Жёсткое слежение"


## Stable ASCII identifier: "HARD" or "SMOOTHED".
func get_mode_code() -> String:
	if _mode == FollowMode.SMOOTHED:
		return "SMOOTHED"
	return "HARD"


## Converts a 2D world/canvas position to logical viewport pixels using the live
## camera transform. HARD mode is pulled to the current target first.
func world_to_screen(world_position: Vector2) -> Vector2:
	if not is_inside_tree():
		var z: float = _get_effective_zoom()
		return _read_viewport_logical_size() * 0.5 + (world_position - _camera_center) * z
	_tick(0.0)
	return get_viewport().get_canvas_transform() * world_position


## Converts logical viewport pixels (for example a click position) to 2D
## world/canvas coordinates using the live camera transform.
func screen_to_world(screen_logical: Vector2) -> Vector2:
	if not is_inside_tree():
		var z: float = _get_effective_zoom()
		return _camera_center + (screen_logical - _read_viewport_logical_size() * 0.5) / Vector2(z, z)
	_tick(0.0)
	var canvas_xform: Transform2D = get_viewport().get_canvas_transform()
	if absf(canvas_xform.determinant()) < 0.000001:
		return _camera_center
	return canvas_xform.affine_inverse() * screen_logical


## Alias matching the descriptive *_world naming used by the architecture doc.
func get_actual_center_world() -> Vector2:
	return get_actual_center()


## Alias matching the descriptive *_world naming used by the architecture doc.
func get_target_anchor_world() -> Vector2:
	if _has_valid_target():
		return _target.global_position
	return _camera_center


## Drops all smoothing and places the camera on the current target at once.
## Does not change the active follow mode (used for R-teleports).
func snap_to_target() -> void:
	_apply_fixed_properties()
	var viewport_size: Vector2 = _read_viewport_logical_size()
	_update_camera_limits(viewport_size)
	if _has_valid_target():
		_camera_center = _compute_goal_center(viewport_size)
	else:
		_camera_center = _clamp_center_to_world(_camera_center, viewport_size)
	_apply_camera_center()
	if is_inside_tree():
		reset_smoothing()
		force_update_scroll()


## Actual feet position in logical viewport pixels, read from the live canvas
## transform as canvas_transform * target.global_position (so Camera2D limits
## are included). In HARD mode the camera is first advanced to the current
## target, making the result accurate even if _process has not run yet.
## Without a target, returns the configured feet anchor point of the viewport.
func get_feet_screen_position() -> Vector2:
	if is_inside_tree():
		_tick(0.0)
	return _read_feet_screen()


## Engine-reported screen center after limits/smoothing, via
## Camera2D.get_screen_center_position() (in world coordinates).
func get_actual_center() -> Vector2:
	if is_inside_tree():
		_tick(0.0)
		return _read_screen_center()
	_apply_fixed_properties()
	return _camera_center


## Screen center recomputed from the live canvas transform:
## canvas_transform.affine_inverse() * viewport_center. Matches
## get_actual_center() while this camera is active.
func get_rendered_center() -> Vector2:
	if is_inside_tree():
		_tick(0.0)
		return _read_rendered_center()
	_apply_fixed_properties()
	return _camera_center


## Clamped follow goal: the point the camera is moving toward this frame.
func get_desired_center() -> Vector2:
	_apply_fixed_properties()
	var viewport_size: Vector2 = _read_viewport_logical_size()
	_update_camera_limits(viewport_size)
	return _compute_goal_center(viewport_size)


## Effective logical viewport size (canvas_items + expand already applied).
func get_viewport_logical_size() -> Vector2:
	return _read_viewport_logical_size()


## Feet-anchor offset from the viewport center, in logical pixels.
## 1280x720 -> (0, 54); 1280x800 -> (0, 60).
func get_anchor_offset_logical() -> Vector2:
	return _anchor_offset_logical(_read_viewport_logical_size())


## Feet-anchor offset from the viewport center, in world units.
## 1280x720 -> (0, 43.2); 1280x800 -> (0, 48).
func get_anchor_offset_world() -> Vector2:
	return _anchor_offset_world(_read_viewport_logical_size())


## Plain-data snapshot for tests and the optional debug overlay. Values are
## computed from the live node; target-dependent entries are null without a
## target. "desired_center" is the clamped goal, "raw_desired_center" is the
## unclamped target - anchor/zoom, "actual_center" is Camera2D's own answer.
func get_state_snapshot() -> Dictionary:
	_apply_fixed_properties()
	if is_inside_tree():
		_tick(0.0)
	var viewport_size: Vector2 = _read_viewport_logical_size()
	_update_camera_limits(viewport_size)
	var has_target: bool = _has_valid_target()
	var target_position: Variant = null
	var desired_center: Variant = null
	var raw_desired_center: Variant = null
	if has_target:
		var raw_center: Vector2 = _compute_raw_center(viewport_size)
		target_position = _target.global_position
		raw_desired_center = raw_center
		desired_center = _clamp_center_to_world(raw_center, viewport_size)
	var limit_rect: Rect2 = Rect2(
		float(limit_left),
		float(limit_top),
		float(limit_right - limit_left),
		float(limit_bottom - limit_top)
	)
	var actual_center: Vector2 = _read_screen_center()
	var rendered_center: Vector2 = _read_rendered_center()
	var camera_is_current: bool = is_inside_tree() and is_current()
	return {
		"mode": int(_mode),
		"follow_mode": int(_mode),
		"mode_name": get_mode_name(),
		"mode_code": get_mode_code(),
		"zoom": zoom,
		"zoom_value": zoom_value,
		"target_position": target_position,
		"desired_center": desired_center,
		"raw_desired_center": raw_desired_center,
		"actual_center": actual_center,
		"rendered_center": rendered_center,
		"internal_center": _camera_center,
		"feet_screen": _read_feet_screen(),
		"feet_screen_ratio": feet_screen_ratio,
		"anchor_screen_ratio": feet_screen_ratio,
		"anchor_offset": _anchor_offset_logical(viewport_size),
		"anchor_offset_world": _anchor_offset_world(viewport_size),
		"viewport_logical": viewport_size,
		"viewport_rect": Rect2(Vector2.ZERO, viewport_size),
		"limits": limit_rect,
		"limit_left": limit_left,
		"limit_top": limit_top,
		"limit_right": limit_right,
		"limit_bottom": limit_bottom,
		"world_rect": world_rect,
		"smoothing_speed": smoothing_speed,
		"has_target": has_target,
		"is_current": camera_is_current,
	}


# ---------------------------------------------------------------------------
# Following
# ---------------------------------------------------------------------------

func _tick(delta: float) -> void:
	_apply_fixed_properties()
	var viewport_size: Vector2 = _read_viewport_logical_size()
	_update_camera_limits(viewport_size)
	if not _has_valid_target():
		_camera_center = _clamp_center_to_world(_camera_center, viewport_size)
		_apply_camera_center()
		if is_inside_tree():
			force_update_scroll()
		return
	var goal: Vector2 = _compute_goal_center(viewport_size)
	var step: float = maxf(delta, 0.0)
	if _mode == FollowMode.HARD:
		_camera_center = goal
	elif _mode == FollowMode.SMOOTHED and step > 0.0 and smoothing_speed > 0.0:
		var alpha: float = 1.0 - exp(-smoothing_speed * step)
		_camera_center = _camera_center.lerp(goal, clampf(alpha, 0.0, 1.0))
	# Both endpoints are inside the clamped range, so the exponential blend and
	# any resize re-clamp never leave the world and never overshoot.
	_camera_center = _clamp_center_to_world(_camera_center, viewport_size)
	_apply_camera_center()
	if is_inside_tree():
		force_update_scroll()


func _compute_raw_center(viewport_size: Vector2) -> Vector2:
	if not _has_valid_target():
		return _camera_center
	var z: float = _get_effective_zoom()
	return _target.global_position - _anchor_offset_logical(viewport_size) / Vector2(z, z)


func _compute_goal_center(viewport_size: Vector2) -> Vector2:
	return _clamp_center_to_world(_compute_raw_center(viewport_size), viewport_size)


func _anchor_offset_logical(viewport_size: Vector2) -> Vector2:
	return Vector2(
		viewport_size.x * (feet_screen_ratio.x - 0.5),
		viewport_size.y * (feet_screen_ratio.y - 0.5)
	)


func _anchor_offset_world(viewport_size: Vector2) -> Vector2:
	var z: float = _get_effective_zoom()
	return _anchor_offset_logical(viewport_size) / Vector2(z, z)


func _half_world_extent(viewport_size: Vector2) -> Vector2:
	var z: float = _get_effective_zoom()
	return Vector2(viewport_size.x / (2.0 * z), viewport_size.y / (2.0 * z))


## Manual clamp in world space. If the visible world span is larger than the
## playable rect on an axis, the center collapses to the midpoint of that axis.
func _clamp_center_to_world(center: Vector2, viewport_size: Vector2) -> Vector2:
	var rect: Rect2 = world_rect.abs()
	var half: Vector2 = _half_world_extent(viewport_size)
	var min_center: Vector2 = rect.position + half
	var max_center: Vector2 = rect.end - half
	var clamped: Vector2 = center
	if min_center.x > max_center.x:
		clamped.x = (min_center.x + max_center.x) * 0.5
	else:
		clamped.x = clampf(center.x, min_center.x, max_center.x)
	if min_center.y > max_center.y:
		clamped.y = (min_center.y + max_center.y) * 0.5
	else:
		clamped.y = clampf(center.y, min_center.y, max_center.y)
	return clamped


# ---------------------------------------------------------------------------
# Camera2D synchronization
# ---------------------------------------------------------------------------

func _apply_fixed_properties() -> void:
	var z: float = _get_effective_zoom()
	var fixed_zoom: Vector2 = Vector2(z, z)
	if zoom != fixed_zoom:
		zoom = fixed_zoom
	if not ignore_rotation:
		ignore_rotation = true
	if rotation != 0.0:
		rotation = 0.0
	if skew != 0.0:
		skew = 0.0
	if offset != Vector2.ZERO:
		offset = Vector2.ZERO
	if anchor_mode != Camera2D.ANCHOR_MODE_DRAG_CENTER:
		anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	if position_smoothing_enabled:
		position_smoothing_enabled = false
	if rotation_smoothing_enabled:
		rotation_smoothing_enabled = false
	if not limit_enabled:
		limit_enabled = true
	if limit_smoothed:
		limit_smoothed = false
	if drag_horizontal_enabled:
		drag_horizontal_enabled = false
	if drag_vertical_enabled:
		drag_vertical_enabled = false
	# Camera2D still reads drag offsets when its anchor is DRAG_CENTER, even
	# while the drag margins are disabled, so keep them explicitly at zero.
	if drag_horizontal_offset != 0.0:
		drag_horizontal_offset = 0.0
	if drag_vertical_offset != 0.0:
		drag_vertical_offset = 0.0
	if process_callback != Camera2D.CAMERA2D_PROCESS_IDLE:
		process_callback = Camera2D.CAMERA2D_PROCESS_IDLE


## Keeps Camera2D's built-in limits in sync with the manual clamp. Normally they
## are exactly the world rect. Only when the viewport is larger than the world
## at the current zoom are they widened around the midpoint so the safety clamp
## does not fight the mandated midpoint fallback.
func _update_camera_limits(viewport_size: Vector2) -> void:
	var rect: Rect2 = world_rect.abs()
	var half: Vector2 = _half_world_extent(viewport_size)
	var min_x: float = rect.position.x
	var min_y: float = rect.position.y
	var max_x: float = rect.end.x
	var max_y: float = rect.end.y
	if min_x + half.x > max_x - half.x:
		var mid_x: float = (min_x + max_x) * 0.5
		min_x = mid_x - half.x
		max_x = mid_x + half.x
	if min_y + half.y > max_y - half.y:
		var mid_y: float = (min_y + max_y) * 0.5
		min_y = mid_y - half.y
		max_y = mid_y + half.y
	var new_left: int = int(floor(min_x))
	var new_top: int = int(floor(min_y))
	var new_right: int = int(ceil(max_x))
	var new_bottom: int = int(ceil(max_y))
	if limit_left != new_left:
		limit_left = new_left
	if limit_top != new_top:
		limit_top = new_top
	if limit_right != new_right:
		limit_right = new_right
	if limit_bottom != new_bottom:
		limit_bottom = new_bottom


func _apply_camera_center() -> void:
	if is_inside_tree():
		global_position = _camera_center
	else:
		position = _camera_center


func _get_effective_zoom() -> float:
	return maxf(zoom_value, MIN_ZOOM_VALUE)


func _read_viewport_logical_size() -> Vector2:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			var visible_size: Vector2 = viewport.get_visible_rect().size
			if visible_size.x > 0.0 and visible_size.y > 0.0:
				return visible_size
	return BASE_VIEWPORT_SIZE


func _read_screen_center() -> Vector2:
	if not is_inside_tree():
		return _camera_center
	force_update_scroll()
	return get_screen_center_position()


func _read_rendered_center() -> Vector2:
	if not is_inside_tree():
		return _camera_center
	force_update_scroll()
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return get_screen_center_position()
	var canvas_xform: Transform2D = viewport.get_canvas_transform()
	if absf(canvas_xform.determinant()) < 0.000001:
		return get_screen_center_position()
	var screen_center: Vector2 = viewport.get_visible_rect().size * 0.5
	return canvas_xform.affine_inverse() * screen_center


func _read_feet_screen() -> Vector2:
	var viewport_size: Vector2 = _read_viewport_logical_size()
	if not _has_valid_target():
		return Vector2(
			viewport_size.x * feet_screen_ratio.x,
			viewport_size.y * feet_screen_ratio.y
		)
	if not is_inside_tree():
		var z: float = _get_effective_zoom()
		return viewport_size * 0.5 + (_target.global_position - _camera_center) * z
	force_update_scroll()
	var foot_world: Vector2 = _target.global_position
	return get_viewport().get_canvas_transform() * foot_world


func _has_valid_target() -> bool:
	if _target == null:
		return false
	if not is_instance_valid(_target):
		_target = null
		return false
	return true


func _resolve_target_path() -> void:
	if is_instance_valid(_target) or target_path.is_empty():
		return
	var candidate: Node = get_node_or_null(target_path)
	if candidate is Node2D:
		_target = candidate as Node2D
	elif candidate != null:
		push_warning("PrototypeCamera: target_path '%s' is not a Node2D." % target_path)
