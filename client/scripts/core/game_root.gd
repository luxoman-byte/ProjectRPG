class_name PrototypeGame
extends Node2D
## Playable Prototype 0.1 composition root and single integrator for gameplay,
## world navigation/portal, HUD, debugging and screenshot hooks.

const WORLD_SCENE: PackedScene = preload("res://scenes/world/green_plaza.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/luna.tscn")
const CAMERA_SCENE: PackedScene = preload("res://scenes/camera/follow_camera.tscn")
const PORTAL_SCENE: PackedScene = preload("res://scenes/interactions/portal.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/hud.tscn")
const NAVIGATION_SCRIPT = preload("res://scripts/world/plaza_navigation.gd")
const LAYOUT_PATH: String = "res://data/green_plaza_layout.json"

var layout: Dictionary = {}
var world: GreenPlaza = null
var navigation: PlazaNavigation = null
var player: LunaPlayer = null
var camera: PrototypeCamera = null
var portal: PortalController = null
var hud: PrototypeHud = null
var start_position: Vector2 = Vector2(640.0, 406.0)

var _modal_open: bool = false
var _collision_debug: bool = false
var _last_route: PackedVector2Array = PackedVector2Array()
var _was_in_portal_range: bool = false
var _ready_complete: bool = false
var _capture: Node = null


func _ready() -> void:
	layout = _load_layout()
	var world_data: Dictionary = layout.get("world", {}) as Dictionary
	start_position = _vector_from(_player_data().get("start_world", [640.0, 406.0]), Vector2(640.0, 406.0))

	world = WORLD_SCENE.instantiate() as GreenPlaza
	world.name = "GreenPlaza"
	add_child(world)

	navigation = NAVIGATION_SCRIPT.new() as PlazaNavigation
	navigation.name = "PlazaNavigation"
	navigation.z_index = PlazaNavigation.DEBUG_Z_INDEX
	add_child(navigation)
	navigation.setup(layout)

	player = PLAYER_SCENE.instantiate() as LunaPlayer
	player.name = "Luna"
	add_child(player)
	player.reset_to_position(start_position)

	camera = CAMERA_SCENE.instantiate() as PrototypeCamera
	camera.name = "FollowCamera"
	add_child(camera)
	camera.setup(player, world.get_world_rect())
	camera.snap_to_target()

	portal = PORTAL_SCENE.instantiate() as PortalController
	portal.name = "AncientGate"
	add_child(portal)
	portal.setup(layout.get("portal", {}) as Dictionary, player)

	hud = HUD_SCENE.instantiate() as PrototypeHud
	hud.name = "HudLayer"
	add_child(hud)
	hud.setup(player.state, camera, layout)
	hud.set_player_node(player)
	hud.joystick_vector_changed.connect(_on_joystick_vector_changed)
	hud.modal_changed.connect(_on_modal_changed)
	navigation.debug_player = player
	_was_in_portal_range = portal.is_player_in_range()
	_ready_complete = true
	print("[Prototype0.1] ready world=%s start=%s camera_mode=%s window=%s user_dir=%s" % [
		str(world.get_world_rect()), str(player.global_position), camera.get_mode_code(),
		str(get_viewport().get_visible_rect().size), ProjectSettings.globalize_path("user://")])
	_maybe_start_capture()


