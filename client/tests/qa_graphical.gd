extends SceneTree
## Real-renderer supplementary checks: native 1280x720 viewport, real F8 PNG,
## F11 window mode, and rendered pixels at camera limits. Runs sequentially,
## never touches the official screenshots folder, and deletes only its own F8 file.

const OUT_DIR: String = "C:/GameDev/ProjectRPG/generated/reports/prototype_0_1"
const REPORT_PATH: String = OUT_DIR + "/qa_graphical_report.json"
const START_SCREEN: Vector2 = Vector2(640.0, 414.0)
const EXPECTED_TITLE: String = "ProjectRPG - Playable Prototype 0.1"

var game: PrototypeGame
var results: Array[Dictionary] = []
var failed: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _frames(count: int) -> void:
	for _i: int in count:
		await process_frame


func _physics_frames(count: int) -> void:
	for _i: int in count:
		await physics_frame


func _key(code: Key, pressed: bool) -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frames(2)
	_key(code, false)
	await _frames(2)


func _record(id: String, ok: bool, expected: String, actual: String, details: Dictionary = {}) -> void:
	var status: String = "PASS" if ok else "FAIL"
	if not ok:
		failed += 1
	results.append({"id": id, "method": "G", "status": status, "expected": expected, "actual": actual, "details": details})
	print("[QA-G] %s %s | expected=%s | actual=%s" % [status, id, expected, actual])


func _list_files(dir_abs: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_abs)
	if dir == null:
		return out
	for name: String in dir.get_files():
		out.append(name)
	return out


