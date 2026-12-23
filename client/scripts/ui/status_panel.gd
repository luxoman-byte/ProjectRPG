extends Control
## Hero status cluster: circular portrait, name, level, dynamic HP/MP bars.
## Values are pushed from PlayerState by PrototypeHud; this node never mutates play data.

const Style = preload("res://scripts/ui/hud_theme.gd")
const PORTRAIT_PATH: String = "res://prototype_assets/ui/portrait_luna_round_draft.png"

const ROOT_SIZE: Vector2 = Vector2(406.0, 108.0)
const CARD_RECT: Rect2 = Rect2(90.0, 0.0, 316.0, 108.0)
const PORTRAIT_CENTER: Vector2 = Vector2(50.0, 50.0)
const HP_BAR_RECT: Rect2 = Rect2(126.0, 60.0, 264.0, 18.0)
const MP_BAR_RECT: Rect2 = Rect2(126.0, 82.0, 264.0, 18.0)
const LEVEL_BADGE_RECT: Rect2 = Rect2(314.0, 12.0, 76.0, 28.0)

var _name_label: Label
var _title_label: Label
var _level_label: Label
var _hp_caption: Label
var _hp_value: Label
var _mp_caption: Label
var _mp_value: Label
var _portrait_rect: TextureRect
var _fallback_monogram: Label
var _track_style: StyleBoxFlat
var _hp_fill_style: StyleBoxFlat
var _mp_fill_style: StyleBoxFlat
var _card_style: StyleBoxFlat
var _level_style: StyleBoxFlat

var _display_name: String = "Луна"
var _title: String = "Хранительница звёзд"
var _level: int = 25
var _hp: int = 12480
var _max_hp: int = 12480
var _mp: int = 7640
var _max_mp: int = 8650
var _hp_ratio: float = 1.0
var _mp_ratio: float = 0.883237


func _init() -> void:
	name = "StatusPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = ROOT_SIZE
	_track_style = Style.make_box(Style.HP_TRACK, Color(0.0, 0.0, 0.0, 0.25), 1, 9)
	_hp_fill_style = Style.make_box(Style.HP_FILL, Color(0.0, 0.0, 0.0, 0.0), 0, 9)
	_mp_fill_style = Style.make_box(Style.MP_FILL, Color(0.0, 0.0, 0.0, 0.0), 0, 9)
	_card_style = Style.card_box(20)
	_level_style = Style.gold_box(14)
	_build_children()
	_refresh_texts()
	queue_redraw()


func _build_children() -> void:
	_portrait_rect = TextureRect.new()
	_portrait_rect.name = "Portrait"
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_portrait_rect.position = Vector2(4.0, 4.0)
	_portrait_rect.size = Vector2(92.0, 92.0)
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture = load(PORTRAIT_PATH) as Texture2D
	add_child(_portrait_rect)

	_fallback_monogram = Style.make_label("Л", 40, Style.GOLD_LIGHT, 700, true)
	_fallback_monogram.name = "PortraitFallbackMonogram"
	_fallback_monogram.position = Vector2(4.0, 4.0)
	_fallback_monogram.size = Vector2(92.0, 92.0)
	_fallback_monogram.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback_monogram.visible = _portrait_rect.texture == null
	add_child(_fallback_monogram)

	_name_label = Style.make_label("Луна", 27, Style.INK, 700, true)
	_name_label.name = "NameLabel"
	_name_label.position = Vector2(126.0, 3.0)
	_name_label.size = Vector2(190.0, 32.0)
	add_child(_name_label)

	_title_label = Style.make_label("Хранительница звёзд", 14, Style.INK_MUTED, 400)
	_title_label.name = "TitleLabel"
	_title_label.position = Vector2(126.0, 37.0)
	_title_label.size = Vector2(190.0, 18.0)
	_title_label.clip_text = true
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_title_label)

	_level_label = Style.make_label("УР. 25", 15, Style.CTA_TEXT, 600)
	_level_label.name = "LevelLabel"
	_level_label.position = LEVEL_BADGE_RECT.position
	_level_label.size = LEVEL_BADGE_RECT.size
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_level_label)

	_hp_caption = Style.make_label("HP", 14, Style.CREAM, 600)
	_hp_caption.name = "HpCaption"
	_hp_caption.position = Vector2(136.0, HP_BAR_RECT.position.y)
	_hp_caption.size = Vector2(32.0, HP_BAR_RECT.size.y)
	add_child(_hp_caption)

	_hp_value = Style.make_label("", 14, Style.CREAM, 600)
	_hp_value.name = "HpValue"
	_hp_value.position = Vector2(230.0, HP_BAR_RECT.position.y)
	_hp_value.size = Vector2(150.0, HP_BAR_RECT.size.y)
	_hp_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_hp_value)

	_mp_caption = Style.make_label("MP", 14, Style.CREAM, 600)
	_mp_caption.name = "MpCaption"
	_mp_caption.position = Vector2(136.0, MP_BAR_RECT.position.y)
	_mp_caption.size = Vector2(32.0, MP_BAR_RECT.size.y)
	add_child(_mp_caption)

	_mp_value = Style.make_label("", 14, Style.CREAM, 600)
	_mp_value.name = "MpValue"
	_mp_value.position = Vector2(230.0, MP_BAR_RECT.position.y)
	_mp_value.size = Vector2(150.0, MP_BAR_RECT.size.y)
	_mp_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_mp_value)


