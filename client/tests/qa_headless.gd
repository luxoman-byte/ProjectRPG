extends SceneTree
## ProjectRPG Playable Prototype 0.1 — executable headless acceptance suite.
## Loads the real main.tscn and drives real InputMap actions, GUI mouse events,
## physics frames and the live player/camera/HUD. No game code is modified.

const REPORT_DIR: String = "C:/GameDev/ProjectRPG/generated/reports/prototype_0_1"
const REPORT_PATH: String = REPORT_DIR + "/qa_headless_report.json"
const START_SCREEN: Vector2 = Vector2(640.0, 414.0)
const EXPECTED_TITLE: String = "ProjectRPG - Playable Prototype 0.1"
const EXPECTED_USER_DIR: String = "ProjectRPG_PlayablePrototype_0_1"
const EXPECTED_PORTAL_TITLE: String = "Древние врата"
const EXPECTED_PORTAL_BODY: String = "Врата откликаются на присутствие Луны. Перейти к следующей локации?"
const EXPECTED_PORTAL_CONTINUE: String = "Продолжить"
const EXPECTED_PORTAL_CANCEL: String = "Отмена"
const EXPECTED_PORTAL_NOTICE: String = "Следующая локация появится в последующей версии прототипа"
const EXPECTED_ATTACK_NOTICE: String = "«Атака»: пока не реализовано."
const ALL_GAME_ACTIONS: Array[StringName] = [
	&"move_up", &"move_down", &"move_left", &"move_right", &"run", &"interact",
	&"cancel", &"scale_90", &"scale_105", &"scale_120", &"toggle_hud",
	&"toggle_collision_debug", &"toggle_camera_info", &"cycle_camera_mode",
	&"screenshot", &"toggle_technical_animation", &"toggle_fullscreen",
	&"reset_position",
]
const ALL_PHYSICAL_KEYS: Array[Key] = [
	KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
	KEY_SHIFT, KEY_E, KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5,
	KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_R,
]
const REQUIRED_SCREENSHOTS: Array[String] = [
	"01_START_105.png", "02_START_NO_HUD.png", "03_PLAYER_090.png",
	"04_PLAYER_120.png", "05_NEAR_WATER.png", "06_NEAR_PORTAL.png",
	"07_PORTAL_DIALOG.png", "08_COLLISION_DEBUG.png", "09_CAMERA_DEBUG.png",
	"10_MOVEMENT.png",
]


class LateFootSampler:
	extends Node
	## Test observer only: runs after the camera's process_priority=100.
	var samples: Array[Vector2] = []
	var viewport_ref: Viewport
	var player_ref: Node2D

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		if viewport_ref != null and is_instance_valid(player_ref):
			samples.append(viewport_ref.get_canvas_transform() * player_ref.global_position)

var game: PrototypeGame
var results: Array[Dictionary] = []
var passed_count: int = 0
var failed_count: int = 0
var pending_count: int = 0
var not_required_count: int = 0
var _blockers: Array[PackedVector2Array] = []
var _blocker_rects: Array[Rect2] = []
var _blocker_meta: Array[Dictionary] = []
var _walk_polys: Array[PackedVector2Array] = []
var _walkable_points: Array[Vector2] = []
var _headless_initial_viewport: Vector2 = Vector2.ZERO
var _headless_initial_window: Vector2i = Vector2i.ZERO


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_headless_initial_viewport = root.get_visible_rect().size
	_headless_initial_window = root.size
	# In Godot 4.8 headless the dummy display reports a 64x64 window, which makes
	# the canvas_items+expand stretch calculate a distorted 1280x1280 viewport.
	# Set the window dimensions on the test instance so camera/canvas math sees
	# the same logical 1280x720 viewport as the Windows graphical window.
	root.size = Vector2i(1280, 720)
	await _process_frames(2)
	var packed: PackedScene = load("res://main.tscn") as PackedScene
	if packed == null:
		_record("BOOT-MAIN", "H", "main scene loads", false, "main.tscn loads", "load returned null")
		_write_report()
		quit(1)
		return
	var node: Node = packed.instantiate()
	if not node is PrototypeGame:
		_record("BOOT-MAIN", "H", "main scene root is PrototypeGame", false, "PrototypeGame", node.get_class())
		_write_report()
		quit(1)
		return
	game = node as PrototypeGame
	root.add_child(game)
	current_scene = game
	await _process_frames(6)
	await _physics_frames(3)
	_cache_layout_geometry()

	_test_boot_and_existing_artifacts()
	await _test_hud_initial_and_chat()
	await _test_movement()
	await _test_scale_and_control_keys()
	await _test_camera()
	await _test_collisions()
	await _test_pointer_clickmove_joystick_abilities()
	await _test_portal_flow()
	_test_pending_items()

	_write_report()
	_release_all_inputs()
	await _process_frames(2)
	quit(1 if failed_count > 0 else 0)


# ---------------------------------------------------------------------------
# Result recording and report
# ---------------------------------------------------------------------------

func _record(id: String, method: String, requirement: String, ok: bool, expected: String, actual: String, details: Dictionary = {}) -> void:
	var status: String = "PASS" if ok else "FAIL"
	if ok:
		passed_count += 1
	else:
		failed_count += 1
	results.append({
		"id": id, "method": method, "requirement": requirement, "status": status,
		"expected": expected, "actual": actual, "details": details,
	})
	print("[QA] %s %s | expected=%s | actual=%s" % [status, id, expected, actual])


func _pending(id: String, method: String, requirement: String, reason: String) -> void:
	pending_count += 1
	results.append({
		"id": id, "method": method, "requirement": requirement,
		"status": "PENDING", "expected": "real graphical/desktop evidence", "actual": reason, "details": {},
	})
	print("[QA] PENDING %s | %s" % [id, reason])


func _not_required(id: String, requirement: String, reason: String) -> void:
	not_required_count += 1
	results.append({
		"id": id, "method": "n/a", "requirement": requirement,
		"status": "NOT_REQUIRED", "expected": "not part of owner acceptance", "actual": reason, "details": {},
	})
	print("[QA] NOT_REQUIRED %s | %s" % [id, reason])


func _write_report() -> void:
	DirAccess.make_dir_recursive_absolute(REPORT_DIR)
	var counts: Dictionary = {
		"total": results.size(), "pass": passed_count, "fail": failed_count,
		"pending": pending_count, "not_required": not_required_count,
	}
	var data: Dictionary = {
		"suite": "ProjectRPG Playable Prototype 0.1 / Wave3 automated QA / headless",
		"status": "PASS_WITH_FINDINGS" if failed_count > 0 or pending_count > 0 else "PASS",
		"generated_at": Time.get_datetime_string_from_system(true),
		"godot": Engine.get_version_info(),
		"command": "Godot_v4.8-stable_win64_console.exe --headless --path client -s res://tests/qa_headless.gd",
		"project": ProjectSettings.globalize_path("res://"),
		"user_dir": OS.get_user_data_dir(),
		"headless_initial_viewport": _vec(_headless_initial_viewport),
		"headless_initial_window": [_headless_initial_window.x, _headless_initial_window.y],
		"test_viewport": _vec(root.get_visible_rect().size),
		"test_window": [root.size.x, root.size.y],
		"headless_viewport_note": "Headless dummy DisplayServer starts with a 64x64 window and distorts stretch to 1280x1280. This runner explicitly sets root.size=1280x720 before instantiating main.tscn, matching the graphical logical viewport; native graphical viewport remains a PENDING G item.",
		"main_scene": ProjectSettings.get_setting("application/run/main_scene"),
		"counts": counts,
		"tests": results,
	}
	var file: FileAccess = FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "  "))
		file.close()
	print("[QA] SUMMARY total=%d pass=%d fail=%d pending=%d not_required=%d report=%s" % [
		results.size(), passed_count, failed_count, pending_count, not_required_count, REPORT_PATH])


# ---------------------------------------------------------------------------
# Frame/input helpers
# ---------------------------------------------------------------------------

func _process_frames(count: int) -> void:
	for _i: int in count:
		await process_frame


func _physics_frames(count: int) -> void:
	for _i: int in count:
		await physics_frame