func _run() -> void:
	await _frames(2)
	var initial_viewport: Vector2 = root.get_visible_rect().size
	var initial_window: Vector2i = root.size
	var initial_display: Vector2i = DisplayServer.window_get_size()
	var screen_size: Vector2i = DisplayServer.screen_get_size()
	print("[QA-G] initial viewport=%s root.size=%s display.window=%s screen=%s mode=%d" % [
		str(initial_viewport), str(initial_window), str(initial_display), str(screen_size), root.mode])
	var packed: PackedScene = load("res://main.tscn") as PackedScene
	game = packed.instantiate() as PrototypeGame
	root.add_child(game)
	current_scene = game
	await _frames(12)
	await _physics_frames(4)
	await RenderingServer.frame_post_draw

	var viewport_size: Vector2 = root.get_visible_rect().size
	var viewport_image: Image = root.get_texture().get_image()
	var image_ok: bool = viewport_image != null and not viewport_image.is_empty()
	var native_ok: bool = (
		viewport_size == Vector2(1280, 720)
		and (initial_window == Vector2i(1280, 720) or initial_display == Vector2i(1280, 720))
		and image_ok and viewport_image.get_width() == 1280 and viewport_image.get_height() == 720
	)
	_record("G-NATIVE-VIEWPORT", native_ok,
		"real graphical viewport 1280x720 and actual viewport texture 1280x720",
		"viewport=%s root.size=%s display.window=%s screen=%s image=%s" % [
			str(viewport_size), str(root.size), str(initial_display), str(screen_size),
			("%dx%d" % [viewport_image.get_width(), viewport_image.get_height()]) if image_ok else "null"],
		{"initial_viewport": [initial_viewport.x, initial_viewport.y], "screen": [screen_size.x, screen_size.y]})

	# F8: real screenshot, isolated by diffing the user screenshots directory.
	var screenshot_dir: String = ProjectSettings.globalize_path("user://screenshots")
	DirAccess.make_dir_recursive_absolute(screenshot_dir)
	var before_files: Array[String] = _list_files(screenshot_dir)
	await _tap(KEY_F8)
	var new_name: String = ""
	var elapsed_ms: int = 0
	var wait_started: int = Time.get_ticks_msec()
	while elapsed_ms < 2500:
		await _frames(2)
		elapsed_ms = Time.get_ticks_msec() - wait_started
		for name: String in _list_files(screenshot_dir):
			if name.begins_with("luna_") and name.to_lower().ends_with(".png") and not before_files.has(name):
				new_name = name
				break
		if not new_name.is_empty():
			break
	var f8_details: Dictionary = {"dir": screenshot_dir, "new_file": new_name, "before_count": before_files.size()}
	var f8_ok: bool = false
	if not new_name.is_empty():
		var new_abs: String = screenshot_dir.path_join(new_name)
		var shot: Image = Image.load_from_file(new_abs)
		f8_details["dimensions"] = [shot.get_width(), shot.get_height()] if shot != null and not shot.is_empty() else []
		f8_details["sha256"] = FileAccess.get_sha256(new_abs)
		var non_blank: bool = shot != null and not shot.is_empty() and _image_sample_range(shot) > 0.08
		f8_details["non_blank"] = non_blank
		f8_ok = (
			shot != null and not shot.is_empty() and shot.get_width() == 1280 and shot.get_height() == 720
			and non_blank and f8_details["sha256"] != ""
		)
		# Keep evidence copy under the allowed QA report prefix, then remove only our new file.
		var evidence_abs: String = OUT_DIR + "/qa_f8_real_capture.png"
		var copy_err: int = DirAccess.copy_absolute(new_abs, evidence_abs)
		f8_details["evidence_copy_error"] = copy_err
		var delete_err: int = DirAccess.remove_absolute(new_abs)
		f8_details["cleanup_delete_error"] = delete_err
		f8_details["cleanup_removed_own_file"] = delete_err == OK and not FileAccess.file_exists(new_abs)
		f8_ok = f8_ok and f8_details["cleanup_removed_own_file"]
	_record("G-F8-SCREENSHOT", f8_ok, "F8 produces new real PNG 1280x720 in user://screenshots; own file cleaned up",
		"found=%s elapsed_ms=%d details=%s" % [str(not new_name.is_empty()), elapsed_ms, str(f8_details)], f8_details)

	# F11: actual window mode toggles.
	var mode_before: int = root.mode
	await _tap(KEY_F11)
	await _frames(5)
	var mode_full: int = root.mode
	await _tap(KEY_F11)
	await _frames(5)
	var mode_after: int = root.mode
	if root.size != Vector2i(1280, 720):
		DisplayServer.window_set_size(Vector2i(1280, 720))
		await _frames(3)
	var f11_ok: bool = (
		mode_before != Window.MODE_FULLSCREEN
		and mode_full == Window.MODE_FULLSCREEN
		and mode_after != Window.MODE_FULLSCREEN
		and root.get_visible_rect().size == Vector2(1280, 720)
	)
	_record("G-F11-FULLSCREEN", f11_ok, "F11 toggles real window into fullscreen and back; logical viewport restored 1280x720",
		"mode %d -> %d -> %d; root.size=%s viewport=%s" % [
			mode_before, mode_full, mode_after, str(root.size), str(root.get_visible_rect().size)])

	# Real pixel check at camera-limit extremes with HUD hidden.
	await _tap(KEY_F4)
	await _frames(3)
	if game.hud.is_hud_visible():
		game.hud.toggle_hud()
		await _frames(2)
	var extremes: Dictionary = _extreme_walkable_points()
	var clear_color: Color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color", Color(0.035, 0.09, 0.12, 1.0)) as Color
	var edge_details: Dictionary = {}
	var edges_ok: bool = true
	for edge_name: String in ["LEFT", "RIGHT", "TOP", "BOTTOM"]:
		var pos: Vector2 = extremes[edge_name] as Vector2
		game.player.reset_to_position(pos)
		game.camera.snap_to_target()
		await _physics_frames(3)
		await _frames(3)
		await RenderingServer.frame_post_draw
		var frame: Image = root.get_texture().get_image()
		if frame == null or frame.is_empty():
			edges_ok = false
			edge_details[edge_name] = {"error": "no frame"}
			continue
		var w: int = frame.get_width()
		var h: int = frame.get_height()
		var border_clear: int = 0
		var border_count: int = 0
		var border_samples: Array[Color] = []
		for x: int in range(0, w, 4):
			for y: int in [0, h - 1]:
				var c: Color = frame.get_pixel(x, y)
				border_count += 1
				if _color_close(c, clear_color, 0.012):
					border_clear += 1
				if border_samples.size() < 8:
					border_samples.append(c)
		for y: int in range(0, h, 4):
			for x: int in [0, w - 1]:
				var c2: Color = frame.get_pixel(x, y)
				border_count += 1
				if _color_close(c2, clear_color, 0.012):
					border_clear += 1
		var range_value: float = _image_sample_range(frame)
		var edge_ok: bool = border_clear <= 2 and range_value > 0.08
		if not edge_ok:
			edges_ok = false
		edge_details[edge_name] = {
			"player_at": [pos.x, pos.y], "size": [w, h], "border_samples": border_count,
			"clear_color_matches": border_clear, "sample_range": snappedf(range_value, 0.001),
			"ok": edge_ok, "sample_colors": [str(border_samples[0]), str(border_samples[1])],
		}
		var diag_path: String = OUT_DIR + "/qa_limit_" + edge_name.to_lower() + ".png"
		frame.save_png(diag_path)
	_record("G-CAMERA-LIMIT-PIXELS", edges_ok,
		"HUD hidden; rendered edge pixels at all four limit extremes are non-blank and not clear color (<=2 near-clear samples); camera view covers world",
		"clear_color=%s details=%s" % [str(clear_color), str(edge_details)], {"edges": edge_details, "clear_color": str(clear_color)})
	await _tap(KEY_F4)
	await _frames(3)

	var summary: Dictionary = {
		"suite": "ProjectRPG Playable Prototype 0.1 / Wave3 graphical supplemental QA",
		"command": "Godot_v4.8-stable_win64_console.exe --path client --rendering-method gl_compatibility -s res://tests/qa_graphical.gd",
		"generated_at": Time.get_datetime_string_from_system(true),
		"godot": Engine.get_version_info(), "renderer": RenderingServer.get_video_adapter_name(),
		"initial_viewport": [initial_viewport.x, initial_viewport.y],
		"initial_root_size": [initial_window.x, initial_window.y], "screen": [screen_size.x, screen_size.y],
		"counts": {"total": results.size(), "fail": failed}, "tests": results,
	}
	var file: FileAccess = FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(summary, "  "))
		file.close()
	print("[QA-G] SUMMARY total=%d fail=%d report=%s" % [results.size(), failed, REPORT_PATH])
	_key(KEY_F11, false)
	quit(1 if failed > 0 else 0)


