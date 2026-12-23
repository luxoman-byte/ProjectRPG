class_name GreenPlaza
extends Node2D
## Canonical painted environment for ProjectRPG Playable Prototype 0.1 (B_GREEN / B3).
##
## Renders the byte-identical raw B3 painting as a single world-space Sprite2D.
## There is no CanvasLayer, tiling, region, parallax, mirroring or synthetic
## padding: the backdrop lives in the same world canvas as actors and Camera2D.
## P0 is deliberately visual-only; collision, portal, navigation and optional
## atmosphere effects belong to separate nodes/scripts added by the lead.
##
## Source: res://prototype_assets/environments/green_plaza_b3_source_1280x704.png
## SHA-256: f5885922a7862eb639eddb205253cef56d384c662501268141ac2f72819a4d4e
## This is a limited 1280x704 painted backdrop, not a full-size world and not a
## collision or navigation map.

const WORLD_SIZE: Vector2 = Vector2(1280, 704)
const WORLD_RECT: Rect2 = Rect2(0, 0, 1280, 704)
const WORLD_CENTER: Vector2 = Vector2(640, 352)
const SOURCE_TEXTURE_PATH: String = "res://prototype_assets/environments/green_plaza_b3_source_1280x704.png"
## Far behind the player, shadows and effects (which use z_index >= 0).
const BACKGROUND_Z_INDEX: int = -100

var _background: Sprite2D = null


func _ready() -> void:
	_ensure_background()


## Logical painted world in fixed world coordinates: Rect2(0, 0, 1280, 704).
## Independent of zoom, viewport aspect or the node's runtime transform.
func get_world_rect() -> Rect2:
	return WORLD_RECT


## Returns the single world-space background sprite. Intended for read-only
## wiring/QA; creates and configures it when this script is instantiated
## directly instead of through the packed scene.
func get_background_sprite() -> Sprite2D:
	return _ensure_background()


func _ensure_background() -> Sprite2D:
	if _background != null and is_instance_valid(_background):
		return _background
	_background = get_node_or_null("Background") as Sprite2D
	if _background == null:
		_background = Sprite2D.new()
		_background.name = "Background"
		add_child(_background)
	_configure_background(_background)
	return _background


func _configure_background(sprite: Sprite2D) -> void:
	# World-space placement: the raw 1280x704 texture is centered on (640, 352).
	sprite.position = WORLD_CENTER
	sprite.scale = Vector2.ONE
	sprite.rotation = 0.0
	sprite.skew = 0.0
	sprite.offset = Vector2.ZERO
	sprite.centered = true
	sprite.flip_h = false
	sprite.flip_v = false
	sprite.region_enabled = false
	# Behind every actor/effect on the same world canvas; never a CanvasLayer.
	sprite.z_as_relative = true
	sprite.z_index = BACKGROUND_Z_INDEX
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	sprite.modulate = Color.WHITE
	sprite.self_modulate = Color.WHITE
	var source_texture: Texture2D = load(SOURCE_TEXTURE_PATH) as Texture2D
	if source_texture == null:
		push_error("GreenPlaza: could not load canonical raw B3 texture at %s" % SOURCE_TEXTURE_PATH)
		return
	sprite.texture = source_texture
	if source_texture.get_size() != WORLD_SIZE:
		push_warning("GreenPlaza: expected a %s raw B3 texture, got %s" % [WORLD_SIZE, source_texture.get_size()])
