extends BaseButton
## One circular 80px ability target with a centered 72px painted icon.
## Prototype 0.1 has no ability effects: clicks are reported to PrototypeHud,
## which shows an honest "not implemented" toast. No cooldown or mana is faked.

signal ability_pressed(id: String)

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(80.0, 80.0)
const HIT_RADIUS: float = 40.0
const ICON_SIZE: float = 72.0

var ability_id: String = ""
var ability_title: String = ""
var icon_texture: Texture2D

var _hovered: bool = false
var _focused: bool = false
var _pressed_visual: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = ROOT_SIZE
	size = ROOT_SIZE
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	pressed.connect(_handle_pressed)
	queue_redraw()


func configure(p_id: String, p_title: String, p_icon: Texture2D) -> void:
	ability_id = p_id
	ability_title = p_title
	icon_texture = Style.circular_texture(p_icon)
	name = "Ability_%s" % p_id
	tooltip_text = "%s — пока не реализовано" % p_title
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	return point.distance_squared_to(Vector2(40.0, 40.0)) <= HIT_RADIUS * HIT_RADIUS


func get_visual_state() -> String:
	if _pressed_visual:
		return "pressed"
	if _hovered or _focused:
		return "hover"
	return "ready"


func simulate_press() -> void:
	_handle_pressed()


func _handle_pressed() -> void:
	ability_pressed.emit(ability_id)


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
	var center: Vector2 = Vector2(40.0, 40.0)
	var scale_factor: float = 1.0
	var offset_y: float = 0.0
	var halo_alpha: float = 0.0
	match get_visual_state():
		"pressed":
			scale_factor = 0.96
			offset_y = 2.0
		"hover":
			scale_factor = 1.03
			halo_alpha = 0.22
		_:
			halo_alpha = 0.0

	if halo_alpha > 0.0:
		draw_circle(center, 39.0, Style.tint(Style.AQUA_LIGHT, halo_alpha))
	# Keep the layout box fixed; only the painted medallion scales/moves.
	draw_set_transform(center + Vector2(0.0, offset_y + 1.5), 0.0, Vector2(scale_factor, scale_factor))
	draw_circle(Vector2.ZERO, 36.2, Color(0.0, 0.0, 0.0, 0.30))
	draw_circle(Vector2.ZERO, 35.5, Style.TEAL_DEEP)
	if icon_texture != null:
		draw_texture_rect(icon_texture, Rect2(-ICON_SIZE * 0.5, -ICON_SIZE * 0.5, ICON_SIZE, ICON_SIZE), false)
	else:
		draw_circle(Vector2.ZERO, 33.0, Style.TEAL_MID)
		draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 32, Style.GOLD_LIGHT, 2.0, true)
	if _pressed_visual:
		draw_circle(Vector2.ZERO, 35.2, Color(0.0, 0.0, 0.0, 0.13))
	var ring_color: Color = Style.GOLD_LIGHT if _hovered or _focused or _pressed_visual else Style.GOLD
	draw_arc(Vector2.ZERO, 35.4, 0.0, TAU, 56, Style.GOLD_DARK, 3.4, true)
	draw_arc(Vector2.ZERO, 35.4, 0.0, TAU, 56, ring_color, 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if _hovered or _focused:
		draw_arc(center + Vector2(0.0, offset_y), 39.0, 0.0, TAU, 56, Style.AQUA_LIGHT, 2.0, true)
