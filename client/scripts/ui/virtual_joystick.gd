extends Control
## Mouse-driven virtual stick, written directly on the canvas (no baked image).
## Output is screen-space with Y down and length clamped to 0..1; PlayerBody maps it.

signal vector_changed(value: Vector2)

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(180.0, 180.0)
const BASE_RADIUS: float = 80.0
const THUMB_RADIUS: float = 32.0
const MAX_TRAVEL: float = 48.0
const DEADZONE_PX: float = 5.8

var _value: Vector2 = Vector2.ZERO
var _thumb_offset: Vector2 = Vector2.ZERO
var _pressed: bool = false
var _hovered: bool = false


func _init() -> void:
	name = "VirtualJoystick"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = ROOT_SIZE
	size = ROOT_SIZE
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	queue_redraw()


func _center() -> Vector2:
	return size * 0.5


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_button.pressed:
			press_at(mouse_button.position)
			accept_event()
		else:
			release()
			accept_event()
	elif event is InputEventMouseMotion:
		if _pressed:
			var motion: InputEventMouseMotion = event as InputEventMouseMotion
			drag_to(motion.position)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func press_at(local_pos: Vector2) -> void:
	_pressed = true
	_update_from_pointer(local_pos)
	queue_redraw()


func drag_to(local_pos: Vector2) -> void:
	if not _pressed:
		return
	_update_from_pointer(local_pos)
	queue_redraw()


func release() -> void:
	var had_pressed: bool = _pressed
	_pressed = false
	_thumb_offset = Vector2.ZERO
	var had_value: bool = not _value.is_equal_approx(Vector2.ZERO)
	_value = Vector2.ZERO
	if had_pressed:
		queue_redraw()
	if had_value:
		vector_changed.emit(Vector2.ZERO)


func get_value() -> Vector2:
	return _value


func is_control_pressed() -> bool:
	return _pressed


func _update_from_pointer(local_pos: Vector2) -> void:
	var offset: Vector2 = local_pos - _center()
	var distance: float = offset.length()
	if distance > MAX_TRAVEL:
		offset = offset / distance * MAX_TRAVEL
		distance = MAX_TRAVEL
	_thumb_offset = offset
	var new_value: Vector2 = Vector2.ZERO
	if distance > DEADZONE_PX:
		new_value = offset / MAX_TRAVEL
		if new_value.length() > 1.0:
			new_value = new_value.normalized()
	if not new_value.is_equal_approx(_value):
		_value = new_value
		vector_changed.emit(_value)


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = _center()
	# Soft canopy so the control stays visible over both grass and bright stone.
	draw_circle(center + Vector2(0.0, 2.0), BASE_RADIUS + 2.0, Color(0.0, 0.0, 0.0, 0.22))
	draw_circle(center, BASE_RADIUS, Style.tint(Style.TEAL_DEEP, 0.62 if _hovered else 0.55))
	draw_circle(center, BASE_RADIUS - 7.0, Style.tint(Style.TEAL_MID, 0.26 if _hovered else 0.20))
	draw_arc(center, BASE_RADIUS, 0.0, TAU, 72, Style.GOLD_DARK, 4.0, true)
	draw_arc(center, BASE_RADIUS, 0.0, TAU, 72, Style.GOLD, 2.0, true)
	draw_arc(center, BASE_RADIUS - 7.0, 0.0, TAU, 72, Style.tint(Style.GOLD_LIGHT, 0.48), 1.1, true)
	draw_arc(center, 52.0, 0.0, TAU, 56, Style.tint(Style.CREAM, 0.26), 1.0, true)

	# Four gentle direction petals around the ring.
	for i: int in 4:
		var angle: float = float(i) * PI * 0.5
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		var side: Vector2 = Vector2(-dir.y, dir.x)
		var tip: Vector2 = center + dir * 66.0
		var p_left: Vector2 = center + dir * 57.0 + side * 4.2
		var p_right: Vector2 = center + dir * 57.0 - side * 4.2
		draw_colored_polygon(PackedVector2Array([tip, p_left, p_right]), Style.tint(Style.GOLD_LIGHT, 0.58))

	var thumb: Vector2 = center + _thumb_offset
	draw_circle(thumb + Vector2(0.0, 2.0), THUMB_RADIUS + 2.0, Color(0.0, 0.0, 0.0, 0.24))
	draw_circle(thumb, THUMB_RADIUS, Style.TEAL_MID)
	draw_arc(thumb, THUMB_RADIUS - 1.0, 0.0, TAU, 48, Style.GOLD_DARK, 4.4, true)
	draw_arc(thumb, THUMB_RADIUS - 1.0, 0.0, TAU, 48, Style.GOLD, 2.6, true)
	draw_arc(thumb, THUMB_RADIUS - 5.0, 0.0, TAU, 48, Style.tint(Style.GOLD_LIGHT, 0.86), 1.2, true)

	var star: PackedVector2Array = PackedVector2Array()
	for i: int in 8:
		var angle2: float = -PI * 0.5 + float(i) * PI * 0.25
		var r: float = 11.0 if i % 2 == 0 else 3.6
		star.append(thumb + Vector2(cos(angle2), sin(angle2)) * r)
	draw_colored_polygon(star, Style.GOLD_LIGHT)
	draw_circle(thumb, 2.0, Style.AQUA)
