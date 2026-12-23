extends Control
## Transient non-blocking notice anchored above the bottom-right control cluster.
## It may widen (up to 500px) for long owner-provided wording so no text is cut off.

const Style = preload("res://scripts/ui/hud_theme.gd")

const MIN_WIDTH: float = 380.0
const MAX_WIDTH: float = 500.0
const BASE_HEIGHT: float = 42.0
const WRAP_HEIGHT: float = 66.0
const MARGIN_RIGHT: float = 32.0
const MARGIN_BOTTOM: float = 334.0
const HORIZONTAL_PADDING: float = 14.0
const FONT_SIZE: int = 15

var _label: Label
var _box_style: StyleBoxFlat
var _remaining: float = 0.0
var _toast_size: Vector2 = Vector2(MIN_WIDTH, BASE_HEIGHT)


func _init() -> void:
	name = "NoticeToast"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	_box_style = Style.dark_box(12, 0.95, 2)
	_label = Style.make_label("", FONT_SIZE, Style.CREAM, 500)
	_label.name = "ToastLabel"
	_label.anchor_left = 0.0
	_label.anchor_top = 0.0
	_label.anchor_right = 1.0
	_label.anchor_bottom = 1.0
	_label.offset_left = HORIZONTAL_PADDING
	_label.offset_top = 6.0
	_label.offset_right = -HORIZONTAL_PADDING
	_label.offset_bottom = -6.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.clip_text = false
	add_child(_label)
	_layout_for_text("")
	set_process(false)
	queue_redraw()


func show_toast(text: String, duration: float = 2.5) -> void:
	_layout_for_text(text)
	_label.text = text
	visible = true
	_remaining = duration
	set_process(duration > 0.0)
	queue_redraw()


func hide_toast() -> void:
	visible = false
	_remaining = 0.0
	set_process(false)


func get_text() -> String:
	return _label.text


func is_showing() -> bool:
	return visible


func _process(delta: float) -> void:
	if _remaining <= 0.0:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		hide_toast()


func _layout_for_text(text: String) -> void:
	var font: Font = Style.ui_font(500)
	var text_width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var width: float = clampf(ceilf(text_width) + HORIZONTAL_PADDING * 2.0 + 4.0, MIN_WIDTH, MAX_WIDTH)
	var content_width: float = width - HORIZONTAL_PADDING * 2.0
	var height: float = BASE_HEIGHT
	if text_width > content_width:
		width = MAX_WIDTH
		content_width = width - HORIZONTAL_PADDING * 2.0
		if text_width > content_width:
			height = WRAP_HEIGHT
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if height > BASE_HEIGHT else TextServer.AUTOWRAP_OFF
	_toast_size = Vector2(width, height)
	size = _toast_size
	offset_right = -MARGIN_RIGHT
	offset_bottom = -MARGIN_BOTTOM
	offset_left = offset_right - width
	offset_top = offset_bottom - height


func _draw() -> void:
	draw_style_box(_box_style, Rect2(Vector2.ZERO, _toast_size))