func _send_key(keycode: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap_key(keycode: Key) -> void:
	_send_key(keycode, true)
	await _process_frames(2)
	_send_key(keycode, false)
	await _process_frames(2)


func _release_all_inputs() -> void:
	for keycode: Key in ALL_PHYSICAL_KEYS:
		_send_key(keycode, false)
	for action: StringName in ALL_GAME_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


func _send_mouse_move(pos: Vector2, button_mask: int = 0) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.button_mask = button_mask
	root.push_input(event)


func _send_mouse_button(pos: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(event)


func _move_mouse(pos: Vector2) -> void:
	_send_mouse_move(pos)
	await _process_frames(2)


func _click_at(pos: Vector2) -> void:
	_send_mouse_move(pos)
	await _process_frames(2)
	_send_mouse_button(pos, true)
	await _process_frames(2)
	_send_mouse_button(pos, false)
	await _process_frames(3)


func _click_control(node: Control) -> void:
	await _click_at(node.get_global_rect().get_center())


func _hard_reset() -> void:
	_release_all_inputs()
	if game.hud.is_portal_dialog_open():
		game.hud.close_portal_dialog()
	if not game.hud.is_hud_visible():
		game.hud.toggle_hud()
	if game.hud.is_camera_debug_visible():
		game.hud.toggle_camera_debug()
	game._set_collision_debug(false)
	game.camera.set_follow_mode(PrototypeCamera.FollowMode.HARD)
	if game.player.state.body_screen_height != 105:
		game._set_body_scale(105)
	var toast: Node = game.hud.get_node_or_null("HudLayout/NoticeToast")
	if toast != null and toast.has_method("hide_toast"):
		toast.call("hide_toast")
	game.hud.set_interaction_prompt(false)
	game._reset_to_start()
	await _physics_frames(3)
	await _process_frames(2)


func _teleport_player(pos: Vector2) -> void:
	game.player.reset_to_position(pos)
	game.camera.snap_to_target()
	await _physics_frames(3)
	await _process_frames(2)


# ---------------------------------------------------------------------------
# Geometry helpers (layout data is the independent probe/oracle source)
# ---------------------------------------------------------------------------

func _cache_layout_geometry() -> void:
	_blockers.clear()
	_blocker_rects.clear()
	_blocker_meta.clear()
	_walk_polys.clear()
	_walkable_points.clear()
	var raw_walk: Array = game.layout.get("walkable_polygons", []) as Array
	for raw_poly: Variant in raw_walk:
		var poly: PackedVector2Array = _to_poly(raw_poly as Array)
		if poly.size() >= 3:
			_walk_polys.append(poly)
	var raw_blocked: Array = game.layout.get("blocked_polygons", []) as Array
	for raw_item: Variant in raw_blocked:
		if not raw_item is Dictionary:
			continue
		var item: Dictionary = raw_item as Dictionary
		var poly2: PackedVector2Array = _to_poly(item.get("points", []) as Array)
		if poly2.size() < 3:
			continue
		_blockers.append(poly2)
		_blocker_meta.append({"id": str(item.get("id", "")), "kind": str(item.get("kind", ""))})
		var r: Rect2 = Rect2(poly2[0], Vector2.ZERO)
		for p: Vector2 in poly2:
			r = r.expand(p)
		_blocker_rects.append(r)
	var stats: Dictionary = game.navigation.get_debug_statistics()
	var grid: Vector2i = stats["grid"] as Vector2i
	for row: int in range(grid.y):
		for col: int in range(grid.x):
			var c: Vector2 = Vector2((float(col) + 0.5) * 8.0, (float(row) + 0.5) * 8.0)
			if game.navigation.is_world_position_walkable(c):
				_walkable_points.append(c)


func _to_poly(raw: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for point: Variant in raw:
		if point is Array and (point as Array).size() >= 2:
			var arr: Array = point as Array
			out.append(Vector2(float(arr[0]), float(arr[1])))
	return out


func _pt_in_poly(point: Vector2, poly: PackedVector2Array) -> bool:
	return Geometry2D.is_point_in_polygon(point, poly)


func _inside_any_blocker(point: Vector2) -> bool:
	for i: int in _blockers.size():
		if _blocker_rects[i].has_point(point) and _pt_in_poly(point, _blockers[i]):
			return true
	return false


func _inside_named_blocker(point: Vector2, index: int) -> bool:
	return _blocker_rects[index].has_point(point) and _pt_in_poly(point, _blockers[index])


func _inside_walkable_union(point: Vector2) -> bool:
	if _inside_any_blocker(point):
		return false
	for poly: PackedVector2Array in _walk_polys:
		if _pt_in_poly(point, poly):
			return true
	return false


func _world_rect() -> Rect2:
	return game.world.get_world_rect()


func _canvas_feet_screen() -> Vector2:
	return root.get_canvas_transform() * game.player.global_position


func _vec(v: Vector2) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]


# ---------------------------------------------------------------------------
# Boot / resources / existing rendered artifacts
# ---------------------------------------------------------------------------

func _test_boot_and_existing_artifacts() -> void:
	var version: Dictionary = Engine.get_version_info()
	var is_48: bool = int(version.get("major", 0)) == 4 and int(version.get("minor", 0)) == 8
	_record("BOOT-ENGINE", "H", "Godot 4.8 runtime",
		is_48 and game != null,
		"Godot major=4 minor=8; PrototypeGame instantiated",
		"Engine=%s; game=%s" % [str(version.get("string", "")), game.get_class()],
		{"version": version})

	var main_setting: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var main_ok: bool = (
		main_setting == "res://main.tscn"
		and current_scene == game
		and is_instance_valid(game.world)
		and is_instance_valid(game.player)
		and game.camera is Camera2D
		and game.portal is Area2D
		and game.hud is CanvasLayer
		and game.player is CharacterBody2D
	)
	_record("BOOT-MAIN", "H", "real main scene loads with world/player/camera/portal/HUD",
		main_ok, "main_scene=res://main.tscn; live 2D game nodes",
		"main_scene=%s current_scene=%s world_rect=%s player=%s camera=%s portal=%s hud=%s" % [
			main_setting, str(current_scene.name) if current_scene != null else "null",
			str(_world_rect()), game.player.get_class(), game.camera.get_class(),
			game.portal.get_class(), game.hud.get_class()],
		{"world_rect": str(_world_rect()), "viewport": _vec(root.get_visible_rect().size)})

	var asset_paths: Array[String] = [
		"res://prototype_assets/environments/green_plaza_b3_source_1280x704.png",
		"res://prototype_assets/characters/luna_mage_cutout_draft.png",
		"res://prototype_assets/icons/arcane_star.png",
		"res://prototype_assets/icons/healing.png",
		"res://prototype_assets/icons/arcane_shield.png",
		"res://prototype_assets/icons/lightning.png",
		"res://prototype_assets/icons/teleportation.png",
		"res://prototype_assets/ui/minimap_green_plaza_draft.png",
		"res://prototype_assets/ui/portrait_luna_round_draft.png",
	]
	var asset_results: Dictionary = {}
	var all_assets_ok: bool = true
	for path: String in asset_paths:
		var resource: Resource = ResourceLoader.load(path)
		var ok: bool = resource != null
		asset_results[path.get_file()] = ok
		if not ok:
			all_assets_ok = false
	var bg_sprite: Sprite2D = game.world.get_background_sprite()
	var bg_texture: Texture2D = bg_sprite.texture if bg_sprite != null else null
	var luna_visual: Node = game.player.get_visual()
	var luna_sprite: Sprite2D = luna_visual.get_node_or_null("Sprite2D") as Sprite2D
	var luna_texture: Texture2D = luna_sprite.texture if luna_sprite != null else null
	var textures_ok: bool = (
		bg_texture != null and bg_texture.get_size() == Vector2(1280, 704)
		and luna_texture != null and luna_texture.get_size() == Vector2(768, 768)
	)
	_record("BOOT-RESOURCES", "H", "imported resources load; no missing textures/dependencies",
		all_assets_ok and textures_ok,
		"9 resources load; B3 texture 1280x704; Luna cutout 768x768",
		"assets_ok=%s textures_ok=%s bg=%s luna=%s" % [
			str(all_assets_ok), str(textures_ok),
			str(bg_texture.get_size()) if bg_texture != null else "null",
			str(luna_texture.get_size()) if luna_texture != null else "null"],
		{"assets": asset_results})

	var autoload_ok: bool = root.has_node("GameInput") and InputMap.has_action(&"move_right")
	var input_expected: Dictionary = {
		&"move_up": KEY_W, &"move_down": KEY_S, &"move_left": KEY_A, &"move_right": KEY_D,
		&"run": KEY_SHIFT, &"interact": KEY_E, &"cancel": KEY_ESCAPE,
		&"scale_90": KEY_F1, &"scale_105": KEY_F2, &"scale_120": KEY_F3,
		&"toggle_hud": KEY_F4, &"toggle_collision_debug": KEY_F5,
		&"toggle_camera_info": KEY_F6, &"cycle_camera_mode": KEY_F7,
		&"screenshot": KEY_F8, &"toggle_technical_animation": KEY_F9,
		&"toggle_fullscreen": KEY_F11, &"reset_position": KEY_R,
	}
	var bindings: Dictionary = {}
	var bindings_ok: bool = autoload_ok
	for action: StringName in input_expected.keys():
		var found: bool = _action_has_key(action, input_expected[action] as Key)
		bindings[str(action)] = found
		if not found:
			bindings_ok = false
	_record("BOOT-INPUTMAP", "H", "GameInput autoload and physical keyboard bindings exist",
		bindings_ok, "actions for WASD/Shift/E/Esc/F1-F9/F11/R bound to physical keys",
		"autoload=%s bindings=%s" % [str(autoload_ok), str(bindings)], {"bindings": bindings})

	var luna_ok: bool = (
		game.player.name == &"Luna"
		and game.player.is_visible_in_tree()
		and game.player.state != null
		and luna_texture != null
		and game.player.global_position.distance_to(game.start_position) <= 0.5
		and game.player.state.body_screen_height == 105
	)
	_record("BOOT-LUNA", "H", "Luna appears at start as live CharacterBody2D foot anchor",
		luna_ok, "Luna visible, state present, 105px, at start %s" % str(game.start_position),
		"pos=%s height=%s visible=%s texture=%s" % [
			str(game.player.global_position), str(game.player.state.body_screen_height),
			str(game.player.is_visible_in_tree()), luna_texture != null],
		{"start": _vec(game.start_position), "rect_shape_center": _vec(LunaPlayer.COLLISION_CENTER)})

	var title: String = str(ProjectSettings.get_setting("application/config/name", ""))
	var use_custom: bool = bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false))
	var custom_name: String = str(ProjectSettings.get_setting("application/config/custom_user_dir_name", ""))
	var user_dir: String = OS.get_user_data_dir()
	var user_ok: bool = (
		title == EXPECTED_TITLE and use_custom and custom_name == EXPECTED_USER_DIR
		and user_dir.contains(EXPECTED_USER_DIR) and not user_dir.to_lower().contains("projectaeria")
	)
	_record("BOOT-USERDIR", "H", "exact project title and dedicated user directory",
		user_ok, "title=%s; custom user dir %s, not ProjectAeria" % [EXPECTED_TITLE, EXPECTED_USER_DIR],
		"title=%s; use_custom=%s; custom_name=%s; user_dir=%s" % [title, str(use_custom), custom_name, user_dir])

	var artifacts: Dictionary = _validate_existing_screenshots()
	_record("ARTIFACTS-10PNG", "external read-only", "10 real rendered PNGs exist for Prototype 0.1",
		bool(artifacts.get("ok", false)),
		"screenshots/prototype_0_1: all 10 mandated PNG names present, valid 1280x720; extra evidence PNGs allowed",
		str(artifacts.get("summary", "")), artifacts)

	var headless_ok: bool = root.get_visible_rect().size == Vector2(1280, 720)
	_record("BOOT-VIEWPORT-HARNESS", "H", "logical 1280x720 viewport for headless camera math",
		headless_ok, "visible rect 1280x720 after headless root.size setup",
		"initial=%s (window %s) -> configured=%s (window %s)" % [
			str(_headless_initial_viewport), str(_headless_initial_window),
			str(root.get_visible_rect().size), str(root.size)])
	_pending("PENDING-GRAPHICAL-NATIVE-VIEWPORT", "G", "native graphical window 1280x720",
		"Headless dummy window distorted to 1280x1280 before test setup; real graphical viewport must be confirmed in G mode / existing capture manifest.")


func _action_has_key(action: StringName, physical_key: Key) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var key_ev: InputEventKey = ev as InputEventKey
			if key_ev.physical_keycode == physical_key or key_ev.keycode == physical_key:
				return true
	return false


func _validate_existing_screenshots() -> Dictionary:
	var dir_path: String = "C:/GameDev/ProjectRPG/screenshots/prototype_0_1"
	var names: Array[String] = []
	var dims: Dictionary = {}
	var hashes: Dictionary = {}
	var ok: bool = true
	var missing_required: Array[String] = []
	var extra_pngs: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return {"ok": false, "summary": "screenshots directory missing"}
	for file_name: String in dir.get_files():
		if not file_name.to_lower().ends_with(".png"):
			continue
		names.append(file_name)
		var abs_path: String = dir_path.path_join(file_name)
		var image: Image = Image.load_from_file(abs_path)
		if image == null or image.is_empty():
			dims[file_name] = "INVALID_PNG"
			ok = false
		else:
			dims[file_name] = [image.get_width(), image.get_height()]
			if image.get_width() != 1280 or image.get_height() != 720:
				ok = false
		hashes[file_name] = FileAccess.get_sha256(abs_path)
	names.sort()
	for required_name: String in REQUIRED_SCREENSHOTS:
		if not names.has(required_name):
			missing_required.append(required_name)
			ok = false
	for file_name: String in names:
		if not REQUIRED_SCREENSHOTS.has(file_name):
			extra_pngs.append(file_name)
	var manifest_present: bool = FileAccess.file_exists(dir_path.path_join("capture_manifest.json"))
	return {
		"ok": ok, "png_count": names.size(), "required_count": REQUIRED_SCREENSHOTS.size(),
		"missing_required": missing_required, "extra_pngs": extra_pngs,
		"files": names, "dimensions": dims,
		"sha256": hashes, "capture_manifest_present": manifest_present,
		"summary": "required_10_present=%s; count=%d; extra=%s; files=%s; manifest=%s" % [
			str(missing_required.is_empty()), names.size(), str(extra_pngs), str(names), str(manifest_present)],
	}