func _color_close(a: Color, b: Color, tolerance: float) -> bool:
	return (
		absf(a.r - b.r) <= tolerance and absf(a.g - b.g) <= tolerance
		and absf(a.b - b.b) <= tolerance and absf(a.a - b.a) <= tolerance
	)


func _image_sample_range(image: Image) -> float:
	var w: int = image.get_width()
	var h: int = image.get_height()
	var min_luma: float = INF
	var max_luma: float = -INF
	for y: int in range(0, h, 16):
		for x: int in range(0, w, 16):
			var c: Color = image.get_pixel(x, y)
			var luma: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			min_luma = minf(min_luma, luma)
			max_luma = maxf(max_luma, luma)
	return max_luma - min_luma


func _extreme_walkable_points() -> Dictionary:
	var stats: Dictionary = game.navigation.get_debug_statistics()
	var grid: Vector2i = stats["grid"] as Vector2i
	var points: Array[Vector2] = []
	for row: int in range(grid.y):
		for col: int in range(grid.x):
			var c: Vector2 = Vector2((float(col) + 0.5) * 8.0, (float(row) + 0.5) * 8.0)
			if game.navigation.is_world_position_walkable(c):
				points.append(c)
	var left: Vector2 = points[0]
	var right: Vector2 = points[0]
	var top: Vector2 = points[0]
	var bottom: Vector2 = points[0]
	for p: Vector2 in points:
		if p.x < left.x:
			left = p
		if p.x > right.x:
			right = p
		if p.y < top.y:
			top = p
		if p.y > bottom.y:
			bottom = p
	return {"LEFT": left, "RIGHT": right, "TOP": top, "BOTTOM": bottom}
