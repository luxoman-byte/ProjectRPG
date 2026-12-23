extends Control
## Modal portal dialog for Prototype 0.1. Owner wording is exact and must not drift.
## Esc/F4 are routed by GameRoot / PrototypeHud; this control only handles buttons.

signal continue_pressed
signal close_requested

const Style = preload("res://scripts/ui/hud_theme.gd")

const CARD_SIZE: Vector2 = Vector2(560.0, 290.0)
const TITLE_TEXT: String = "Древние врата"
const BODY_TEXT: String = "Врата откликаются на присутствие Луны. Перейти к следующей локации?"
const CONTINUE_TEXT: String = "Продолжить"
const CANCEL_TEXT: String = "Отмена"
const CLOSE_GLYPH: String = "×"

var _scrim: ColorRect
var _card: Panel
var _inner_frame: Panel
var _title_label: Label
var _divider_left: ColorRect
var _divider_right: ColorRect
var _divider_gem: Panel
var _body_label: Label
var _status_label: Label
var _continue_button: Button
var _cancel_button: Button
var _close_button: Button


func _init() -> void:
	name = "PortalDialog"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build_children()


func _build_children() -> void:
	_scrim = ColorRect.new()
	_scrim.name = "DialogScrim"
	_scrim.color = Style.SCRIM
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.anchor_left = 0.0
	_scrim.anchor_top = 0.0
	_scrim.anchor_right = 1.0
	_scrim.anchor_bottom = 1.0
	_scrim.offset_left = 0.0
	_scrim.offset_top = 0.0
	_scrim.offset_right = 0.0
	_scrim.offset_bottom = 0.0
	add_child(_scrim)

	_card = Panel.new()
	_card.name = "DialogCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.anchor_left = 0.5
	_card.anchor_top = 0.5
	_card.anchor_right = 0.5
	_card.anchor_bottom = 0.5
	_card.offset_left = -CARD_SIZE.x * 0.5
	_card.offset_top = -CARD_SIZE.y * 0.5
	_card.offset_right = CARD_SIZE.x * 0.5
	_card.offset_bottom = CARD_SIZE.y * 0.5
	_card.add_theme_stylebox_override("panel", Style.card_box(22, 12))
	add_child(_card)

	_inner_frame = Panel.new()
	_inner_frame.name = "DialogInnerFrame"
	_inner_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inner_frame.anchor_left = 0.0
	_inner_frame.anchor_top = 0.0
	_inner_frame.anchor_right = 1.0
	_inner_frame.anchor_bottom = 1.0
	_inner_frame.offset_left = 6.0
	_inner_frame.offset_top = 6.0
	_inner_frame.offset_right = -6.0
	_inner_frame.offset_bottom = -6.0
	_inner_frame.add_theme_stylebox_override("panel", Style.border_box(Style.tint(Style.GOLD_LIGHT, 0.62), 1, 17))
	_card.add_child(_inner_frame)

	_title_label = Style.make_label(TITLE_TEXT, 28, Style.INK, 700, true)
	_title_label.name = "DialogTitleLabel"
	_title_label.position = Vector2(40.0, 22.0)
	_title_label.size = Vector2(480.0, 40.0)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(_title_label)

	_divider_left = ColorRect.new()
	_divider_left.name = "DialogDividerLeft"
	_divider_left.color = Style.tint(Style.GOLD_DARK, 0.55)
	_divider_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider_left.position = Vector2(64.0, 73.0)
	_divider_left.size = Vector2(190.0, 1.0)
	_card.add_child(_divider_left)

	_divider_right = ColorRect.new()
	_divider_right.name = "DialogDividerRight"
	_divider_right.color = Style.tint(Style.GOLD_DARK, 0.55)
	_divider_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider_right.position = Vector2(306.0, 73.0)
	_divider_right.size = Vector2(190.0, 1.0)
	_card.add_child(_divider_right)

	_divider_gem = Panel.new()
	_divider_gem.name = "DialogDividerGem"
	_divider_gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider_gem.position = Vector2(276.0, 67.0)
	_divider_gem.size = Vector2(12.0, 12.0)
	_divider_gem.pivot_offset = Vector2(6.0, 6.0)
	_divider_gem.rotation = deg_to_rad(45.0)
	_divider_gem.add_theme_stylebox_override("panel", Style.make_box(Style.CTA, Style.GOLD_LIGHT, 1, 2))
	_card.add_child(_divider_gem)

	_body_label = Style.make_label("", 16, Style.INK, 400)
	_body_label.name = "DialogBodyLabel"
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.position = Vector2(48.0, 84.0)
	_body_label.size = Vector2(464.0, 52.0)
	_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body_label.text = BODY_TEXT
	_card.add_child(_body_label)

	_status_label = Style.make_label("", 15, Style.ERROR_INK, 600)
	_status_label.name = "DialogStatusLabel"
	_status_label.position = Vector2(44.0, 140.0)
	_status_label.size = Vector2(472.0, 24.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.clip_text = false
	_card.add_child(_status_label)

	_continue_button = _make_button(CONTINUE_TEXT, true)
	_continue_button.name = "ContinueButton"
	_continue_button.position = Vector2(106.0, 190.0)
	_continue_button.size = Vector2(160.0, 48.0)
	_card.add_child(_continue_button)
	_continue_button.pressed.connect(_on_continue_button_pressed)

	_cancel_button = _make_button(CANCEL_TEXT, false)
	_cancel_button.name = "CancelButton"
	_cancel_button.position = Vector2(294.0, 190.0)
	_cancel_button.size = Vector2(160.0, 48.0)
	_card.add_child(_cancel_button)
	_cancel_button.pressed.connect(_on_cancel_button_pressed)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = CLOSE_GLYPH
	_close_button.tooltip_text = "Закрыть (Esc)"
	_close_button.position = Vector2(504.0, 10.0)
	_close_button.size = Vector2(44.0, 44.0)
	_close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_button.focus_mode = Control.FOCUS_ALL
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.add_theme_font_override("font", Style.ui_font(600))
	_close_button.add_theme_font_size_override("font_size", 24)
	_close_button.add_theme_color_override("font_color", Style.INK_MUTED)
	_close_button.add_theme_color_override("font_hover_color", Style.INK)
	_close_button.add_theme_color_override("font_pressed_color", Style.INK)
	_close_button.add_theme_color_override("font_focus_color", Style.INK)
	_close_button.add_theme_stylebox_override("normal", Style.make_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 22))
	_close_button.add_theme_stylebox_override("hover", Style.make_box(Style.tint(Style.PAPER_LIGHT, 0.82), Style.GOLD, 1, 22))
	_close_button.add_theme_stylebox_override("pressed", Style.make_box(Style.tint(Style.CTA_PRESSED, 0.34), Style.GOLD, 1, 22))
	_close_button.add_theme_stylebox_override("focus", Style.make_box(Color(0.0, 0.0, 0.0, 0.0), Style.AQUA_LIGHT, 2, 22))
	_card.add_child(_close_button)
	_close_button.pressed.connect(_on_close_button_pressed)