# ---------------------------------------------------------------------------
# HUD initial structure, vitals, local system chat
# ---------------------------------------------------------------------------

func _test_hud_initial_and_chat() -> void:
	await _hard_reset()
	await _process_frames(3)
	var layout: Control = game.hud.get_node_or_null("HudLayout") as Control
	var expected_nodes: Array[String] = [
		"StatusPanel", "QuestCard", "Minimap", "VirtualJoystick", "ChatPanel", "ControlsRoot",
	]
	var components: Dictionary = {}
	var all_controls: bool = true
	var all_visible: bool = true
	var all_inside: bool = true
	var view_rect: Rect2 = Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for child_name: String in expected_nodes:
		var c: Control = game.hud.get_node_or_null("HudLayout/" + child_name) as Control
		if c == null:
			components[child_name] = "missing"
			all_controls = false
			all_visible = false
			all_inside = false
			continue
		var rect: Rect2 = c.get_global_rect()
		var bounds_ok: bool = (
			rect.position.x >= -1.0 and rect.position.y >= -1.0
			and rect.end.x <= view_rect.end.x + 1.0 and rect.end.y <= view_rect.end.y + 1.0
		)
		components[child_name] = {
			"class": c.get_class(), "visible": c.is_visible_in_tree(),
			"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
			"inside_1280x720": bounds_ok,
		}
		if not c.is_visible_in_tree():
			all_visible = false
		if not bounds_ok:
			all_inside = false
	var separate_ok: bool = (
		layout != null and all_controls and all_visible and all_inside
		and game.hud is CanvasLayer and game.hud.is_hud_visible()
		and not game.hud.is_camera_debug_visible() and not game.hud.is_portal_dialog_open()
	)
	_record("HUD-DEFAULT-COMPONENTS", "H", "HUD visible by default as separate Control components inside viewport",
		separate_ok, "6 visible Control components inside 1280x720; debug/dialog hidden",
		"layout=%s hud_visible=%s components=%s" % [
			str(layout != null), str(game.hud.is_hud_visible()), str(components)],
		{"components": components})

	var status: Control = game.hud.get_node_or_null("HudLayout/StatusPanel") as Control
	var vitals: Dictionary = {}
	var vitals_ok: bool = false
	if status != null:
		var raw_hp: Variant = status.call("get_vitals_text")
		var raw_ratios: Variant = status.call("get_bar_ratios")
		if raw_hp is Dictionary:
			vitals["texts"] = raw_hp
		if raw_ratios is Vector2:
			vitals["bar_ratios"] = _vec(raw_ratios as Vector2)
		var ui_hp: String = str((raw_hp as Dictionary).get("hp", ""))
		var ui_mp: String = str((raw_hp as Dictionary).get("mp", ""))
		vitals["ui_hp_normalized"] = ui_hp.replace("\u00a0", " ").replace(" ", "")
		vitals["ui_mp_normalized"] = ui_mp.replace("\u00a0", " ").replace(" ", "")
		var ratios: Vector2 = raw_ratios as Vector2
		vitals_ok = (
			vitals["ui_hp_normalized"] == "12480/12480"
			and vitals["ui_mp_normalized"] == "7640/8650"
			and absf(ratios.x - 1.0) <= 0.001
			and absf(ratios.y - float(7640) / float(8650)) <= 0.001
		)
	_record("HUD-VITALS", "H", "HP/MP labels and bar ratios reflect PlayerState at startup",
		vitals_ok, "HP 12 480 / 12 480, MP 7 640 / 8 650; ratios 1.0 and 7640/8650",
		str(vitals), {"vitals": vitals})

	var chat: Control = game.hud.get_node_or_null("HudLayout/ChatPanel") as Control
	var lines: Array = game.hud.get_chat_lines()
	var visible_lines: Array = game.hud.get_visible_chat_lines()
	var all_system: bool = true
	for item: Variant in lines:
		if not str(item).begins_with("Система:"):
			all_system = false
	var no_text_input: bool = _count_text_inputs(chat) == 0
	var header_text: String = ""
	if chat != null:
		var header: Label = chat.get_node_or_null("ChatHeader") as Label
		if header != null:
			header_text = header.text
	var chat_ok: bool = (
		chat != null and lines.size() >= 3 and all_system and no_text_input
		and header_text == "Системный чат"
		and visible_lines.size() <= 3 and visible_lines.size() > 0
	)
	_record("CHAT-LOCAL-SYSTEM", "H", "chat is local system log only, no remote/player input",
		chat_ok, "ChatHeader='Системный чат'; all lines prefixed 'Система:'; no LineEdit/TextEdit",
		"lines=%d visible=%d all_system=%s header=%s text_inputs=%d" % [
			lines.size(), visible_lines.size(), str(all_system), header_text, _count_text_inputs(chat)],
		{"lines": lines, "visible_lines": visible_lines, "scope_note": "Functional UI check; no network security audit."})


func _count_text_inputs(node: Node) -> int:
	if node == null:
		return 0
	var count: int = 0
	if node is LineEdit or node is TextEdit:
		count += 1
	for child: Node in node.get_children():
		count += _count_text_inputs(child)
	return count


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func _find_open_probe(direction: Vector2, min_length: float) -> Variant:
	var expected_dir: Vector2 = direction.normalized()
	var perpendicular: Vector2 = Vector2(-expected_dir.y, expected_dir.x)
	var rect: Rect2 = _world_rect().grow(-12.0)
	var best: Variant = null
	var best_score: float = INF
	for candidate: Vector2 in _walkable_points:
		if not rect.has_point(candidate):
			continue
		if not game.navigation.is_world_position_walkable(candidate):
			continue
		var ok: bool = true
		var step: float = 4.0
		var dist: float = 0.0
		while dist <= min_length:
			var p: Vector2 = candidate + expected_dir * dist
			if not rect.has_point(p) or _inside_any_blocker(p) or not game.navigation.is_world_position_walkable(p):
				ok = false
				break
			var l: Vector2 = p + perpendicular * 16.0
			var r: Vector2 = p - perpendicular * 16.0
			if not game.navigation.is_world_position_walkable(l) or not game.navigation.is_world_position_walkable(r):
				ok = false
				break
			dist += step
		if ok:
			var score: float = candidate.distance_to(game.start_position)
			if score < best_score:
				best_score = score
				best = candidate
	if best == null:
		return null
	return best as Vector2


func _test_movement() -> void:
	var dirs: Array[Dictionary] = [
		{"name": "UP", "key": KEY_W, "vec": Vector2(0, -1)},
		{"name": "DOWN", "key": KEY_S, "vec": Vector2(0, 1)},
		{"name": "LEFT", "key": KEY_A, "vec": Vector2(-1, 0)},
		{"name": "RIGHT", "key": KEY_D, "vec": Vector2(1, 0)},
	]
	for d: Dictionary in dirs:
		var name: String = str(d["name"])
		var keycode: Key = d["key"] as Key
		var direction: Vector2 = d["vec"] as Vector2
		await _run_move_case("MOVE-WALK-" + name, 180.0, direction, [keycode], false, false)
		await _run_move_case("MOVE-RUN-" + name, 260.0, direction, [KEY_SHIFT, keycode], false, true)

	var diagonals: Array[Dictionary] = [
		{"name": "UP_LEFT", "keys": [KEY_W, KEY_A], "vec": Vector2(-1, -1)},
		{"name": "UP_RIGHT", "keys": [KEY_W, KEY_D], "vec": Vector2(1, -1)},
		{"name": "DOWN_LEFT", "keys": [KEY_S, KEY_A], "vec": Vector2(-1, 1)},
		{"name": "DOWN_RIGHT", "keys": [KEY_S, KEY_D], "vec": Vector2(1, 1)},
	]
	for d: Dictionary in diagonals:
		var name: String = str(d["name"])
		var keys: Array = d["keys"] as Array
		var direction: Vector2 = (d["vec"] as Vector2).normalized()
		await _run_move_case("MOVE-DIAG-WALK-" + name, 180.0, direction, keys, true, false)
		await _run_move_case("MOVE-DIAG-RUN-" + name, 260.0, direction, [KEY_SHIFT] + keys, true, true)

	await _run_stop_case("MOVE-STOP-WALK", Vector2(1, 0), [KEY_D])
	await _run_stop_case("MOVE-STOP-RUN", Vector2(1, 0), [KEY_SHIFT, KEY_D])
	await _run_stop_case("MOVE-STOP-DIAG-RUN", Vector2(1, 1).normalized(), [KEY_SHIFT, KEY_W, KEY_D])


func _run_move_case(test_id: String, target_speed: float, direction: Vector2, keys: Array, diagonal: bool, running: bool) -> void:
	var expected_dir: Vector2 = direction.normalized()
	var probe: Variant = _find_open_probe(expected_dir, 170.0)
	if probe == null:
		_record(test_id, "H", "measured movement speed %.0f px/s" % target_speed, false,
			"clear open probe for %s" % str(expected_dir), "no collision-free 170px probe found")
		return
	await _hard_reset()
	await _teleport_player(probe as Vector2)
	for key: Variant in keys:
		_send_key(key as Key, true)
	await _physics_frames(6)
	await physics_frame
	var p0: Vector2 = game.player.global_position
	var elapsed: float = 0.0
	var wall_usec: int = Time.get_ticks_usec()
	var target_duration: float = 0.35
	while elapsed < target_duration:
		await physics_frame
		elapsed += game.player.get_physics_process_delta_time()
	var p1: Vector2 = game.player.global_position
	wall_usec = Time.get_ticks_usec() - wall_usec
	var moving_state: bool = game.player.state.is_moving
	var running_state: bool = game.player.state.is_running
	for i: int in range(keys.size() - 1, -1, -1):
		_send_key(keys[i] as Key, false)
	await _physics_frames(2)
	var delta: Vector2 = p1 - p0
	var velocity: Vector2 = delta / maxf(elapsed, 0.0001)
	var speed: float = velocity.length()
	var angle: float = rad_to_deg(velocity.normalized().angle_to(expected_dir)) if speed > 0.001 else 180.0
	var perp_speed: float = absf(velocity.cross(expected_dir))
	var balance_limit: float = maxf(2.0, 0.05 * maxf(absf(delta.x), absf(delta.y)))
	var balance_error: float = absf(absf(delta.x) - absf(delta.y))
	var speed_ok: bool = absf(speed - target_speed) <= 0.05 * target_speed
	var angle_ok: bool = angle <= 3.0 and perp_speed <= 0.05 * target_speed
	var balance_ok: bool = (not diagonal) or balance_error <= balance_limit
	var state: PlayerState = game.player.state
	var state_ok: bool = moving_state and running_state == running
	var ok: bool = speed_ok and angle_ok and balance_ok and state_ok
	_record(test_id, "H", "measured movement speed %.0f px/s; direction; diagonal normalization" % target_speed,
		ok,
		"speed %.0f +/-5%%; angle<=3 deg; perp<=%.1f px/s%s" % [
			target_speed, 0.05 * target_speed,
			"; diagonal imbalance<=%.2f px" % balance_limit if diagonal else ""],
		"probe=%s speed=%.2f px/s angle=%.2f deg perp=%.2f px/s delta=(%.2f, %.2f) elapsed=%.3fs balance_err=%.2f moving=%s running=%s" % [
			str(probe), speed, angle, perp_speed, delta.x, delta.y, elapsed, balance_error,
			str(moving_state), str(running_state)],
		{"probe": _vec(probe as Vector2), "expected_dir": _vec(expected_dir), "elapsed_sim_s": elapsed,
			"wall_usec": wall_usec, "start": _vec(p0), "end": _vec(p1), "keys": keys})


