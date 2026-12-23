extends Control
## Compact local system log. No multiplayer, fake players or invented channels.

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(448.0, 124.0)
const MAX_HISTORY: int = 60
const VISIBLE_ROWS: int = 3
const ROW_HEIGHT: float = 21.0
const FIRST_ROW_Y: float = 37.0
const ROW_STEP: float = 22.0
const SYSTEM_LABEL: String = "Система"

var _messages: Array[String] = []
var _background_style: StyleBoxFlat
var _header_label: Label
var _tag_labels: Array[Label] = []
var _message_labels: Array[Label] = []


func _init() -> void:
	name = "ChatPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = ROOT_SIZE
	_background_style = Style.dark_box(16, 0.92, 2)
	_build_children()
	queue_redraw()


func _build_children() -> void:
	_header_label = Style.make_label("Системный чат", 15, Style.GOLD_LIGHT, 600)
	_header_label.name = "ChatHeader"
	_header_label.position = Vector2(32.0, 8.0)
	_header_label.size = Vector2(300.0, 20.0)
	add_child(_header_label)
	for i: int in VISIBLE_ROWS:
		var tag: Label = Style.make_label(SYSTEM_LABEL, 14, Style.GOLD_LIGHT, 600)
		tag.name = "ChatTag%d" % i
		tag.position = Vector2(14.0, FIRST_ROW_Y + float(i) * ROW_STEP)
		tag.size = Vector2(64.0, ROW_HEIGHT)
		add_child(tag)
		_tag_labels.append(tag)

		var line: Label = Style.make_label("", 15, Style.CREAM, 400)
		line.name = "ChatMessage%d" % i
		line.position = Vector2(82.0, FIRST_ROW_Y + float(i) * ROW_STEP)
		line.size = Vector2(352.0, ROW_HEIGHT)
		line.clip_text = true
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(line)
		_message_labels.append(line)
	_refresh_rows()


func push_system_message(text: String) -> void:
	var body: String = _strip_system_prefix(text)
	if body.is_empty():
		return
	_messages.append(body)
	while _messages.size() > MAX_HISTORY:
		_messages.pop_front()
	_refresh_rows()


func clear_messages() -> void:
	_messages.clear()
	_refresh_rows()


func get_messages() -> Array:
	var result: Array = []
	for body: String in _messages:
		result.append("%s: %s" % [SYSTEM_LABEL, body])
	return result


func get_visible_lines() -> Array:
	var visible_count: int = mini(VISIBLE_ROWS, _messages.size())
	var start: int = _messages.size() - visible_count
	var result: Array = []
	for i: int in range(start, _messages.size()):
		result.append("%s: %s" % [SYSTEM_LABEL, _messages[i]])
	return result


func _strip_system_prefix(text: String) -> String:
	var body: String = text.strip_edges()
	if body.begins_with("Система:"):
		body = body.substr("Система:".length()).strip_edges()
	return body


func _refresh_rows() -> void:
	for i: int in VISIBLE_ROWS:
		var index: int = _messages.size() - VISIBLE_ROWS + i
		var present: bool = index >= 0
		_tag_labels[i].visible = present
		_message_labels[i].visible = present
		if present:
			_tag_labels[i].text = SYSTEM_LABEL
			_message_labels[i].text = _messages[index]
		else:
			_message_labels[i].text = ""


func _draw() -> void:
	draw_style_box(_background_style, Rect2(Vector2.ZERO, ROOT_SIZE))
	draw_line(Vector2(14.0, 33.0), Vector2(ROOT_SIZE.x - 14.0, 33.0), Style.tint(Style.GOLD_LIGHT, 0.35), 1.0, true)
	# Small header diamond.
	var c: Vector2 = Vector2(20.0, 18.0)
	var diamond: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.0, -5.0), c + Vector2(5.0, 0.0), c + Vector2(0.0, 5.0), c + Vector2(-5.0, 0.0)
	])
	draw_colored_polygon(diamond, Style.GOLD_LIGHT)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(0.0, -3.0), c + Vector2(3.0, 0.0), c + Vector2(0.0, 3.0), c + Vector2(-3.0, 0.0)
	]), Style.AQUA)