func _make_button(caption: String, primary: bool) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", Style.ui_font(700 if primary else 600))
	button.add_theme_font_size_override("font_size", 16)
	var text_color: Color = Style.CTA_TEXT if primary else Style.INK
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color)
	button.add_theme_color_override("font_pressed_color", text_color)
	button.add_theme_color_override("font_focus_color", text_color)
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	if primary:
		normal = Style.make_box(Style.CTA, Style.GOLD_DARK, 1, 14, 4, Color(0.0, 0.0, 0.0, 0.22), Vector2(0.0, 2.0))
		hover = Style.make_box(Style.CTA_HOVER, Style.GOLD_DARK, 1, 14, 5, Color(0.0, 0.0, 0.0, 0.24), Vector2(0.0, 2.0))
		pressed = Style.make_box(Style.CTA_PRESSED, Style.GOLD_DARK, 1, 14, 2, Color(0.0, 0.0, 0.0, 0.22), Vector2(0.0, 1.0))
	else:
		normal = Style.make_box(Style.PAPER_LIGHT, Style.GOLD, 2, 14, 3, Color(0.0, 0.0, 0.0, 0.18), Vector2(0.0, 2.0))
		hover = Style.make_box(Style.CREAM, Style.GOLD_DARK, 2, 14, 4, Color(0.0, 0.0, 0.0, 0.20), Vector2(0.0, 2.0))
		pressed = Style.make_box(Color("#ead7af"), Style.GOLD_DARK, 2, 14, 1, Color(0.0, 0.0, 0.0, 0.18), Vector2(0.0, 1.0))
	var focus: StyleBoxFlat = Style.make_box(Style.tint(Style.AQUA_LIGHT, 0.10), Style.AQUA_LIGHT, 2, 14)
	for box: StyleBoxFlat in [normal, hover, pressed, focus]:
		box.content_margin_left = 14.0
		box.content_margin_right = 14.0
		box.content_margin_top = 8.0
		box.content_margin_bottom = 8.0
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	return button


func open_dialog() -> void:
	if visible:
		return
	visible = true
	_status_label.text = ""
	_set_focus_cycle()
	if _continue_button.is_inside_tree():
		_continue_button.call_deferred("grab_focus")


func close_dialog() -> void:
	if not visible:
		return
	if _continue_button.has_focus():
		_continue_button.release_focus()
	elif _cancel_button.has_focus():
		_cancel_button.release_focus()
	elif _close_button.has_focus():
		_close_button.release_focus()
	visible = false
	_status_label.text = ""


func is_dialog_open() -> bool:
	return visible


func set_inline_status(text: String) -> void:
	_status_label.text = text


func get_inline_status() -> String:
	return _status_label.text


func get_title_text() -> String:
	return _title_label.text


func get_body_text() -> String:
	return _body_label.text


func get_button_texts() -> Dictionary:
	return {
		"continue": _continue_button.text,
		"cancel": _cancel_button.text,
		"close": _close_button.text,
	}


func simulate_continue() -> void:
	if visible:
		_on_continue_button_pressed()


func simulate_cancel() -> void:
	if visible:
		_on_cancel_button_pressed()


func _set_focus_cycle() -> void:
	if not is_inside_tree():
		return
	_continue_button.focus_next = _continue_button.get_path_to(_cancel_button)
	_continue_button.focus_previous = _continue_button.get_path_to(_close_button)
	_cancel_button.focus_next = _cancel_button.get_path_to(_close_button)
	_cancel_button.focus_previous = _cancel_button.get_path_to(_continue_button)
	_close_button.focus_next = _close_button.get_path_to(_continue_button)
	_close_button.focus_previous = _close_button.get_path_to(_cancel_button)


func _on_continue_button_pressed() -> void:
	continue_pressed.emit()


func _on_cancel_button_pressed() -> void:
	close_requested.emit()


func _on_close_button_pressed() -> void:
	close_requested.emit()