func _run_stop_case(test_id: String, direction: Vector2, keys: Array) -> void:
	var expected_dir: Vector2 = direction.normalized()
	var probe: Variant = _find_open_probe(expected_dir, 150.0)
	if probe == null:
		_record(test_id, "H", "stop without residual slide", false, "open probe", "not found")
		return
	await _hard_reset()
	await _teleport_player(probe as Vector2)
	for key: Variant in keys:
		_send_key(key as Key, true)
	await _physics_frames(18)
	var speed_before: float = game.player.get_current_speed()
	for i: int in range(keys.size() - 1, -1, -1):
		_send_key(keys[i] as Key, false)
	await _physics_frames(2)
	var p_stop: Vector2 = game.player.global_position
	var v_stop: float = game.player.velocity.length()
	var speed_after_2: float = game.player.get_current_speed()
	await _physics_frames(30)
	var p_later: Vector2 = game.player.global_position
	var drift: float = p_stop.distance_to(p_later)
	var ok: bool = speed_before > 80.0 and v_stop <= 0.5 and speed_after_2 <= 0.5 and drift <= 0.5
	_record(test_id, "H", "stop without residual velocity/slide",
		ok, "moving before release; velocity and speed <=0.5px/s after 2 ticks; drift <=0.5px over 30 ticks",
		"speed_before=%.1f v_after=%.3f speed_after=%.3f drift_0.5s=%.4f" % [
			speed_before, v_stop, speed_after_2, drift],
		{"keys": keys, "probe": _vec(probe as Vector2), "pos_stop": _vec(p_stop), "pos_later": _vec(p_later)})


# ---------------------------------------------------------------------------
# F1-F7, F9, F10, R and scale height checks
# ---------------------------------------------------------------------------

func _actual_body_screen_height() -> float:
	var visual: Node = game.player.get_visual()
	var sprite: Sprite2D = visual.get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		return -1.0
	return 697.0 * absf(sprite.scale.y) * game.camera.zoom_value


func _test_scale_and_control_keys() -> void:
	await _hard_reset()
	var sequence: Array[Dictionary] = [
		{"id": "SCALE-F1-90", "key": KEY_F1, "expected": 90, "toast": "Масштаб Луны: 90 px"},
		{"id": "SCALE-F2-105", "key": KEY_F2, "expected": 105, "toast": "Масштаб Луны: 105 px"},
		{"id": "SCALE-F3-120", "key": KEY_F3, "expected": 120, "toast": "Масштаб Луны: 120 px"},
	]
	for step: Dictionary in sequence:
		var before: int = game.player.state.body_screen_height
		await _tap_key(step["key"] as Key)
		await _process_frames(2)
		var expected: int = step["expected"] as int
		var state_height: int = game.player.state.body_screen_height
		var visual_height: int = game.player.get_visual().get_body_screen_height()
		var actual_screen: float = _actual_body_screen_height()
		var toast: String = game.hud.get_last_notice()
		var ok: bool = (
			before != expected or str(step["id"]) == "SCALE-F2-105"
		) and state_height == expected and visual_height == expected and absf(actual_screen - float(expected)) <= 1.5 and toast == str(step["toast"])
		_record(str(step["id"]), "H", "F%d sets body height %d px through real key and actual scale" % [
			[KEY_F1, KEY_F2, KEY_F3].find(step["key"] as Key) + 1, expected],
			ok, "state=%d visual=%d projected=%.2f+/-1.5 px toast='%s'" % [expected, expected, float(expected), str(step["toast"])],
			"before=%d state=%d visual=%d projected=%.2f px toast='%s'" % [
				before, state_height, visual_height, actual_screen, toast],
			{"camera_zoom": game.camera.zoom_value, "state_height_before": before})
	await _process_frames(2)

	await _hard_reset()
	await _tap_key(KEY_F4)
	var hidden: bool = not game.hud.is_hud_visible() and not (game.hud.get_node("HudLayout") as Control).visible
	var after_hide_pos: Vector2 = game.player.global_position
	await _tap_key(KEY_F4)
	var shown: bool = game.hud.is_hud_visible() and (game.hud.get_node("HudLayout") as Control).visible
	_record("HUD-F4-TOGGLE", "H", "F4 hides/shows HUD without moving player",
		hidden and shown and game.player.global_position.distance_to(after_hide_pos) <= 0.5,
		"hidden then visible; player unchanged",
		"hidden=%s shown=%s pos_delta=%.3f" % [str(hidden), str(shown), game.player.global_position.distance_to(after_hide_pos)])

	await _hard_reset()
	await _tap_key(KEY_F5)
	await _process_frames(2)
	var f5_on: bool = bool(game.get_public_snapshot().get("collision_debug", false)) and game.navigation.is_debug_enabled()
	await _tap_key(KEY_F5)
	await _process_frames(2)
	var f5_off: bool = not bool(game.get_public_snapshot().get("collision_debug", true)) and not game.navigation.is_debug_enabled()
	_record("DEBUG-F5-COLLISION", "H", "F5 toggles real collision/walkability debug overlay state",
		f5_on and f5_off, "collision_debug/navigation debug true then false",
		"on=%s off=%s stats=%s" % [str(f5_on), str(f5_off), str(game.navigation.get_debug_statistics())])

	await _hard_reset()
	await _tap_key(KEY_F6)
	await _process_frames(3)
	var debug_visible: bool = game.hud.is_camera_debug_visible()
	var lines: Dictionary = game.hud.get_debug_lines()
	var expected_lines: Dictionary = {
		"viewport": "1280×720", "player": "x 640.0, y 406.0", "feet": "640, 414 px",
		"body": "105 px", "camera": "A · Жёсткое слежение", "speed": "0 ед/с · покой",
		"interaction": "вне зоны взаимодействия",
	}
	var lines_ok: bool = true
	var line_mismatches: Dictionary = {}
	for key: String in expected_lines.keys():
		if str(lines.get(key, "")) != str(expected_lines[key]):
			lines_ok = false
			line_mismatches[key] = str(lines.get(key, "<missing>"))
	var fps_text: String = str(lines.get("fps", ""))
	var fps_ok: bool = fps_text.is_valid_int() and fps_text.to_int() >= 0
	await _tap_key(KEY_F6)
	await _process_frames(2)
	var f6_off: bool = not game.hud.is_camera_debug_visible()
	_record("DEBUG-F6-REAL-VALUES", "H", "F6 debug overlay shows real camera/player values and toggles",
		debug_visible and lines_ok and fps_ok and f6_off,
		"visible with %s and numeric fps; hidden on second F6" % str(expected_lines),
		"visible=%s off=%s fps='%s' mismatch=%s values=%s" % [
			str(debug_visible), str(f6_off), fps_text, str(line_mismatches), str(lines)],
		{"values": lines, "expected_subset": expected_lines})

	await _hard_reset()
	var anim_before: bool = game.player.get_visual().is_technical_animation_enabled()
	await _tap_key(KEY_F9)
	var anim_mid: bool = game.player.get_visual().is_technical_animation_enabled()
	var notice_mid: String = game.hud.get_last_notice()
	await _tap_key(KEY_F9)
	var anim_after: bool = game.player.get_visual().is_technical_animation_enabled()
	_record("CONTROL-F9-ANIMATION", "H", "F9 toggles technical animation and reports it honestly",
		anim_mid != anim_before and anim_after == anim_before,
		"technical animation toggles off/on with notice",
		"before=%s mid=%s after=%s notice='%s'" % [
			str(anim_before), str(anim_mid), str(anim_after), notice_mid])

	await _hard_reset()
	var snapshot_before: Dictionary = game.get_public_snapshot()
	var f10_mapped: int = 0
	for action: StringName in InputMap.get_actions():
		if _action_has_key(action, KEY_F10):
			f10_mapped += 1
	await _tap_key(KEY_F10)
	await _process_frames(2)
	var snapshot_after: Dictionary = game.get_public_snapshot()
	var f10_changed: bool = (
		snapshot_before.get("body_height") != snapshot_after.get("body_height")
		or snapshot_before.get("camera_mode") != snapshot_after.get("camera_mode")
		or snapshot_before.get("hud_visible") != snapshot_after.get("hud_visible")
		or snapshot_before.get("collision_debug") != snapshot_after.get("collision_debug")
		or (snapshot_before.get("player_position") as Vector2).distance_to(snapshot_after.get("player_position") as Vector2) > 0.5
	)
	_not_required("CONTROL-F10", "F10 operator control",
		"Lead decision 2026-12-23: F10 is NOT an owner requirement and is not implemented; press was observed with mapped_input_actions=%d and observable_state_changed=%s." % [
			f10_mapped, str(f10_changed)])

	await _hard_reset()
	_send_key(KEY_D, true)
	await _physics_frames(28)
	_send_key(KEY_D, false)
	await _physics_frames(2)
	var moved_pos: Vector2 = game.player.global_position
	await _tap_key(KEY_R)
	await _process_frames(2)
	var reset_pos: Vector2 = game.player.global_position
	var reset_speed: float = game.player.velocity.length()
	var reset_ok: bool = (
		moved_pos.distance_to(game.start_position) > 30.0
		and reset_pos.distance_to(game.start_position) <= 1.0
		and reset_speed <= 0.5 and not game.player.is_auto_moving()
		and game.navigation.get_debug_route().is_empty()
	)
	_record("RESET-R-START", "H", "R returns Luna to start with zero residual motion",
		reset_ok, "moved >30px, then start <=1px, speed<=0.5, no auto route",
		"moved_pos=%s reset_pos=%s dist=%.3f speed=%.3f" % [
			str(moved_pos), str(reset_pos), reset_pos.distance_to(game.start_position), reset_speed])


# ---------------------------------------------------------------------------
# Camera
# ---------------------------------------------------------------------------