func set_identity(p_display_name: String, p_title: String, p_level: int) -> void:
	var changed: bool = false
	if _display_name != p_display_name:
		_display_name = p_display_name
		changed = true
	if _title != p_title:
		_title = p_title
		changed = true
	if _level != p_level:
		_level = p_level
		changed = true
	if changed:
		_refresh_texts()


func set_vitals(p_hp: int, p_max_hp: int, p_mp: int, p_max_mp: int) -> void:
	var new_hp_ratio: float = _ratio(p_hp, p_max_hp)
	var new_mp_ratio: float = _ratio(p_mp, p_max_mp)
	var changed: bool = false
	if _hp != p_hp or _max_hp != p_max_hp or _mp != p_mp or _max_mp != p_max_mp:
		_hp = p_hp
		_max_hp = p_max_hp
		_mp = p_mp
		_max_mp = p_max_mp
		changed = true
	if not is_equal_approx(_hp_ratio, new_hp_ratio) or not is_equal_approx(_mp_ratio, new_mp_ratio):
		_hp_ratio = new_hp_ratio
		_mp_ratio = new_mp_ratio
		changed = true
	if changed:
		_refresh_texts()
		queue_redraw()


func get_vitals_text() -> Dictionary:
	return {
		"hp": _hp_value.text,
		"mp": _mp_value.text,
		"hp_raw": "%d / %d" % [_hp, _max_hp],
		"mp_raw": "%d / %d" % [_mp, _max_mp],
	}


func get_bar_ratios() -> Vector2:
	return Vector2(_hp_ratio, _mp_ratio)


func _ratio(value: int, maximum: int) -> float:
	if maximum <= 0:
		return 0.0
	return clampf(float(value) / float(maximum), 0.0, 1.0)


func _refresh_texts() -> void:
	if _name_label == null:
		return
	_name_label.text = _display_name
	_title_label.text = _title
	_title_label.visible = not _title.is_empty()
	_level_label.text = "УР. %d" % _level
	_hp_value.text = "%s / %s" % [Style.format_int(_hp), Style.format_int(_max_hp)]
	_mp_value.text = "%s / %s" % [Style.format_int(_mp), Style.format_int(_max_mp)]


func _draw() -> void:
	# Parchment card sits to the right of the portrait, slightly overlapped by it.
	draw_style_box(_card_style, CARD_RECT)
	# A thin warm inner line keeps the edge readable on bright and dark scenery.
	var inner: StyleBoxFlat = Style.border_box(Style.tint(Style.GOLD_LIGHT, 0.65), 1, 17)
	draw_style_box(inner, Rect2(CARD_RECT.position + Vector2(4.0, 4.0), CARD_RECT.size - Vector2(8.0, 8.0)))

	# Medallion backing and rings are behind the circular portrait child.
	draw_circle(PORTRAIT_CENTER, 50.0, Style.GOLD_DARK)
	draw_circle(PORTRAIT_CENTER, 48.5, Style.GOLD)
	draw_circle(PORTRAIT_CENTER, 46.2, Style.TEAL_DEEP)
	draw_arc(PORTRAIT_CENTER, 48.0, 0.0, TAU, 64, Style.GOLD_DARK, 1.5, true)
	draw_arc(PORTRAIT_CENTER, 44.3, 0.0, TAU, 64, Style.AQUA_LIGHT, 1.2, true)

	# Level badge.
	draw_style_box(_level_style, LEVEL_BADGE_RECT)
	draw_line(
		Vector2(LEVEL_BADGE_RECT.position.x + 9.0, LEVEL_BADGE_RECT.position.y + 3.0),
		Vector2(LEVEL_BADGE_RECT.end.x - 9.0, LEVEL_BADGE_RECT.position.y + 3.0),
		Style.tint(Style.PAPER_LIGHT, 0.55),
		1.0,
		true
	)

	# HP and MP bars.
	_draw_bar(HP_BAR_RECT, _hp_ratio, _hp_fill_style)
	_draw_bar(MP_BAR_RECT, _mp_ratio, _mp_fill_style)


func _draw_bar(bar_rect: Rect2, ratio: float, fill_style: StyleBoxFlat) -> void:
	draw_style_box(_track_style, bar_rect)
	if ratio <= 0.001:
		return
	var fill_width: float = maxf(1.0, bar_rect.size.x * clampf(ratio, 0.0, 1.0))
	draw_style_box(fill_style, Rect2(bar_rect.position, Vector2(fill_width, bar_rect.size.y)))
