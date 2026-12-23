extends BaseButton
## Large bottom-right attack button with an original procedural sword.
## Prototype 0.1 has no attack mechanics: the HUD reports the click honestly.

signal attack_pressed

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(144.0, 170.0)
const CIRCLE_CENTER: Vector2 = Vector2(72.0, 66.0)
const CIRCLE_RADIUS: float = 66.0
const LABEL_RECT: Rect2 = Rect2(26.0, 140.0, 92.0, 28.0)

var _hovered: bool = false
var _focused: bool = false
var _pressed_visual: bool = false
var _label_style: StyleBoxFlat
var _attack_label: Label


func _init() -> void:
	name = "MainAttackButton"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = ROOT_SIZE
	size = ROOT_SIZE
	tooltip_text = "Атака — пока не реализовано"
	_label_style = Style.make_box(
		Style.tint(Style.TEAL_DEEP, 0.95), Style.GOLD, 2, 14, 5, Color(0.0, 0.0, 0.0, 0.25), Vector2(0.0, 2.0)
	)
	_attack_label = Style.make_label("АТАКА", 15, Style.CREAM, 700)
	_attack_label.name = "AttackLabel"
	_attack_label.position = LABEL_RECT.position
	_attack_label.size = LABEL_RECT.size
	_attack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_attack_label)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	pressed.connect(_handle_pressed)
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	if point.distance_squared_to(CIRCLE_CENTER) <= CIRCLE_RADIUS * CIRCLE_RADIUS:
		return true
	return LABEL_RECT.has_point(point)


func get_visual_state() -> String:
	if _pressed_visual:
		return "pressed"
	if _hovered or _focused:
		return "hover"
	return "ready"


func simulate_press() -> void:
	_handle_pressed()


func _handle_pressed() -> void:
	attack_pressed.emit()


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _on_focus_entered() -> void:
	_focused = true
	queue_redraw()


func _on_focus_exited() -> void:
	_focused = false
	queue_redraw()


func _on_button_down() -> void:
	_pressed_visual = true
	queue_redraw()


func _on_button_up() -> void:
	_pressed_visual = false
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _pressed_visual:
		_pressed_visual = false
		queue_redraw()


func _draw() -> void:
	var scale_factor: float = 1.0
	var offset_y: float = 0.0
	match get_visual_state():
		"pressed":
			scale_factor = 0.96
			offset_y = 2.0
		"hover":
			scale_factor = 1.02
		_:
			pass

	# Soft aqua focus/hover halo around the medallion.
	if _hovered or _focused:
		draw_arc(CIRCLE_CENTER + Vector2(0.0, offset_y), 68.0, 0.0, TAU, 80, Style.tint(Style.AQUA_LIGHT, 0.92), 2.2, true)

	draw_set_transform(CIRCLE_CENTER + Vector2(0.0, offset_y), 0.0, Vector2(scale_factor, scale_factor))
	# Warm ivory/gold disc, drawn around local origin.
	draw_circle(Vector2(0.0, 3.5), 65.5, Color(0.0, 0.0, 0.0, 0.32))
	draw_circle(Vector2.ZERO, 66.0, Style.GOLD_DARK)
	draw_circle(Vector2.ZERO, 63.3, Style.GOLD)
	draw_circle(Vector2.ZERO, 59.8, Style.CREAM)
	draw_circle(Vector2(-14.0, -17.0), 37.0, Style.tint(Style.PAPER_LIGHT, 0.72))
	draw_arc(Vector2.ZERO, 59.8, 0.0, TAU, 80, Style.tint(Style.GOLD_DARK, 0.8), 1.5, true)
	draw_arc(Vector2.ZERO, 53.5, 0.0, TAU, 80, Style.tint(Style.GOLD, 0.50), 1.1, true)
	# Four small aqua inlays on the outer ring.
	for i: int in 4:
		var angle: float = PI * 0.25 + float(i) * PI * 0.5
		var gem: Vector2 = Vector2(cos(angle), sin(angle)) * 57.0
		draw_circle(gem, 3.2, Style.GOLD_DARK)
		draw_circle(gem, 1.9, Style.AQUA if i % 2 == 0 else Style.AQUA_LIGHT)
	_draw_sword()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Label pill under the medallion; the Label child is positioned on the same rect.
	draw_style_box(_label_style, LABEL_RECT)


func _draw_sword() -> void:
	var dir: Vector2 = Vector2(0.60, -0.80).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var guard: Vector2 = Vector2(-5.5, 13.0)
	var tip: Vector2 = guard + dir * 64.0
	var shoulder: Vector2 = guard + dir * 47.0
	var blade: PackedVector2Array = PackedVector2Array([
		guard + side * 6.4,
		shoulder + side * 4.5,
		tip,
		shoulder - side * 4.5,
		guard - side * 6.4,
	])
	draw_colored_polygon(blade, Color("#f7ebcb"))
	var outline: PackedVector2Array = PackedVector2Array(blade)
	outline.append(blade[0])
	draw_polyline(outline, Style.GOLD_DARK, 2.2, true)
	# Bright bevel and central fuller.
	draw_line(guard + dir * 12.0 + side * 2.0, shoulder + dir * 4.0 + side * 1.0, Style.PAPER_LIGHT, 2.2, true)
	draw_line(guard + dir * 7.0, guard + dir * 55.0, Style.tint(Style.GOLD_DARK, 0.52), 1.15, true)
	# Cross-guard.
	var guard_a: Vector2 = guard + side * 15.0
	var guard_b: Vector2 = guard - side * 15.0
	draw_line(guard_a, guard_b, Style.GOLD_DARK, 8.4, true)
	draw_line(guard_a, guard_b, Style.GOLD, 5.2, true)
	draw_line(guard_a + dir * 1.5, guard_b + dir * 1.5, Style.GOLD_LIGHT, 1.3, true)
	draw_circle(guard_a, 4.0, Style.GOLD_DARK)
	draw_circle(guard_a, 2.8, Style.CTA)
	draw_circle(guard_b, 4.0, Style.GOLD_DARK)
	draw_circle(guard_b, 2.8, Style.CTA)
	# Guard center gem.
	draw_circle(guard, 4.5, Style.GOLD_DARK)
	draw_circle(guard, 3.2, Style.AQUA)
	draw_circle(guard + Vector2(-1.0, -1.0), 1.1, Style.AQUA_LIGHT)
	# Grip.
	var grip_end: Vector2 = guard - dir * 20.5
	draw_line(guard - dir * 2.0, grip_end, Style.GOLD_DARK, 7.4, true)
	draw_line(guard - dir * 2.5, grip_end + dir * 1.5, Style.TEAL_MID, 4.8, true)
	for i: int in 4:
		var wrap_center: Vector2 = guard - dir * (6.0 + float(i) * 3.8)
		draw_line(wrap_center - side * 2.3, wrap_center + side * 2.3, Style.tint(Style.GOLD_LIGHT, 0.9), 1.0, true)
	# Pommel.
	var pommel: Vector2 = guard - dir * 24.0
	draw_circle(pommel, 5.8, Style.GOLD_DARK)
	draw_circle(pommel, 4.2, Style.CTA)
	draw_circle(pommel, 2.0, Style.AQUA)