func _test_camera() -> void:
	await _hard_reset()
	var canvas_feet: Vector2 = _canvas_feet_screen()
	var api_feet: Vector2 = game.camera.get_feet_screen_position()
	var feet_error: float = canvas_feet.distance_to(START_SCREEN)
	var feet_ok: bool = (
		feet_error <= 1.0 and api_feet.distance_to(START_SCREEN) <= 1.0
		and canvas_feet.distance_to(api_feet) <= 0.25
	)
	_record("CAM-FEET-START", "H", "actual canvas-transform feet position at start is (640,414)",
		feet_ok, "canvas*player == (640,414) +/-1.0 px and matches camera API",
		"canvas_feet=%s error=%.4f px api_feet=%s" % [str(canvas_feet), feet_error, str(api_feet)])

	await _hard_reset()
	var mode_before: String = game.camera.get_mode_code()
	await _tap_key(KEY_F7)
	await _process_frames(2)
	var mode_mid: String = game.camera.get_mode_code()
	var feet_mid: Vector2 = _canvas_feet_screen()
	await _tap_key(KEY_F7)
	await _process_frames(2)
	var mode_after: String = game.camera.get_mode_code()
	var feet_after: Vector2 = _canvas_feet_screen()
	await _tap_key(KEY_F7)
	await _process_frames(2)
	var mode_smooth: String = game.camera.get_mode_code()
	_record("CAM-F7-TOGGLE", "H", "F7 switches camera mode HARD<->SMOOTHED at rest",
		mode_before == "HARD" and mode_mid == "SMOOTHED" and mode_after == "HARD"
		and feet_mid.distance_to(START_SCREEN) <= 1.0 and feet_after.distance_to(START_SCREEN) <= 1.0,
		"HARD -> SMOOTHED -> HARD; feet stay at target +/-1px",
		"%s -> %s -> %s; feet_mid=%s feet_after=%s; third press=%s" % [
			mode_before, mode_mid, mode_after, str(feet_mid), str(feet_after), mode_smooth])

	await _hard_reset()
	var center_before: Vector2 = game.camera.get_actual_center()
	var player_before: Vector2 = game.player.global_position
	var sampler: LateFootSampler = LateFootSampler.new()
	sampler.viewport_ref = root
	sampler.player_ref = game.player
	root.add_child(sampler)
	await _process_frames(2)
	_send_key(KEY_D, true)
	await _physics_frames(30)
	_send_key(KEY_D, false)
	await _physics_frames(2)
	await _process_frames(2)
	sampler.set_process(false)
	var max_feet_error: float = 0.0
	for sample: Vector2 in sampler.samples:
		max_feet_error = maxf(max_feet_error, sample.distance_to(START_SCREEN))
	var sampled_frames: int = sampler.samples.size()
	sampler.queue_free()
	var player_after: Vector2 = game.player.global_position
	var center_after: Vector2 = game.camera.get_actual_center()
	var player_dx: float = player_after.x - player_before.x
	var center_dx: float = center_after.x - center_before.x
	var final_feet_error: float = _canvas_feet_screen().distance_to(START_SCREEN)
	var follow_ok: bool = (
		player_dx > 40.0 and center_dx > 0.0
		and absf(center_dx - player_dx) <= 2.0
		and max_feet_error <= 1.0 and final_feet_error <= 1.0
	)
	_record("CAM-FOLLOW-WORLD", "H", "HARD camera world center follows player; feet stay at target during movement",
		follow_ok, "player_dx>40; camera_dx tracks player_dx +/-2px; after-process feet error <=1.0px while moving, <=1px settled",
		"player_dx=%.2f camera_dx=%.2f diff=%.3f max_feet_error_after_process=%.4f samples=%d final_error=%.3f center=%s->%s" % [
			player_dx, center_dx, center_dx - player_dx, max_feet_error, sampled_frames, final_feet_error,
			str(center_before), str(center_after)],
		{"player_before": _vec(player_before), "player_after": _vec(player_after), "sampled_frames": sampled_frames})

	await _hard_reset()
	await _tap_key(KEY_F7)
	await _process_frames(2)
	var smooth_mode: String = game.camera.get_mode_code()
	var smooth_sampler: LateFootSampler = LateFootSampler.new()
	smooth_sampler.viewport_ref = root
	smooth_sampler.player_ref = game.player
	root.add_child(smooth_sampler)
	await _process_frames(2)
	_send_key(KEY_D, true)
	await _physics_frames(32)
	_send_key(KEY_D, false)
	smooth_sampler.set_process(false)
	var max_lag: float = 0.0
	var min_lag: float = INF
	for sample: Vector2 in smooth_sampler.samples:
		var err: float = sample.distance_to(START_SCREEN)
		max_lag = maxf(max_lag, err)
		min_lag = minf(min_lag, err)
	var smooth_samples: int = smooth_sampler.samples.size()
	smooth_sampler.queue_free()
	var released_ms: int = Time.get_ticks_msec()
	var converged_ms: int = -1
	var stable_frames: int = 0
	var sample_frames: int = 0
	while Time.get_ticks_msec() - released_ms <= 2600:
		await process_frame
		sample_frames += 1
		var err2: float = _canvas_feet_screen().distance_to(START_SCREEN)
		if err2 <= 1.5:
			if converged_ms < 0:
				converged_ms = Time.get_ticks_msec() - released_ms
			stable_frames += 1
			if stable_frames >= 12 and Time.get_ticks_msec() - released_ms > converged_ms + 150:
				break
		else:
			if converged_ms >= 0:
				converged_ms = -1
			stable_frames = 0
	var final_smooth_err: float = _canvas_feet_screen().distance_to(START_SCREEN)
	var smooth_ok: bool = (
		smooth_mode == "SMOOTHED" and max_lag > 2.0
		and converged_ms >= 0 and converged_ms <= 2000 and stable_frames >= 12 and final_smooth_err <= 1.5
	)
	_record("CAM-F7-SMOOTHED-FOLLOW", "H", "F7 mode B has measurable smooth lag and converges to feet target",
		smooth_ok, "SMOOTHED; max lag >2px during 32-frame move; converge <=1.5px within 2.0s after release and stay stable",
		"mode=%s max_lag=%.2fpx min_lag=%.2fpx samples=%d converged_ms=%d stable_frames=%d final_err=%.3f" % [
			smooth_mode, max_lag, min_lag, smooth_samples, converged_ms, stable_frames, final_smooth_err],
		{"sample_frames": sample_frames, "sampler_frames": smooth_samples})
	await _tap_key(KEY_F7)
	await _process_frames(2)
	var restored_mode: String = game.camera.get_mode_code()
	var restored_err: float = _canvas_feet_screen().distance_to(START_SCREEN)
	_record("CAM-F7-HARD-RESTORE", "H", "F7 returns to HARD and snaps feet to target",
		restored_mode == "HARD" and restored_err <= 1.0,
		"HARD; feet error <=1px", "mode=%s feet_error=%.3fpx" % [restored_mode, restored_err])

	await _hard_reset()
	var extremes: Dictionary = _extreme_walkable_points()
	var limit_results: Dictionary = {}
	var limits_ok: bool = true
	for edge: String in ["LEFT", "RIGHT", "TOP", "BOTTOM"]:
		if not extremes.has(edge):
			limits_ok = false
			limit_results[edge] = "no walkable point"
			continue
		var p: Vector2 = extremes[edge] as Vector2
		await _hard_reset()
		await _teleport_player(p)
		var inverse: Transform2D = root.get_canvas_transform().affine_inverse()
		var corners_world: Array[Vector2] = [
			inverse * Vector2(0, 0), inverse * Vector2(1280, 0),
			inverse * Vector2(1280, 720), inverse * Vector2(0, 720),
		]
		var min_x: float = INF
		var min_y: float = INF
		var max_x: float = -INF
		var max_y: float = -INF
		for cw: Vector2 in corners_world:
			min_x = minf(min_x, cw.x)
			min_y = minf(min_y, cw.y)
			max_x = maxf(max_x, cw.x)
			max_y = maxf(max_y, cw.y)
		var world_rect: Rect2 = _world_rect()
		var inside_ok: bool = (
			min_x >= world_rect.position.x - 1.0 and min_y >= world_rect.position.y - 1.0
			and max_x <= world_rect.end.x + 1.0 and max_y <= world_rect.end.y + 1.0
		)
		if not inside_ok:
			limits_ok = false
		limit_results[edge] = {
			"player_at": _vec(p), "view_aabb_min": [snappedf(min_x, 0.01), snappedf(min_y, 0.01)],
			"view_aabb_max": [snappedf(max_x, 0.01), snappedf(max_y, 0.01)],
			"feet_screen": _vec(_canvas_feet_screen()),
			"inside_world": inside_ok,
		}
	_record("CAM-LIMITS-WORLD", "H", "Camera2D limits keep the visible world rectangle inside the bounded 1280x704 world",
		limits_ok, "all four viewport corners in world_rect +/-1px at extreme walkable points",
		"extremes=%s results=%s" % [str(extremes), str(limit_results)], {"limits": limit_results})
	_pending("PENDING-GRAPHICAL-NO-BLACK", "G", "Camera limits show no black/empty pixels at edges",
		"Headless verifies camera geometry only; actual rendered edge pixels need graphical capture/pixel check.")
	await _hard_reset()


func _extreme_walkable_points() -> Dictionary:
	var out: Dictionary = {}
	var left: Vector2 = _walkable_points[0]
	var right: Vector2 = _walkable_points[0]
	var top: Vector2 = _walkable_points[0]
	var bottom: Vector2 = _walkable_points[0]
	for p: Vector2 in _walkable_points:
		if p.x < left.x:
			left = p
		if p.x > right.x:
			right = p
		if p.y < top.y:
			top = p
		if p.y > bottom.y:
			bottom = p
	out["LEFT"] = left
	out["RIGHT"] = right
	out["TOP"] = top
	out["BOTTOM"] = bottom
	return out


# ---------------------------------------------------------------------------
# Collision probes and real movement against blockers
# ---------------------------------------------------------------------------

func _find_blocker_probe(kind: String) -> Dictionary:
	var target_indices: Array[int] = []
	for i: int in _blocker_meta.size():
		var b_kind: String = str(_blocker_meta[i].get("kind", ""))
		if b_kind == kind or (kind == "tree" and b_kind.begins_with("tree")):
			target_indices.append(i)
	if target_indices.is_empty():
		return {}
	var dirs: Array[Dictionary] = [
		{"name": "UP", "vec": Vector2(0, -1), "keys": [KEY_W]},
		{"name": "DOWN", "vec": Vector2(0, 1), "keys": [KEY_S]},
		{"name": "LEFT", "vec": Vector2(-1, 0), "keys": [KEY_A]},
		{"name": "RIGHT", "vec": Vector2(1, 0), "keys": [KEY_D]},
		{"name": "UP_LEFT", "vec": Vector2(-1, -1).normalized(), "keys": [KEY_W, KEY_A]},
		{"name": "UP_RIGHT", "vec": Vector2(1, -1).normalized(), "keys": [KEY_W, KEY_D]},
		{"name": "DOWN_LEFT", "vec": Vector2(-1, 1).normalized(), "keys": [KEY_S, KEY_A]},
		{"name": "DOWN_RIGHT", "vec": Vector2(1, 1).normalized(), "keys": [KEY_S, KEY_D]},
	]
	for target_index: int in target_indices:
		var search_rect: Rect2 = _blocker_rects[target_index].grow(110.0)
		for d: Dictionary in dirs:
			var dir_vec: Vector2 = d["vec"] as Vector2
			for start: Vector2 in _walkable_points:
				if not search_rect.has_point(start):
					continue
				if not game.navigation.is_world_position_walkable(start) or _inside_any_blocker(start):
					continue
				var hit_distance: float = -1.0
				var early_blocker: bool = false
				var step: int = 1
				while step <= 38:
					var p: Vector2 = start + dir_vec * (float(step) * 4.0)
					if not _world_rect().has_point(p):
						break
					if _inside_named_blocker(p, target_index):
						hit_distance = float(step) * 4.0
						break
					if _inside_any_blocker(p):
						early_blocker = true
						break
					step += 1
				if early_blocker or hit_distance < 8.0 or hit_distance > 92.0:
					continue
				return {
					"start": start, "dir": dir_vec, "dir_name": str(d["name"]),
					"keys": d["keys"], "hit_distance": hit_distance, "blocker_index": target_index,
				}
	return {}


