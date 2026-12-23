class_name LunaPlayer
extends CharacterBody2D
## Luna's movement and control owner. The node origin is the sole/foot anchor.
## PlayerState holds data; PlayerVisual and PlayerShadow are presentation only.

const PlayerVisualScript = preload("res://scripts/player/player_visual.gd")
const PlayerShadowScript = preload("res://scripts/player/player_shadow.gd")

const COLLISION_RADIUS: float = 6.5
const COLLISION_HEIGHT: float = 20.0
const COLLISION_CENTER: Vector2 = Vector2(0.0, -7.0)
const WAYPOINT_ARRIVAL_RADIUS: float = 3.0
# A* targets are cell centers. Near a wall the taller leg capsule can touch the
# boundary a few px before its foot origin reaches that center, so allow a wider
# tolerance at the terminal point and at a waypoint that is genuinely blocked.
const FINAL_WAYPOINT_ARRIVAL_RADIUS: float = 7.0
const AUTO_STALL_TIMEOUT_SECONDS: float = 0.35
const AUTO_PROGRESS_STEP: float = 0.25
const DEFAULT_BODY_SCREEN_HEIGHT: int = 105
const MIN_BODY_SCREEN_HEIGHT: int = 90
const MAX_BODY_SCREEN_HEIGHT: int = 120
const FACING_EPSILON: float = 0.0001

@export var walk_speed: float = 180.0
@export var run_speed: float = 260.0

var state: PlayerState

var _visual: PlayerVisualScript
var _shadow: PlayerShadowScript
var _collision_shape: CollisionShape2D
var _joystick_vector: Vector2 = Vector2.ZERO
var _move_direction: Vector2 = Vector2.ZERO
var _current_speed: float = 0.0
var _movement_enabled: bool = true
var _auto_path: PackedVector2Array = PackedVector2Array()
var _auto_index: int = 0
var _auto_active: bool = false
var _auto_stall_elapsed: float = 0.0
var _auto_best_distance: float = INF
var _requested_body_screen_height: int = DEFAULT_BODY_SCREEN_HEIGHT
var _syncing_body_height: bool = false


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 1
	collision_mask = 1
	if state == null:
		state = PlayerState.new()
	state.set_body_screen_height(_resolve_body_height(_requested_body_screen_height))
	if not state.changed.is_connected(_on_state_changed):
		state.changed.connect(_on_state_changed)
	_ensure_collision_shape()
	_ensure_presentation_nodes()
	if not _visual.body_screen_height_changed.is_connected(_on_visual_body_screen_height_changed):
		_visual.body_screen_height_changed.connect(_on_visual_body_screen_height_changed)
	_visual.set_body_screen_height(state.body_screen_height)
	_shadow.set_body_screen_height(_visual.get_body_screen_height())
	state.set_body_screen_height(_visual.get_body_screen_height())
	_stop_now()


func _physics_process(delta: float) -> void:
	if state == null:
		return
	if not _movement_enabled:
		_cancel_auto_path()
		_stop_now()
		return

	var manual_direction: Vector2 = _read_manual_direction()
	if manual_direction.length_squared() > 0.0:
		# Any keyboard, arrow or joystick input immediately takes over from a path.
		_cancel_auto_path()
		var wants_run: bool = Input.is_action_pressed(&"run")
		var base_speed: float = run_speed if wants_run else walk_speed
		_move_in_direction(manual_direction, base_speed, wants_run)
		return

	if _auto_active:
		_process_auto_path(delta)
		return

	# No input and no route: stop at once; there is no residual velocity or slide.
	_stop_now()


func _read_manual_direction() -> Vector2:
	var key_vector: Vector2 = Input.get_vector(
		&"move_left", &"move_right", &"move_up", &"move_down"
	)
	var combined: Vector2 = key_vector + _joystick_vector
	if combined.length_squared() > 1.0:
		combined = combined.normalized()
	return combined


func _move_in_direction(direction: Vector2, base_speed: float, running: bool) -> void:
	# CharacterBody2D velocity is in world units per second; move_and_slide()
	# consumes it without a delta multiplier.
	_move_direction = direction
	velocity = direction * base_speed
	_current_speed = velocity.length()

	var facing_changed: bool = false
	if direction.x < -FACING_EPSILON and not state.facing_left:
		state.facing_left = true
		facing_changed = true
	elif direction.x > FACING_EPSILON and state.facing_left:
		state.facing_left = false
		facing_changed = true

	var is_moving: bool = _current_speed > 0.0
	state.set_movement(_current_speed, running and is_moving, is_moving)
	if facing_changed:
		state.changed.emit()
	_sync_visual_motion()
	move_and_slide()


