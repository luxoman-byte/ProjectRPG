extends RefCounted
## Shared visual tokens, system fonts and small UI helpers for Prototype 0.1 HUD.
## This is presentation only: no gameplay state lives here.

const INK: Color = Color("#17333c")
const INK_MUTED: Color = Color("#5a4a36")
const PAPER: Color = Color("#f8ecd2")
const PAPER_LIGHT: Color = Color("#fff8e4")
const GOLD: Color = Color("#d3a457")
const GOLD_LIGHT: Color = Color("#ffe8a6")
const GOLD_DARK: Color = Color("#68451e")
const TEAL_DEEP: Color = Color("#0c2b37")
const TEAL_MID: Color = Color("#1c4f5a")
const AQUA: Color = Color("#31bcc1")
const AQUA_LIGHT: Color = Color("#6ee8e4")
const CREAM: Color = Color("#fff4d6")
const HP_FILL: Color = Color("#b4435a")
const HP_GLOSS: Color = Color("#d25b72")
const HP_TRACK: Color = Color("#402a33")
const MP_FILL: Color = Color("#176b82")
const MP_GLOSS: Color = Color("#2897ad")
const MP_TRACK: Color = Color("#15343e")
const CTA: Color = Color("#e5b15b")
const CTA_HOVER: Color = Color("#f4c977")
const CTA_PRESSED: Color = Color("#c6903e")
const CTA_TEXT: Color = Color("#2a1a0c")
const ERROR_INK: Color = Color("#8a3e3e")
const SCRIM: Color = Color(0.024, 0.086, 0.114, 0.68)
const EYEBROW_INK: Color = Color("#6b4a24")
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.28)

static var _fonts: Dictionary = {}


static func tint(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))


static func ui_font(weight: int = 400) -> SystemFont:
	var key: String = "ui_%d" % weight
	if _fonts.has(key):
		return _fonts[key] as SystemFont
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Arial"])
	font.font_weight = weight
	font.allow_system_fallback = true
	_fonts[key] = font
	return font


static func display_font(weight: int = 700) -> SystemFont:
	var key: String = "display_%d" % weight
	if _fonts.has(key):
		return _fonts[key] as SystemFont
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Cambria", "Noto Serif", "Times New Roman"])
	font.font_weight = weight
	font.allow_system_fallback = true
	_fonts[key] = font
	return font


static func make_label(
		text_value: String,
		font_size: int,
		color: Color,
		weight: int = 400,
		display: bool = false
) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", display_font(weight) if display else ui_font(weight))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


static func make_box(
		bg: Color,
		border_color: Color = Color(0.0, 0.0, 0.0, 0.0),
		border_width: int = 0,
		radius: int = 0,
		shadow_size: int = 0,
		shadow_color: Color = Color(0.0, 0.0, 0.0, 0.0),
		shadow_offset: Vector2 = Vector2.ZERO
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border_color
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.anti_aliasing = true
	if shadow_size > 0:
		box.shadow_size = shadow_size
		box.shadow_color = shadow_color
		box.shadow_offset = shadow_offset
	return box


static func card_box(radius: int = 18, shadow_size: int = 8) -> StyleBoxFlat:
	return make_box(PAPER, GOLD, 2, radius, shadow_size, SHADOW, Vector2(0.0, 3.0))


static func dark_box(radius: int = 16, alpha: float = 0.92, border_width: int = 2) -> StyleBoxFlat:
	return make_box(tint(TEAL_DEEP, alpha), GOLD, border_width, radius, 6, Color(0.0, 0.0, 0.0, 0.25), Vector2(0.0, 2.0))


static func gold_box(radius: int = 14) -> StyleBoxFlat:
	return make_box(CTA, GOLD_DARK, 1, radius, 3, Color(0.0, 0.0, 0.0, 0.2), Vector2(0.0, 2.0))


static func border_box(border_color: Color, border_width: int, radius: int) -> StyleBoxFlat:
	return make_box(Color(0.0, 0.0, 0.0, 0.0), border_color, border_width, radius)


static func format_int(value: int) -> String:
	var negative: bool = value < 0
	var digits: String = str(-value if negative else value)
	var grouped: String = ""
	while digits.length() > 3:
		grouped = "\u00a0" + digits.right(3) + grouped
		digits = digits.left(digits.length() - 3)
	grouped = digits + grouped
	return ("-" if negative else "") + grouped


## Returns a display-only circular crop of a square icon (alpha mask with a
## narrow antialiased edge). Source files stay untouched; no HUD PNG is baked.
static func circular_texture(source: Texture2D) -> Texture2D:
	if source == null:
		return null
	var image: Image = source.get_image()
	if image == null:
		return source
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var w: int = image.get_width()
	var h: int = image.get_height()
	var radius: float = float(mini(w, h)) * 0.5
	var center: Vector2 = Vector2(float(w) * 0.5, float(h) * 0.5)
	for y: int in h:
		for x: int in w:
			var dist: float = Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(center)
			if dist > radius:
				image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			elif dist > radius - 1.25:
				var pixel: Color = image.get_pixel(x, y)
				pixel.a *= clampf((radius - dist) / 1.25, 0.0, 1.0)
				image.set_pixel(x, y, pixel)
	return ImageTexture.create_from_image(image)