func _test_collisions() -> void:
	var specs: Array[Dictionary] = [
		{"id": "COL-WATER", "kind": "water", "label": "water"},
		{"id": "COL-ARCHITECTURE", "kind": "architecture", "label": "architecture"},
		{"id": "COL-TREE", "kind": "tree", "label": "tree"},
		{"id": "COL-LAMP", "kind": "street_lamp", "label": "street lamp"},
	]
	for spec: Dictionary in specs:
		var kind: String = str(spec["kind"])
		var probe: Dictionary = _find_blocker_probe(kind)
		if probe.is_empty():
			_record(str(spec["id"]), "H", "%s blocks real player movement" % str(spec["label"]), false,
				"walkable approach straight toward %s" % kind, "no probe found")
			continue
		await _run_blocker_case(str(spec["id"]), kind, probe)
	await _run_boundary_cases()


func _run_blocker_case(test_id: String, kind: String, probe: Dictionary) -> void:
	await _hard_reset()
	await _teleport_player(probe["start"] as Vector2)
	var start: Vector2 = game.player.global_position
	var dir_vec: Vector2 = probe["dir"] as Vector2
	var keys: Array = probe["keys"] as Array
	var hit_distance: float = float(probe["hit_distance"])
	for key: Variant in keys:
		_send_key(key as Key, true)
	var entered_blocker: bool = false
	var left_world: bool = false
	var first_bad_pos: Vector2 = Vector2.ZERO
	var min_distance_to_start: float = INF
	var max_distance_from_start: float = 0.0
	var ticks: int = 0
	for _i: int in 60:
		await physics_frame
		ticks += 1
		var pos: Vector2 = game.player.global_position
		var moved: float = pos.distance_to(start)
		min_distance_to_start = minf(min_distance_to_start, moved)
		max_distance_from_start = maxf(max_distance_from_start, moved)
		if not entered_blocker and _inside_any_blocker(pos):
			entered_blocker = true
			first_bad_pos = pos
		if not _world_rect().has_point(pos):
			left_world = true
			if first_bad_pos == Vector2.ZERO:
				first_bad_pos = pos
	for key: Variant in keys:
		_send_key(key as Key, false)
	await _physics_frames(2)
	var final_pos: Vector2 = game.player.global_position
	var along: float = (final_pos - start).dot(dir_vec)
	var passed_beyond: bool = along > hit_distance + 12.0
	var ok: bool = not entered_blocker and not left_world and not passed_beyond and max_distance_from_start > 0.5
	_record(test_id, "H", "%s blocks player movement along real path (no penetration/tunneling)" % kind,
		ok, "never inside any blocked polygon; inside world; along<=hit_distance+12px",
		"blocker=%s start=%s dir=%s hit=%.1f along=%.2f moved_max=%.2f entered=%s left_world=%s first_bad=%s final=%s ticks=%d" % [
			str(_blocker_meta[probe["blocker_index"] as int].get("id", "")), str(start), str(dir_vec),
			hit_distance, along, max_distance_from_start, str(entered_blocker), str(left_world),
			str(first_bad_pos), str(final_pos), ticks],
		{"probe": {"start": _vec(probe["start"] as Vector2), "dir": _vec(dir_vec), "hit_distance": hit_distance,
			"dir_name": str(probe["dir_name"]), "blocker": _blocker_meta[probe["blocker_index"] as int]}})


func _run_boundary_cases() -> void:
	var extremes: Dictionary = _extreme_walkable_points()
	var edges: Array[Dictionary] = [
		{"name": "LEFT", "key": KEY_A, "dir": Vector2(-1, 0)},
		{"name": "RIGHT", "key": KEY_D, "dir": Vector2(1, 0)},
		{"name": "TOP", "key": KEY_W, "dir": Vector2(0, -1)},
		{"name": "BOTTOM", "key": KEY_S, "dir": Vector2(0, 1)},
	]
	for edge: Dictionary in edges:
		var name: String = str(edge["name"])
		if not extremes.has(name):
			_record("COL-MAP-BOUNDARY-" + name, "H", "player cannot leave bounded map", false,
				"walkable boundary point", "not found")
			continue
		var start: Vector2 = extremes[name] as Vector2
		await _hard_reset()
		await _teleport_player(start)
		_send_key(edge["key"] as Key, true)
		var escaped_world: bool = false
		var left_walkable: bool = false
		var first_bad: Vector2 = Vector2.ZERO
		var max_radius: float = 0.0
		for _i: int in 55:
			await physics_frame
			var pos: Vector2 = game.player.global_position
			max_radius = maxf(max_radius, pos.distance_to(start))
			if not escaped_world and not _world_rect().has_point(pos):
				escaped_world = true
				first_bad = pos
			if not left_walkable and not _inside_walkable_union(pos):
				left_walkable = true
				if first_bad == Vector2.ZERO:
					first_bad = pos
		_send_key(edge["key"] as Key, false)
		await _physics_frames(2)
		var final_pos: Vector2 = game.player.global_position
		var ok: bool = not escaped_world and not left_walkable
		_record("COL-MAP-BOUNDARY-" + name, "H", "map/walk boundary cannot be left at %s edge" % name,
			ok, "position stays inside 1280x704 world and walkable union every tick",
			"start=%s max_move=%.2f final=%s escaped_world=%s left_walkable=%s first_bad=%s" % [
				str(start), max_radius, str(final_pos), str(escaped_world), str(left_walkable), str(first_bad)],
			{"dir": str(edge["dir"]), "raw_cell": _vec(start)})


# ---------------------------------------------------------------------------
# Pointer UI, click-to-move, joystick, abilities
# ---------------------------------------------------------------------------

func _wait_auto_done(timeout_ms: int = 9000) -> int:
	var start_ms: int = Time.get_ticks_msec()
	var frames: int = 0
	while Time.get_ticks_msec() - start_ms < timeout_ms:
		await physics_frame
		frames += 1
		if not game.player.is_auto_moving():
			break
	await _process_frames(2)
	return Time.get_ticks_msec() - start_ms