func _stop_now() -> void:
	velocity = Vector2.ZERO
	_move_direction = Vector2.ZERO
	_current_speed = 0.0
	if state != null:
		state.set_movement(0.0, false, false)
	_sync_visual_motion()


func _advance_arrived_waypoints() -> void:
	while _auto_index < _auto_path.size():
		var arrival_radius: float = (
			FINAL_WAYPOINT_ARRIVAL_RADIUS
			if _auto_index == _auto_path.size() - 1
			else WAYPOINT_ARRIVAL_RADIUS
		)
		if global_position.distance_to(_auto_path[_auto_index]) > arrival_radius:
			break
		_auto_index += 1
		_reset_auto_progress()


func _process_auto_path(delta: float) -> void:
	_advance_arrived_waypoints()
	if _auto_index >= _auto_path.size():
		_finish_auto_path()
		_stop_now()
		return

	var target: Vector2 = _auto_path[_auto_index]
	var to_waypoint: Vector2 = target - global_position
	var distance_before: float = to_waypoint.length()
	if distance_before <= 0.00001:
		_auto_index += 1
		_reset_auto_progress()
		_stop_now()
		return
	if _auto_best_distance == INF:
		_auto_best_distance = distance_before
	# Click-to-move always walks; automatic movement never inherits Shift-run.
	_move_in_direction(to_waypoint / distance_before, walk_speed, false)

	# If the capsule is pressed against geometry before reaching a cell center,
	# progress toward that waypoint stops while auto mode would otherwise spin.
	# Count any real improvement, including slow sliding along a boundary.
	var remaining: float = global_position.distance_to(target)
	if remaining <= _auto_best_distance - AUTO_PROGRESS_STEP:
		_auto_best_distance = remaining
		_auto_stall_elapsed = 0.0
	else:
		_auto_stall_elapsed += delta
	if _auto_stall_elapsed >= AUTO_STALL_TIMEOUT_SECONDS:
		_handle_stalled_waypoint(remaining)


func _handle_stalled_waypoint(remaining_distance: float) -> void:
	if remaining_distance <= FINAL_WAYPOINT_ARRIVAL_RADIUS:
		# Close enough to the cell center to continue safely; this also finishes
		# cleanly when the blocked waypoint is the final one.
		_auto_index += 1
		_reset_auto_progress()
		_advance_arrived_waypoints()
		if _auto_index >= _auto_path.size():
			_finish_auto_path()
			_stop_now()
		return
	# Blocked well short of the waypoint: never keep reporting auto_moving forever.
	_cancel_auto_path()
	_stop_now()


func _reset_auto_progress() -> void:
	_auto_stall_elapsed = 0.0
	_auto_best_distance = INF


func _finish_auto_path() -> void:
	_auto_active = false
	_auto_path = PackedVector2Array()
	_auto_index = 0
	_reset_auto_progress()


func _cancel_auto_path() -> void:
	_auto_active = false
	_auto_path = PackedVector2Array()
	_auto_index = 0
	_reset_auto_progress()


func set_auto_path(points: PackedVector2Array) -> void:
	## Follow world-space waypoints at walk_speed. An empty path cancels movement.
	_auto_path = points.duplicate()
	_auto_index = 0
	_reset_auto_progress()
	_auto_active = _movement_enabled and not _auto_path.is_empty()
	if not _auto_active:
		_auto_path = PackedVector2Array()
		_auto_index = 0
		_reset_auto_progress()
		_stop_now()
		return
	_advance_arrived_waypoints()
	if _auto_index >= _auto_path.size():
		_finish_auto_path()
		_stop_now()


func set_joystick_vector(v: Vector2) -> void:
	## Optional virtual-stick direction in [-1, 1]^2; lengths above 1 are normalized.
	if v.length_squared() > 1.0:
		v = v.normalized()
	_joystick_vector = v
	if _joystick_vector.length_squared() > 0.0:
		_cancel_auto_path()


func set_movement_enabled(enabled: bool) -> void:
	## UI/dialogue lock: stops all movement, cancels click-to-move and ignores input.
	_movement_enabled = enabled
	if not enabled:
		_cancel_auto_path()
		_stop_now()