func _load_layout() -> Dictionary:
	var file: FileAccess = FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if file == null:
		push_error("PrototypeGame: cannot open %s" % LAYOUT_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed as Dictionary
	push_error("PrototypeGame: invalid JSON in %s" % LAYOUT_PATH)
	return {}


func _player_data() -> Dictionary:
	return layout.get("player", {}) as Dictionary


func _vector_from(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		return Vector2(float((value as Array)[0]), float((value as Array)[1]))
	return fallback


func _process(_delta: float) -> void:
	if not _ready_complete:
		return
	_handle_discrete_input()
	_update_portal_presence()
	if not player.is_auto_moving() and not _last_route.is_empty():
		_last_route = PackedVector2Array()
		navigation.set_debug_route(_last_route)


func _handle_discrete_input() -> void:
	if Input.is_action_just_pressed(&"scale_90"):
		_set_body_scale(90)
	if Input.is_action_just_pressed(&"scale_105"):
		_set_body_scale(105)
	if Input.is_action_just_pressed(&"scale_120"):
		_set_body_scale(120)
	if Input.is_action_just_pressed(&"toggle_hud"):
		hud.toggle_hud()
	if Input.is_action_just_pressed(&"toggle_collision_debug"):
		_set_collision_debug(not _collision_debug)
	if Input.is_action_just_pressed(&"toggle_camera_info"):
		hud.toggle_camera_debug()
	if Input.is_action_just_pressed(&"cycle_camera_mode"):
		_toggle_camera_mode()
	if Input.is_action_just_pressed(&"screenshot"):
		_capture_interactive_screenshot()
	if Input.is_action_just_pressed(&"toggle_technical_animation"):
		_toggle_technical_animation()
	if Input.is_action_just_pressed(&"toggle_fullscreen"):
		_toggle_fullscreen()
	if Input.is_action_just_pressed(&"reset_position"):
		_reset_to_start()
	if Input.is_action_just_pressed(&"cancel"):
		if hud.is_portal_dialog_open():
			hud.close_portal_dialog()
	if Input.is_action_just_pressed(&"interact"):
		_try_interact()


func _set_body_scale(px: int) -> void:
	player.set_body_screen_height(px)
	hud.show_system_message("Система: масштаб тела Луны — %d px." % px)
	hud.show_toast("Масштаб Луны: %d px" % px, 1.8)


func _set_collision_debug(enabled: bool) -> void:
	_collision_debug = enabled
	navigation.set_debug_enabled(enabled)
	if enabled:
		navigation.set_debug_route(_last_route)


func _toggle_camera_mode() -> void:
	camera.cycle_mode()
	hud.show_system_message("Система: камера — %s." % camera.get_mode_name())
	hud.show_toast("Камера: %s" % camera.get_mode_name(), 2.0)


func _toggle_technical_animation() -> void:
	var visual = player.get_visual()
	var enabled: bool = not visual.is_technical_animation_enabled()
	visual.set_technical_animation_enabled(enabled)
	var text: String = "включена" if enabled else "отключена"
	hud.show_system_message("Система: техническая анимация %s." % text)
	hud.show_toast("Техническая анимация: %s" % text, 1.8)


func _toggle_fullscreen() -> void:
	var window: Window = get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN


func _reset_to_start() -> void:
	if hud.is_portal_dialog_open():
		hud.close_portal_dialog()
	_modal_open = false
	player.set_movement_enabled(true)
	player.set_joystick_vector(Vector2.ZERO)
	player.reset_to_position(start_position)
	camera.snap_to_target()
	_last_route = PackedVector2Array()
	navigation.set_debug_route(_last_route)
	_was_in_portal_range = portal.is_player_in_range()
	hud.show_system_message("Система: Луна возвращена на стартовую позицию.")
	hud.show_toast("Возврат на старт", 1.8)


func _try_interact() -> void:
	if _modal_open or not hud.is_hud_visible():
		return
	if not portal.is_player_in_range():
		return
	player.set_joystick_vector(Vector2.ZERO)
	player.set_auto_path(PackedVector2Array())
	_last_route = PackedVector2Array()
	navigation.set_debug_route(_last_route)
	hud.open_portal_dialog()


func _update_portal_presence() -> void:
	var in_range: bool = portal.is_player_in_range()
	if in_range and not _was_in_portal_range:
		hud.show_system_message("Система: Древние врата рядом — нажмите E.")
	_was_in_portal_range = in_range
	hud.set_interaction_prompt(in_range and not _modal_open and hud.is_hud_visible() and player.is_movement_enabled())
	if _modal_open:
		hud.set_interaction_state("окно портала открыто")
	elif in_range:
		hud.set_interaction_state("рядом с Древними вратами")
	else:
		hud.set_interaction_state("вне зоны взаимодействия")


func _on_joystick_vector_changed(value: Vector2) -> void:
	if _modal_open:
		player.set_joystick_vector(Vector2.ZERO)
		return
	player.set_joystick_vector(value)


func _on_modal_changed(blocked: bool) -> void:
	_modal_open = blocked
	player.set_movement_enabled(not blocked)
	if blocked:
		player.set_joystick_vector(Vector2.ZERO)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_complete:
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			# GUI Controls consume clicks first; only true ground clicks arrive here.
			_handle_ground_click(camera.screen_to_world(mouse.position))


func _handle_ground_click(world_point: Vector2) -> void:
	if _modal_open or not player.is_movement_enabled() or not hud.is_hud_visible():
		return
	var route: PackedVector2Array = navigation.find_path(player.global_position, world_point)
	if route.is_empty():
		_last_route = PackedVector2Array()
		navigation.set_debug_route(_last_route)
		hud.show_toast("Сюда нельзя пройти: выберите каменную площадку или дорожку.", 2.4)
		return
	_last_route = route
	navigation.set_debug_route(route)
	player.set_auto_path(route)
	hud.show_system_message("Система: построен путь к выбранной точке.")


func _capture_interactive_screenshot() -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var dir_abs: String = ProjectSettings.globalize_path("user://screenshots")
	DirAccess.make_dir_recursive_absolute(dir_abs)
	var stamp: String = Time.get_datetime_string_from_system(false, false).replace(":", "-").replace(" ", "_")
	var rel: String = "user://screenshots/luna_%s.png" % stamp
	var err: Error = image.save_png(ProjectSettings.globalize_path(rel))
	if err == OK:
		hud.show_system_message("Система: скриншот сохранён — %s" % rel)
		hud.show_toast("Скриншот сохранён в user://screenshots/", 2.2)
	else:
		hud.show_toast("Не удалось сохранить скриншот (%s)." % error_string(err), 2.5)


func _maybe_start_capture() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--capture-suite="):
			var output_dir: String = arg.trim_prefix("--capture-suite=")
			var director_script = load("res://scripts/core/capture_director.gd")
			if director_script != null:
				_capture = director_script.new()
				_capture.name = "CaptureDirector"
				add_child(_capture)
				_capture.run(self, output_dir)
			break
		if arg.begins_with("--resolution-shot="):
			var shot_path: String = arg.trim_prefix("--resolution-shot=")
			var shot_script = load("res://scripts/core/capture_director.gd")
			if shot_script != null:
				_capture = shot_script.new()
				_capture.name = "ResolutionCaptureDirector"
				add_child(_capture)
				_capture.run_resolution_shot(self, shot_path)
			break
		if arg.begins_with("--benchmark-out="):
			var bench_path: String = arg.trim_prefix("--benchmark-out=")
			var bench_script = load("res://scripts/core/capture_director.gd")
			if bench_script != null:
				_capture = bench_script.new()
				_capture.name = "BenchmarkDirector"
				add_child(_capture)
				_capture.run_benchmark(self, bench_path)
			break


func get_public_snapshot() -> Dictionary:
	return {
		"player_position": player.global_position, "body_height": player.state.body_screen_height,
		"body_height_world": player.state.body_screen_height / camera.zoom_value,
		"camera_mode": camera.get_mode_code(), "feet_screen": camera.get_feet_screen_position(),
		"camera_center": camera.get_actual_center(), "hud_visible": hud.is_hud_visible(),
		"dialog_open": hud.is_portal_dialog_open(), "in_portal_range": portal.is_player_in_range(),
		"collision_debug": _collision_debug, "auto_moving": player.is_auto_moving(),
	}