func _test_pointer_clickmove_joystick_abilities() -> void:
	# UI click isolation.
	await _hard_reset()
	var hud_targets: Array[Dictionary] = [
		{"name": "StatusPanel", "path": "HudLayout/StatusPanel"},
		{"name": "QuestCard", "path": "HudLayout/QuestCard"},
		{"name": "Minimap", "path": "HudLayout/Minimap"},
		{"name": "ChatPanel", "path": "HudLayout/ChatPanel"},
	]
	var ui_results: Dictionary = {}
	var ui_ok: bool = true
	for target: Dictionary in hud_targets:
		await _hard_reset()
		var control: Control = game.hud.get_node_or_null(str(target["path"])) as Control
		if control == null:
			ui_ok = false
			ui_results[str(target["name"])] = "missing"
			continue
		var pos0: Vector2 = game.player.global_position
		await _click_control(control)
		await _process_frames(2)
		var pos1: Vector2 = game.player.global_position
		var route: PackedVector2Array = game.navigation.get_debug_route()
		var item_ok: bool = (
			not game.player.is_auto_moving() and route.is_empty()
			and pos1.distance_to(pos0) <= 0.5 and game.player.get_current_speed() <= 0.5
		)
		if not item_ok:
			ui_ok = false
		ui_results[str(target["name"])] = {
			"click": _vec(control.get_global_rect().get_center()), "auto": game.player.is_auto_moving(),
			"route_size": route.size(), "pos_delta": snappedf(pos1.distance_to(pos0), 0.001),
		}
	_record("UI-CLICK-ISOLATION", "G/H", "HUD clicks must not trigger ground click-to-move or move player",
		ui_ok, "StatusPanel/QuestCard/Minimap/ChatPanel clicks: auto=false, route empty, pos_delta<=0.5px",
		str(ui_results), {"components": ui_results})

	# Valid click-to-move by real mouse click at projected ground point.
	await _hard_reset()
	var target_world: Vector2 = Vector2(800.0, 406.0)
	var target_screen: Vector2 = game.camera.world_to_screen(target_world)
	var move_start: Vector2 = game.player.global_position
	await _click_at(target_screen)
	await _process_frames(3)
	var auto_started: bool = game.player.is_auto_moving()
	var route_valid: PackedVector2Array = game.navigation.get_debug_route()
	var waited_ms: int = await _wait_auto_done(6000)
	var end_pos: Vector2 = game.player.global_position
	var moved_dist: float = end_pos.distance_to(move_start)
	var goal_error: float = end_pos.distance_to(target_world)
	var auto_stopped: bool = not game.player.is_auto_moving() and game.player.velocity.length() <= 0.5
	var cm_valid_ok: bool = auto_started and route_valid.size() >= 2 and moved_dist > 40.0 and goal_error <= 12.0 and auto_stopped
	_record("CLICKMOVE-VALID", "G/H", "real left click on valid ground builds A* route and moves player to it",
		cm_valid_ok, "auto starts after actual click; route non-empty; arrives within 12px; stops",
		"screen=%s auto_started=%s route_size=%d start=%s end=%s moved=%.2f goal_error=%.2f waited_ms=%d auto_stopped=%s" % [
			str(target_screen), str(auto_started), route_valid.size(), str(move_start), str(end_pos),
			moved_dist, goal_error, waited_ms, str(auto_stopped)],
		{"target_world": _vec(target_world), "route": str(route_valid)})

	# Invalid click-to-move target.
	await _hard_reset()
	var invalid_target: Vector2 = Vector2(400.0, 500.0)
	var invalid_ok: bool = not game.navigation.is_world_position_walkable(invalid_target)
	var before_invalid: Vector2 = game.player.global_position
	game._handle_ground_click(invalid_target)
	await _process_frames(3)
	var invalid_route: PackedVector2Array = game.navigation.get_debug_route()
	var invalid_notice: String = game.hud.get_last_notice()
	var invalid_pass: bool = (
		invalid_ok and not game.player.is_auto_moving() and invalid_route.is_empty()
		and game.player.global_position.distance_to(before_invalid) <= 0.5
		and invalid_notice == "Сюда нельзя пройти: выберите каменную площадку или дорожку."
	)
	_record("CLICKMOVE-INVALID", "H", "invalid/blocked ground click creates no path and no movement",
		invalid_pass, "blocked target; route empty; player static; honest toast",
		"target=%s target_blocked=%s auto=%s route=%d pos_delta=%.3f notice='%s'" % [
			str(invalid_target), str(invalid_ok), str(game.player.is_auto_moving()), invalid_route.size(),
			game.player.global_position.distance_to(before_invalid), invalid_notice])

	# Manual key cancels auto.
	await _hard_reset()
	game._handle_ground_click(Vector2(840.0, 406.0))
	await _physics_frames(12)
	var cancel_was_auto: bool = game.player.is_auto_moving()
	var at_cancel: Vector2 = game.player.global_position
	_send_key(KEY_A, true)
	await _physics_frames(8)
	_send_key(KEY_A, false)
	await _physics_frames(2)
	var after_cancel: Vector2 = game.player.global_position
	var cancel_dx: float = after_cancel.x - at_cancel.x
	var cancel_ok: bool = (
		cancel_was_auto and not game.player.is_auto_moving()
		and game.navigation.get_debug_route().is_empty() and cancel_dx < -2.0
	)
	_record("CLICKMOVE-MANUAL-CANCEL", "H", "manual movement key immediately takes over/cancels auto route",
		cancel_ok, "auto active before; false after A held; debug route cleared; manual dx< -2px",
		"was_auto=%s after_auto=%s route=%d dx=%.3f pos=%s" % [
			str(cancel_was_auto), str(game.player.is_auto_moving()),
			game.navigation.get_debug_route().size(), cancel_dx, str(after_cancel)])

	# API joystick vector pathway.
	await _hard_reset()
	var joy_before: Vector2 = game.player.global_position
	game._on_joystick_vector_changed(Vector2(1, 0))
	await _physics_frames(30)
	var joy_mid: Vector2 = game.player.global_position
	var joy_speed: float = game.player.get_current_speed()
	var joy_dir: Vector2 = game.player.get_move_direction()
	game._on_joystick_vector_changed(Vector2.ZERO)
	await _physics_frames(2)
	var joy_stop: Vector2 = game.player.global_position
	await _physics_frames(15)
	var joy_drift: float = game.player.global_position.distance_to(joy_stop)
	var joy_dx: float = joy_mid.x - joy_before.x
	var joy_dy: float = joy_mid.y - joy_before.y
	var joy_api_ok: bool = joy_dx > 30.0 and absf(joy_dy) <= 1.0 and absf(joy_speed - 180.0) <= 9.0 and joy_drift <= 0.5
	_record("JOY-METHOD-VECTOR", "H", "joystick vector API drives real player movement and release stops",
		joy_api_ok, "hold (1,0): moves east ~180px/s, dy~0; zero vector stops; drift<=0.5px",
		"dx=%.2f dy=%.2f speed=%.2f dir=%s drift=%.3f" % [
			joy_dx, joy_dy, joy_speed, str(joy_dir), joy_drift])

	# Real GUI mouse drag on VirtualJoystick.
	await _hard_reset()
	var stick: Control = game.hud.get_node_or_null("HudLayout/VirtualJoystick") as Control
	var stick_center: Vector2 = stick.get_global_rect().get_center()
	var stick_drag: Vector2 = stick_center + Vector2(36.0, 0.0)
	var gui_start: Vector2 = game.player.global_position
	_send_mouse_move(stick_center)
	await _process_frames(2)
	_send_mouse_button(stick_center, true)
	await _process_frames(2)
	_send_mouse_move(stick_drag, MOUSE_BUTTON_MASK_LEFT)
	await _process_frames(2)
	await _physics_frames(30)
	var gui_value: Vector2 = game.hud.get_joystick_vector()
	var gui_mid: Vector2 = game.player.global_position
	var gui_speed: float = game.player.get_current_speed()
	_send_mouse_move(stick_center + Vector2(120.0, 0.0), MOUSE_BUTTON_MASK_LEFT)
	await _process_frames(1)
	_send_mouse_button(stick_center + Vector2(120.0, 0.0), false)
	await _process_frames(3)
	var gui_released: Vector2 = game.hud.get_joystick_vector()
	await _physics_frames(2)
	var gui_stop_pos: Vector2 = game.player.global_position
	await _physics_frames(15)
	var gui_drift: float = game.player.global_position.distance_to(gui_stop_pos)
	var gui_dx: float = gui_mid.x - gui_start.x
	var gui_dy: float = gui_mid.y - gui_start.y
	var joy_gui_ok: bool = (
		absf(gui_value.x - 0.75) <= 0.03 and absf(gui_value.y) <= 0.03
		and gui_dx > 20.0 and absf(gui_dy) <= 1.0 and absf(gui_speed - 135.0) <= 8.0
		and gui_released.length() <= 0.01 and gui_drift <= 0.5
	)
	_record("JOY-GUI-DRAG", "G/H", "real mouse drag on HUD joystick produces vector/movement; release clamps and stops",
		joy_gui_ok, "drag 36px right -> value x~0.75; east movement ~135px/s; release -> zero and drift<=0.5px",
		"center=%s value=%s dx=%.2f dy=%.2f speed=%.2f released_value=%s drift=%.3f" % [
			str(stick_center), str(gui_value), gui_dx, gui_dy, gui_speed, str(gui_released), gui_drift],
		{"stick_rect": str(stick.get_global_rect())})
	# Clear any focus left by clicking.
	await _hard_reset()

	# Abilities: hover, pressed state, exact not-implemented notices.
	var ids: Array[String] = ["arcane_star", "healing", "shield", "lightning", "teleport"]
	var titles: Dictionary = {
		"arcane_star": "Звёздный разряд", "healing": "Исцеление", "shield": "Щит",
		"lightning": "Молния", "teleport": "Телепорт",
	}
	var neutral: Vector2 = Vector2(640.0, 260.0)
	for id: String in ids:
		await _hard_reset()
		await _move_mouse(neutral)
		var btn: Control = game.hud.get_node_or_null("HudLayout/ControlsRoot/Ability_" + id) as Control
		var before_states: Dictionary = game.hud.get_ability_button_states()
		var pos_before: Vector2 = game.player.global_position
		await _move_mouse(btn.get_global_rect().get_center())
		var hover_states: Dictionary = game.hud.get_ability_button_states()
		var hover_ok: bool = (
			str(before_states.get(id, "")) == "ready" and str(hover_states.get(id, "")) == "hover"
			and game.player.global_position.distance_to(pos_before) <= 0.5
		)
		_record("ABILITY-HOVER-" + id.to_upper(), "G/H", "ability %s shows hover feedback via real pointer" % id,
			hover_ok, "ready before; hover on pointer enter; player static",
			"before=%s hover=%s pos_delta=%.3f" % [
				str(before_states.get(id, "")), str(hover_states.get(id, "")),
				game.player.global_position.distance_to(pos_before)],
			{"rect": str(btn.get_global_rect())})
		await _move_mouse(neutral)

		var center_pos: Vector2 = btn.get_global_rect().get_center()
		_send_mouse_move(center_pos)
		await _process_frames(2)
		_send_mouse_button(center_pos, true)
		await _process_frames(2)
		var down_state: String = str(game.hud.get_ability_button_states().get(id, ""))
		_send_mouse_button(center_pos, false)
		await _process_frames(3)
		var after_state: String = str(game.hud.get_ability_button_states().get(id, ""))
		var notice: String = game.hud.get_last_notice()
		var expected_notice: String = "«%s»: пока не реализовано." % str(titles[id])
		var press_ok: bool = (
			down_state == "pressed" and after_state != "pressed"
			and notice == expected_notice
			and game.player.global_position.distance_to(pos_before) <= 0.5
			and not game.player.is_auto_moving()
		)
		_record("ABILITY-PRESSED-" + id.to_upper(), "G/H", "ability %s pressed feedback and honest not-implemented notice" % id,
			press_ok, "pressed while down; releases; notice='%s'; no movement" % expected_notice,
			"down=%s after=%s notice='%s' pos_delta=%.3f auto=%s" % [
				down_state, after_state, notice,
				game.player.global_position.distance_to(pos_before), str(game.player.is_auto_moving())])
		await _move_mouse(neutral)

	await _hard_reset()
	var attack: Control = game.hud.get_node_or_null("HudLayout/ControlsRoot/MainAttackButton") as Control
	var attack_center: Vector2 = attack.get_global_rect().position + Vector2(72.0, 66.0)
	var attack_pos: Vector2 = game.player.global_position
	await _click_at(attack_center)
	await _process_frames(2)
	var attack_notice: String = game.hud.get_last_notice()
	var attack_ok: bool = (
		attack_notice == EXPECTED_ATTACK_NOTICE
		and game.player.global_position.distance_to(attack_pos) <= 0.5
		and not game.player.is_auto_moving()
	)
	_record("ATTACK-NOTICE", "G/H", "main attack button reports not implemented and does not move player",
		attack_ok, "notice='%s'; player static" % EXPECTED_ATTACK_NOTICE,
		"notice='%s' pos_delta=%.3f auto=%s" % [
			attack_notice, game.player.global_position.distance_to(attack_pos), str(game.player.is_auto_moving())])
	await _hard_reset()


# ---------------------------------------------------------------------------
# Portal flow, exact texts, continue/cancel/Esc, minimap update, R return
# ---------------------------------------------------------------------------