func reset_to_position(pos: Vector2) -> void:
	## Teleports the foot anchor, cancels automatic movement and clears motion state.
	_cancel_auto_path()
	_stop_now()
	global_position = pos
	if _visual != null:
		_visual.reset_animation_phase()


func set_body_screen_height(px: int) -> void:
	## Updates state, visual cutout scale and shadow together (90, 105 or 120 px).
	var resolved: int = _resolve_body_height(px)
	_requested_body_screen_height = resolved
	if state == null or _visual == null:
		return
	_visual.set_body_screen_height(resolved)
	if _shadow != null:
		_shadow.set_body_screen_height(resolved)
	state.set_body_screen_height(resolved)


func is_auto_moving() -> bool:
	return _auto_active


func get_move_direction() -> Vector2:
	## Current commanded direction (magnitude may be < 1 for an analog stick).
	return _move_direction


func get_current_speed() -> float:
	return _current_speed


func get_facing_left() -> bool:
	return state.facing_left if state != null else false


func is_movement_enabled() -> bool:
	return _movement_enabled


func get_collision_radius() -> float:
	return COLLISION_RADIUS


func get_visual() -> PlayerVisualScript:
	return _visual


func get_shadow() -> PlayerShadowScript:
	return _shadow


func _ensure_collision_shape() -> void:
	_collision_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _collision_shape == null:
		for child: Node in get_children():
			if child is CollisionShape2D:
				_collision_shape = child as CollisionShape2D
				break
	if _collision_shape == null:
		_collision_shape = CollisionShape2D.new()
		_collision_shape.name = "CollisionShape2D"
		add_child(_collision_shape)

	var leg_capsule: CapsuleShape2D = _collision_shape.shape as CapsuleShape2D
	if leg_capsule == null:
		leg_capsule = CapsuleShape2D.new()
		_collision_shape.shape = leg_capsule
	leg_capsule.radius = COLLISION_RADIUS
	leg_capsule.height = COLLISION_HEIGHT
	_collision_shape.position = COLLISION_CENTER
	_collision_shape.rotation = 0.0
	_collision_shape.scale = Vector2.ONE
	_collision_shape.disabled = false


func _ensure_presentation_nodes() -> void:
	_shadow = get_node_or_null("PlayerShadow") as PlayerShadowScript
	if _shadow == null:
		_shadow = PlayerShadowScript.new()
		_shadow.name = "PlayerShadow"
		add_child(_shadow)
	_visual = get_node_or_null("PlayerVisual") as PlayerVisualScript
	if _visual == null:
		_visual = PlayerVisualScript.new()
		_visual.name = "PlayerVisual"
		add_child(_visual)
	# Sibling draw order keeps the soft shadow behind the cutout.
	if _shadow.get_index() > _visual.get_index():
		move_child(_shadow, _visual.get_index())


func _sync_visual_motion() -> void:
	if _visual == null or state == null:
		return
	_visual.set_motion_state(state.is_moving, state.facing_left, state.movement_speed)


func _on_visual_body_screen_height_changed(screen_height: int) -> void:
	_requested_body_screen_height = screen_height
	if _shadow != null:
		_shadow.set_body_screen_height(screen_height)
	if state != null:
		state.set_body_screen_height(screen_height)


func _on_state_changed() -> void:
	# Also honor a direct PlayerState.set_body_screen_height() call.
	if _syncing_body_height or state == null or _visual == null:
		return
	if state.body_screen_height == _visual.get_body_screen_height():
		return
	_syncing_body_height = true
	_visual.set_body_screen_height(state.body_screen_height)
	_syncing_body_height = false


func _resolve_body_height(px: int) -> int:
	if px <= MIN_BODY_SCREEN_HEIGHT:
		return MIN_BODY_SCREEN_HEIGHT
	if px >= MAX_BODY_SCREEN_HEIGHT:
		return MAX_BODY_SCREEN_HEIGHT
	var distance_to_min: int = absi(px - MIN_BODY_SCREEN_HEIGHT)
	var distance_to_mid: int = absi(px - DEFAULT_BODY_SCREEN_HEIGHT)
	var distance_to_max: int = absi(px - MAX_BODY_SCREEN_HEIGHT)
	if distance_to_min <= distance_to_mid and distance_to_min <= distance_to_max:
		return MIN_BODY_SCREEN_HEIGHT
	if distance_to_mid <= distance_to_max:
		return DEFAULT_BODY_SCREEN_HEIGHT
	return MAX_BODY_SCREEN_HEIGHT
