extends Control
## Current objective card. The text is live UI content, not baked into the background.

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(288.0, 136.0)
const DEFAULT_TITLE: String = "Первые шаги в городе"
const DEFAULT_OBJECTIVE: String = "Осмотрите площадь и найдите Древние врата."

var _eyebrow_label: Label
var _title_label: Label
var _objective_label: Label
var _card_style: StyleBoxFlat
var _inner_style: StyleBoxFlat
var _title: String = DEFAULT_TITLE
var _objective: String = DEFAULT_OBJECTIVE


func _init() -> void:
	name = "QuestCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = ROOT_SIZE
	_card_style = Style.card_box(18)
	_inner_style = Style.border_box(Style.tint(Style.GOLD_LIGHT, 0.55), 1, 15)
	_build_children()
	queue_redraw()


func _build_children() -> void:
	_eyebrow_label = Style.make_label("ТЕКУЩЕЕ ЗАДАНИЕ", 14, Style.EYEBROW_INK, 700)
	_eyebrow_label.name = "QuestEyebrow"
	_eyebrow_label.position = Vector2(32.0, 9.0)
	_eyebrow_label.size = Vector2(244.0, 20.0)
	add_child(_eyebrow_label)

	_title_label = Style.make_label(_title, 20, Style.INK, 700, true)
	_title_label.name = "QuestTitle"
	_title_label.position = Vector2(16.0, 32.0)
	_title_label.size = Vector2(256.0, 28.0)
	_title_label.clip_text = true
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_title_label)

	_objective_label = Style.make_label("", 15, Style.INK, 400)
	_objective_label.name = "QuestObjective"
	# Enable wrapping before setting size/text so the Label's minimum width is
	# computed from wrapped lines rather than from the full unwrapped sentence.
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.position = Vector2(16.0, 64.0)
	_objective_label.size = Vector2(256.0, 58.0)
	_objective_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_objective_label.text = _objective
	add_child(_objective_label)


func set_quest(p_title: String, p_objective: String) -> void:
	if _title == p_title and _objective == p_objective:
		return
	_title = p_title
	_objective = p_objective
	_title_label.text = _title
	_objective_label.text = _objective
	queue_redraw()


func get_quest() -> Dictionary:
	return {"title": _title, "objective": _objective}


func _draw() -> void:
	draw_style_box(_card_style, Rect2(Vector2.ZERO, ROOT_SIZE))
	draw_style_box(_inner_style, Rect2(4.0, 4.0, ROOT_SIZE.x - 8.0, ROOT_SIZE.y - 8.0))

	# Small aqua-and-gold quest diamond beside the eyebrow.
	var c: Vector2 = Vector2(20.0, 19.0)
	var diamond: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.0, -7.0),
		c + Vector2(7.0, 0.0),
		c + Vector2(0.0, 7.0),
		c + Vector2(-7.0, 0.0),
	])
	draw_colored_polygon(diamond, Style.GOLD_DARK)
	var inner_diamond: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.0, -5.0),
		c + Vector2(5.0, 0.0),
		c + Vector2(0.0, 5.0),
		c + Vector2(-5.0, 0.0),
	])
	draw_colored_polygon(inner_diamond, Style.AQUA)
	draw_line(c + Vector2(-2.5, -1.5), c + Vector2(0.0, -3.0), Style.AQUA_LIGHT, 1.0, true)