func _test_portal_flow() -> void:
	await _hard_reset()
	# E outside range does nothing.
	var outside_before: Vector2 = game.player.global_position
	await _tap_key(KEY_E)
	await _process_frames(2)
	var outside_ok: bool = (
		not game.hud.is_portal_dialog_open() and not game.portal.is_player_in_range()
		and game.player.global_position.distance_to(outside_before) <= 0.5
	)
	_record("PORTAL-E-OUTSIDE", "H", "E outside portal range opens nothing",
		outside_ok, "dialog=false; in_range=false; player unchanged",
		"dialog=%s in_range=%s pos_delta=%.3f" % [
			str(game.hud.is_portal_dialog_open()), str(game.portal.is_player_in_range()),
			game.player.global_position.distance_to(outside_before)])

	# Reach portal from start by the actual A* path and auto-walk (no teleport).
	var prompt: Control = game.hud.get_node_or_null("HudLayout/InteractionPrompt") as Control
	var prompt_before: bool = prompt.is_visible_in_tree()
	var trigger: Vector2 = game.portal.get_trigger_world()
	var route_from_start: PackedVector2Array = game.navigation.find_path(game.player.global_position, trigger)
	var route_length: float = game.navigation.route_length(route_from_start)
	game._handle_ground_click(trigger)
	await _process_frames(3)
	var auto_started: bool = game.player.is_auto_moving()
	var traced_positions: int = 0
	var last_traced: Vector2 = game.player.global_position
	var max_step: float = 0.0
	var started_ms: int = Time.get_ticks_msec()
	while game.player.is_auto_moving() and Time.get_ticks_msec() - started_ms < 10000:
		await physics_frame
		traced_positions += 1
		var now: Vector2 = game.player.global_position
		max_step = maxf(max_step, now.distance_to(last_traced))
		last_traced = now
	await _process_frames(3)
	var reach_ms: int = Time.get_ticks_msec() - started_ms
	var reached_pos: Vector2 = game.player.global_position
	var in_range: bool = game.portal.is_player_in_range()
	var prompt_visible: bool = prompt != null and prompt.is_visible_in_tree()
	var prompt_text: String = game.hud.get_interaction_prompt_text()
	var reach_ok: bool = (
		route_from_start.size() >= 2 and route_length > 100.0 and auto_started
		and traced_positions > 60 and not game.player.is_auto_moving()
		and reached_pos.distance_to(trigger) <= 10.0 and in_range
		and not prompt_before and prompt_visible and prompt_text == "[E] Войти в портал"
	)
	_record("PORTAL-REACH-ASTAR", "H", "portal is reachable from start by real A* auto-walk; prompt appears in range",
		reach_ok, "A* route>100px; auto movement completes at trigger <=10px; in_range; prompt '[E] Войти в портал'",
		"route_points=%d route_length=%.1f auto_started=%s traced_ticks=%d max_tick_step=%.2f reached=%s trigger=%s dist=%.2f in_range=%s prompt_before=%s prompt_visible=%s prompt='%s' ms=%d" % [
			route_from_start.size(), route_length, str(auto_started), traced_positions, max_step,
			str(reached_pos), str(trigger), reached_pos.distance_to(trigger), str(in_range),
			str(prompt_before), str(prompt_visible), prompt_text, reach_ms],
		{"route": str(route_from_start)})

	# Open with E, verify exact dialog texts and buttons.
	await _tap_key(KEY_E)
	await _process_frames(3)
	var dialog: Control = game.hud.get_node_or_null("HudLayout/PortalDialog") as Control
	var texts: Dictionary = game.hud.get_portal_dialog_texts()
	var expected_texts: Dictionary = {
		"title": EXPECTED_PORTAL_TITLE, "body": EXPECTED_PORTAL_BODY,
		"continue": EXPECTED_PORTAL_CONTINUE, "cancel": EXPECTED_PORTAL_CANCEL,
		"close": "×", "inline_status": "",
	}
	var text_mismatch: Dictionary = {}
	for key: String in expected_texts.keys():
		if str(texts.get(key, "<missing>")) != str(expected_texts[key]):
			text_mismatch[key] = [str(texts.get(key, "<missing>")), str(expected_texts[key])]
	var dialog_open_ok: bool = (
		game.hud.is_portal_dialog_open() and dialog != null and dialog.is_visible_in_tree()
		and game.player.is_movement_enabled() == false
		and str(game.get_public_snapshot().get("dialog_open")) == "true"
	)
	_record("PORTAL-OPEN-E", "H", "E opens the portal dialog and locks player movement",
		dialog_open_ok, "dialog visible; modal_open; movement disabled",
		"dialog_open=%s dialog_visible=%s player_movement_enabled=%s" % [
			str(game.hud.is_portal_dialog_open()), str(dialog != null and dialog.is_visible_in_tree()),
			str(game.player.is_movement_enabled())])
	_record("PORTAL-EXACT-TEXT", "H", "exact portal title/body/buttons",
		text_mismatch.is_empty(), str(expected_texts),
		"observed=%s mismatch=%s" % [str(texts), str(text_mismatch)], {"observed": texts})

	# Continue via real mouse click: exact honest notice, no transition.
	var continue_btn: Button = dialog.get_node_or_null("DialogCard/ContinueButton") as Button
	var cancel_btn: Button = dialog.get_node_or_null("DialogCard/CancelButton") as Button
	var scene_before: Node = current_scene
	var pos_before_continue: Vector2 = game.player.global_position
	await _click_control(continue_btn)
	await _process_frames(2)
	var after_continue_texts: Dictionary = game.hud.get_portal_dialog_texts()
	var notice_inline: String = str(after_continue_texts.get("inline_status", ""))
	var notice_last: String = game.hud.get_last_notice()
	var chat_after: Array = game.hud.get_chat_lines()
	var chat_has_notice: bool = false
	for line: Variant in chat_after:
		if str(line) == "Система: " + EXPECTED_PORTAL_NOTICE:
			chat_has_notice = true
	var continue_ok: bool = (
		notice_inline == EXPECTED_PORTAL_NOTICE and notice_last == EXPECTED_PORTAL_NOTICE
		and chat_has_notice and current_scene == scene_before
		and game.player.global_position.distance_to(pos_before_continue) <= 0.5
		and game.hud.is_portal_dialog_open() and not game.player.is_auto_moving()
	)
	_record("PORTAL-CONTINUE-HONEST-NOTICE", "G/H", "Continue shows exact honest notice and does not change location",
		continue_ok, "inline_status=last_notice='%s'; system chat has it; scene/player unchanged" % EXPECTED_PORTAL_NOTICE,
		"inline='%s' last='%s' chat_has=%s scene_same=%s pos_delta=%.3f dialog_open=%s" % [
			notice_inline, notice_last, str(chat_has_notice), str(current_scene == scene_before),
			game.player.global_position.distance_to(pos_before_continue), str(game.hud.is_portal_dialog_open())])

	# Cancel via real mouse click closes dialog and restores prompt.
	await _click_control(cancel_btn)
	await _process_frames(3)
	var cancel_closed: bool = not game.hud.is_portal_dialog_open() and game.player.is_movement_enabled()
	var prompt_after_cancel: bool = prompt != null and prompt.is_visible_in_tree()
	_record("PORTAL-CANCEL-CLOSES", "G/H", "Cancel button closes the dialog, restores movement/prompt",
		cancel_closed and prompt_after_cancel, "dialog false; movement enabled; prompt visible in range",
		"dialog_open=%s movement_enabled=%s prompt_visible=%s" % [
			str(game.hud.is_portal_dialog_open()), str(game.player.is_movement_enabled()), str(prompt_after_cancel)])

	# Reopen, Esc closes, no process exit.
	await _tap_key(KEY_E)
	await _process_frames(2)
	var reopened: bool = game.hud.is_portal_dialog_open()
	await _tap_key(KEY_ESCAPE)
	await _process_frames(2)
	var esc_closed: bool = not game.hud.is_portal_dialog_open() and game.player.is_movement_enabled() and current_scene != null
	var prompt_after_esc: bool = prompt != null and prompt.is_visible_in_tree()
	_record("PORTAL-ESC-CLOSES", "H", "Esc closes portal dialog, restores state and does not exit game",
		reopened and esc_closed and prompt_after_esc,
		"reopen via E; Esc -> dialog false; movement enabled; prompt visible",
		"reopened=%s dialog_open=%s movement_enabled=%s prompt_visible=%s" % [
			str(reopened), str(game.hud.is_portal_dialog_open()), str(game.player.is_movement_enabled()),
			str(prompt_after_esc)])

	# Open again, Continue, Esc closes inline notice/dialog; then R returns to start and hides prompt.
	await _tap_key(KEY_E)
	await _process_frames(2)
	await _click_control(continue_btn)
	await _process_frames(2)
	var notice_repeated: String = str(game.hud.get_portal_dialog_texts().get("inline_status", ""))
	await _tap_key(KEY_ESCAPE)
	await _process_frames(2)
	var repeat_closed: bool = not game.hud.is_portal_dialog_open()
	_record("PORTAL-REOPEN-REPEAT", "G/H", "dialog can be reopened; Continue notice repeats; Esc closes",
		reopen_e_bypassed(notice_repeated, repeat_closed),
		"reopened dialog; repeated notice exact; closed by Esc",
		"notice_after_second_continue='%s' closed_after_esc=%s" % [notice_repeated, str(repeat_closed)])

	await _tap_key(KEY_R)
	await _process_frames(3)
	var reset_pos: Vector2 = game.player.global_position
	var prompt_after_reset: bool = prompt != null and prompt.is_visible_in_tree()
	var reset_ok: bool = (
		reset_pos.distance_to(game.start_position) <= 1.0
		and not game.portal.is_player_in_range()
		and not prompt_after_reset and not game.hud.is_portal_dialog_open()
		and game.player.velocity.length() <= 0.5
	)
	_record("PORTAL-RESET-HIDES-PROMPT", "H", "R from portal returns to start, hides prompt, keeps dialog closed",
		reset_ok, "start <=1px; out of range; prompt hidden; dialog closed; velocity zero",
		"pos=%s dist=%.3f in_range=%s prompt_visible=%s dialog=%s" % [
			str(reset_pos), reset_pos.distance_to(game.start_position), str(game.portal.is_player_in_range()),
			str(prompt_after_reset), str(game.hud.is_portal_dialog_open())])

	# Minimap marker: real movement D 0.5s, independent map-projection oracle.
	await _hard_reset()
	var minimap: Control = game.hud.get_node_or_null("HudLayout/Minimap") as Control
	var markers_before: Dictionary = minimap.call("get_marker_positions")
	var world_before: Vector2 = game.player.global_position
	var expected_before: Vector2 = _expected_minimap_marker(world_before)
	_send_key(KEY_D, true)
	await _physics_frames(30)
	_send_key(KEY_D, false)
	await _process_frames(3)
	var world_after: Vector2 = game.player.global_position
	var markers_after: Dictionary = minimap.call("get_marker_positions")
	var expected_after: Vector2 = _expected_minimap_marker(world_after)
	var actual_before: Vector2 = markers_before.get("player", Vector2(-999, -999)) as Vector2
	var actual_after: Vector2 = markers_after.get("player", Vector2(-999, -999)) as Vector2
	var marker_err_before: float = actual_before.distance_to(expected_before)
	var marker_err_after: float = actual_after.distance_to(expected_after)
	var marker_delta: Vector2 = actual_after - actual_before
	var marker_ok: bool = (
		world_after.x - world_before.x > 30.0
		and bool(markers_after.get("player_visible", false))
		and marker_err_before <= 0.75 and marker_err_after <= 0.75
		and marker_delta.x > 2.0 and absf(marker_delta.y) <= 1.0
	)
	_record("MINIMAP-UPDATE", "H", "minimap player marker updates with real world movement",
		marker_ok, "D movement >30px; marker matches independent raw-B3 projection +/-0.75px; moves right",
		"world=%s->%s marker=%s->%s expected=%s->%s err_before=%.3f err_after=%.3f delta=%s" % [
			str(world_before), str(world_after), str(actual_before), str(actual_after),
			str(expected_before), str(expected_after), marker_err_before, marker_err_after, str(marker_delta)],
		{"markers_before": str(markers_before), "markers_after": str(markers_after)})
	await _hard_reset()


func reopen_e_bypassed(notice: String, closed: bool) -> bool:
	return notice == EXPECTED_PORTAL_NOTICE and closed


func _expected_minimap_marker(world_pos: Vector2) -> Vector2:
	var map_pos: Vector2 = Vector2(
		(world_pos.x / 1280.0) * 160.0,
		36.0 + (world_pos.y / 704.0) * 88.0
	)
	var offset: Vector2 = map_pos - Vector2(80.0, 80.0)
	if offset.length() > 66.0:
		offset = offset.normalized() * 66.0
	return Vector2(80.0, 80.0) + offset


# ---------------------------------------------------------------------------
# Honest pending items / limitations
# ---------------------------------------------------------------------------

func _test_pending_items() -> void:
	_pending("PENDING-GRAPHICAL-F8-PNG", "G", "F8 writes a real screenshot PNG from actual render",
		"Headless dummy renderer cannot prove real rendered PNG output; needs a graphical run with isolated user dir and cleanup of own artifact.")
	_pending("PENDING-GRAPHICAL-F11-FULLSCREEN", "G", "F11 fullscreen toggle works in real window",
		"Window-mode/fullscreen behavior is not reliably observable under the headless dummy DisplayServer.")
	_pending("PENDING-GRAPHICAL-PIXEL-VISUAL", "G/read_image", "rendered output, no black edges, text clipping, hover/press pixels",
		"Headless tests verify state/geometry and real GUI events; real rendered pixel/art review requires G-mode screenshots and independent read_image.")
	var launcher_abs: String = "C:/GameDev/ProjectRPG/PLAY_GAME.bat"
	if FileAccess.file_exists(launcher_abs):
		_pending("PENDING-PLAY_GAME-BAT-SMOKE", "B", "PLAY_GAME.bat launches real game",
			"Launcher exists now; headless suite does not launch a real GUI window. Run a separate B smoke once cleared for a graphical desktop launch.")
	else:
		_pending("PENDING-PLAY_GAME-BAT-SMOKE", "B", "PLAY_GAME.bat launches real game",
			"PLAY_GAME.bat is not present in project root at QA run time; lead said launcher may be created later.")
	_pending("PENDING-TYPE-STATIC-CHECK", "CLI", "typed GDScript check beyond runtime load",
		"Runtime boot compiles/loads all scene scripts, but a separate Godot --check-only/pass over all .gd files is recorded outside this headless runner.")
