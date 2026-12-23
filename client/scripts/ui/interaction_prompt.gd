extends Control
## Non-interactive interaction hint: keycap E + "Войти в портал".
## Visibility is owned by PrototypeHud; this control never receives mouse clicks.

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(340.0, 46.0)
const KEY_RECT: Rect2 = Rect2(14.0, 9.0, 28.0, 28.0)
const KEY_CAPTION: String = "E"
const ACTION_CAPTION: String = "Войти в портал"

var _box_style: StyleBoxFlat
var _key_style: StyleBoxFlat
var _key_label: Label
var _action_label: Label


func _init() -> void:
	name = "InteractionPrompt"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	size = ROOT_SIZE
	_box_style = Style.make_box(
		Style.tint(Style.TEAL_DEEP, 0.92),
		Style.GOLD,
		2,
		22,
		8,
		Color(0.906, 0.639, 0.341, 0.24),
		Vector2(0.0, 3.0)
	)
	_key_style = Style.make_box(Style.PAPER_LIGHT, Style.GOLD, 2, 6, 2, Color(0.0, 0.0, 0.0, 0.22), Vector2(0.0, 1.0))
	_key_label = Style.make_label(KEY_CAPTION, 15, Style.INK, 700)
	_key_label.name = "PromptKeyLabel"
	_key_label.position = KEY_RECT.position
	_key_label.size = KEY_RECT.size
	_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_key_label)
	_action_label = Style.make_label(ACTION_CAPTION, 17, Style.CREAM, 600)
	_action_label.name = "PromptActionLabel"
	_action_label.position = Vector2(52.0, 0.0)
	_action_label.size = Vector2(274.0, ROOT_SIZE.y)
	add_child(_action_label)
	queue_redraw()


func get_prompt_text() -> String:
	return "[%s] %s" % [KEY_CAPTION, ACTION_CAPTION]


func _draw() -> void:
	draw_style_box(_box_style, Rect2(Vector2.ZERO, ROOT_SIZE))
	draw_style_box(_key_style, KEY_RECT)
	draw_line(
		KEY_RECT.position + Vector2(6.0, 3.0),
		Vector2(KEY_RECT.end.x - 6.0, KEY_RECT.position.y + 3.0),
		Style.tint(Style.PAPER, 0.55),
		1.0,
		true
	)
