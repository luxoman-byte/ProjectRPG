extends Control
## Optional F6 debug overlay. It only formats actual values pushed by PrototypeHud;
## missing measurements are shown as an em dash, never as invented numbers.

const Style = preload("res://scripts/ui/hud_theme.gd")

const ROOT_SIZE: Vector2 = Vector2(420.0, 200.0)
const ROW_START_Y: float = 30.0
const ROW_STEP: float = 20.0
const ROW_KEYS: Array[String] = [
	"fps", "viewport", "player", "feet", "body", "camera", "speed", "interaction"
]
const ROW_CAPTIONS: Array[String] = [
	"FPS", "Окно", "Игрок", "Стопы", "Тело", "Камера", "Скорость", "Взаимодействие"
]
const ROW_NAMES: Array[String] = [
	"DebugFPS", "DebugViewport", "DebugPlayerPos", "DebugFeet",
	"DebugBodySize", "DebugCameraMode", "DebugSpeed", "DebugInteraction"
]

var _value_labels: Dictionary = {}
var _last_values: Dictionary = {}
var _background_style: StyleBoxFlat
var _header_label: Label


func _init() -> void:
	name = "CameraDebugPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	size = ROOT_SIZE
	_background_style = Style.dark_box(14, 0.92, 2)
	_header_label = Style.make_label("F6 · ОТЛАДКА КАМЕРЫ", 14, Style.GOLD_LIGHT, 700)
	_header_label.name = "DebugHeader"
	_header_label.position = Vector2(12.0, 7.0)
	_header_label.size = Vector2(396.0, 20.0)
	add_child(_header_label)
	for i: int in ROW_KEYS.size():
		var y: float = ROW_START_Y + float(i) * ROW_STEP
		var key_label: Label = Style.make_label(ROW_CAPTIONS[i], 14, Style.GOLD_LIGHT, 600)
		key_label.name = "DebugKey%s" % ROW_KEYS[i].capitalize()
		key_label.position = Vector2(12.0, y)
		key_label.size = Vector2(132.0, 19.0)
		key_label.clip_text = true
		key_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(key_label)
		var value_label: Label = Style.make_label("—", 14, Style.CREAM, 400)
		value_label.name = ROW_NAMES[i]
		value_label.position = Vector2(150.0, y)
		value_label.size = Vector2(258.0, 19.0)
		value_label.clip_text = true
		value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(value_label)
		_value_labels[ROW_KEYS[i]] = value_label
		_last_values[ROW_KEYS[i]] = "—"
	queue_redraw()


func set_snapshot(snapshot: Dictionary) -> void:
	for key: String in ROW_KEYS:
		var raw: Variant = snapshot.get(key, "—")
		var value: String = str(raw) if raw != null else "—"
		if value.is_empty():
			value = "—"
		if str(_last_values.get(key, "")) == value:
			continue
		_last_values[key] = value
		var label: Label = _value_labels[key] as Label
		label.text = value


func get_lines() -> Dictionary:
	return _last_values.duplicate()


func _draw() -> void:
	draw_style_box(_background_style, Rect2(Vector2.ZERO, ROOT_SIZE))
	draw_line(Vector2(12.0, 28.0), Vector2(ROOT_SIZE.x - 12.0, 28.0), Style.tint(Style.GOLD_LIGHT, 0.30), 1.0, true)
