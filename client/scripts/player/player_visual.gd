extends Node2D
## Painted cutout presentation for Luna (visual only; not a skeletal/walk rig).
## The PlayerVisual origin is the sole/foot contact point. The Sprite2D is
## top-left anchored so its source foot pixel (447, 744) maps to that origin.
## The DRAFT cutout is front-facing with an asymmetric staff/wings, so it is kept
## unmirrored in every direction. Facing remains logical state for future art.

signal body_screen_height_changed(screen_height: int)

const SOURCE_TEXTURE_PATH: String = "res://prototype_assets/characters/luna_mage_cutout_draft.png"
## The source cutout is an unmodified 768x768 RGBA image.
const SOURCE_BODY_HEIGHT: float = 697.0
const SOURCE_FOOT_ANCHOR: Vector2 = Vector2(447.0, 744.0)
const CAMERA_ZOOM: float = 1.25
const DEFAULT_BODY_SCREEN_HEIGHT: int = 105
const MIN_BODY_SCREEN_HEIGHT: int = 90
const MID_BODY_SCREEN_HEIGHT: int = 105
const MAX_BODY_SCREEN_HEIGHT: int = 120
## Very mild warm grade; the source texture file is never modified.
const WARM_MODULATE: Color = Color(1.03, 1.01, 0.97, 1.0)

# Optional technical sway. These are tiny cosmetic offsets, not locomotion animation.
const BREATH_PERIOD_SECONDS: float = 4.2
const BREATH_SCALE_AMPLITUDE: float = 0.004
const BREATH_LIFT_SCREEN_PX: float = 0.35
const BREATH_SWAY_DEGREES: float = 0.32
const MOVE_BOB_SCREEN_PX: float = 0.7
const MOVE_BOB_RADIANS_PER_SECOND: float = 10.0

@export var technical_animation_enabled: bool = true

var _sprite: Sprite2D
var _body_screen_height: int = DEFAULT_BODY_SCREEN_HEIGHT
var _breath_time: float = 0.0
var _move_bob_time: float = 0.0
var _is_moving: bool = false
var _facing_left: bool = false
var _current_speed: float = 0.0


static func resolve_body_screen_height(px: int) -> int:
	## The prototype offers three calibrated display heights: 90, 105 and 120 px.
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


func _ready() -> void:
	_ensure_sprite()
	set_process(technical_animation_enabled)
	_apply_pose()


func _process(delta: float) -> void:
	if not technical_animation_enabled:
		return
	_breath_time = fmod(_breath_time + delta, BREATH_PERIOD_SECONDS)
	if _is_moving:
		var speed_factor: float = clampf(_current_speed / 180.0, 0.0, 1.5)
		_move_bob_time = fmod(
			_move_bob_time + delta * MOVE_BOB_RADIANS_PER_SECOND * (0.9 + 0.1 * speed_factor),
			TAU
		)
	else:
		_move_bob_time = 0.0
	_apply_pose()


func _ensure_sprite() -> void:
	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite2D"
		add_child(_sprite)
	# centered=false makes the sprite origin its top-left corner, so
	# position = -SOURCE_FOOT_ANCHOR * scale puts the soles on PlayerVisual's origin.
	_sprite.centered = false
	_sprite.flip_h = false
	_sprite.modulate = WARM_MODULATE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var source_texture: Texture2D = load(SOURCE_TEXTURE_PATH) as Texture2D
	if source_texture == null:
		push_error("PlayerVisual: could not load Luna cutout at %s" % SOURCE_TEXTURE_PATH)
		return
	_sprite.texture = source_texture


func _apply_pose() -> void:
	if _sprite == null:
		return
	# Keep the front-facing silhouette stable; never mirror or negative-scale it.
	_sprite.flip_h = false

	var breath_scale: float = 1.0
	var sway_rotation: float = 0.0
	var vertical_offset: float = 0.0
	if technical_animation_enabled:
		var breath_phase: float = TAU * _breath_time / BREATH_PERIOD_SECONDS
		breath_scale = 1.0 + BREATH_SCALE_AMPLITUDE * sin(breath_phase)
		# The second harmonic starts at zero too, so enabling never snaps the pose.
		sway_rotation = deg_to_rad(BREATH_SWAY_DEGREES) * (
			0.75 * sin(breath_phase) + 0.25 * sin(breath_phase * 2.0)
		)
		vertical_offset -= (
			(0.5 - 0.5 * cos(breath_phase)) * (BREATH_LIFT_SCREEN_PX / CAMERA_ZOOM)
		)
		if _is_moving:
			var move_wave: float = sin(_move_bob_time)
			vertical_offset -= move_wave * move_wave * (MOVE_BOB_SCREEN_PX / CAMERA_ZOOM)

	var applied_scale: float = get_sprite_scale() * breath_scale
	_sprite.scale = Vector2(applied_scale, applied_scale)
	_sprite.rotation = sway_rotation

	# Rotate/scale around the sole anchor instead of around the sprite's center.
	var transformed_anchor: Vector2 = SOURCE_FOOT_ANCHOR.rotated(sway_rotation) * applied_scale
	_sprite.position = Vector2(-transformed_anchor.x, -transformed_anchor.y + vertical_offset)


func set_body_screen_height(px: int) -> void:
	## px is the desired logical body height at CAMERA_ZOOM (90, 105 or 120).
	var resolved: int = resolve_body_screen_height(px)
	if resolved == _body_screen_height:
		_apply_pose()
		return
	_body_screen_height = resolved
	_apply_pose()
	body_screen_height_changed.emit(_body_screen_height)


func get_sprite_scale() -> float:
	## Base uniform sprite scale s = (screen_body_px / zoom) / 697.
	return (float(_body_screen_height) / CAMERA_ZOOM) / SOURCE_BODY_HEIGHT


func get_sprite_scale_vector() -> Vector2:
	## Actual current Sprite2D scale, including the tiny technical breathing scale.
	if _sprite == null:
		return Vector2.ONE * get_sprite_scale()
	return _sprite.scale


func get_body_screen_height() -> int:
	return _body_screen_height


func is_technical_animation_enabled() -> bool:
	return technical_animation_enabled


func get_visual_mirroring_enabled() -> bool:
	## Facing is logical only: the asymmetric front-facing DRAFT cutout never mirrors.
	return false


func set_technical_animation_enabled(enabled: bool) -> void:
	if technical_animation_enabled == enabled:
		if not enabled:
			_reset_pose_to_rest()
		return
	technical_animation_enabled = enabled
	_breath_time = 0.0
	_move_bob_time = 0.0
	set_process(enabled)
	if enabled:
		_apply_pose()
	else:
		_reset_pose_to_rest()


func reset_animation_phase() -> void:
	## Returns to the neutral pose; movement bob continues from zero if still moving.
	_breath_time = 0.0
	_move_bob_time = 0.0
	_apply_pose()


func set_motion_state(moving: bool, facing_left: bool, speed: float = 0.0) -> void:
	## Motion intent supplied by PlayerBody; presentation never changes physics movement.
	## facing_left is recorded for future directional art but does not mirror this cutout.
	var changed: bool = false
	if _is_moving != moving:
		_is_moving = moving
		if not moving:
			_move_bob_time = 0.0
		changed = true
	if _facing_left != facing_left:
		_facing_left = facing_left
	_current_speed = maxf(speed, 0.0)
	if changed:
		_apply_pose()


func _reset_pose_to_rest() -> void:
	_breath_time = 0.0
	_move_bob_time = 0.0
	_apply_pose()
