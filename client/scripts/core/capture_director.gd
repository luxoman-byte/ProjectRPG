extends Node
## Real-render capture coordinator. Loaded only with user arguments, absent in
## normal play. All gameplay screenshots come from the running Godot viewport.

const OFFICIAL_NAMES: Array[String] = [
	"01_START_105.png", "02_START_NO_HUD.png", "03_PLAYER_090.png", "04_PLAYER_120.png",
	"05_NEAR_WATER.png", "06_NEAR_PORTAL.png", "07_PORTAL_DIALOG.png",
	"08_COLLISION_DEBUG.png", "09_CAMERA_DEBUG.png", "10_MOVEMENT.png",
]
const SEQUENCE_FPS: float = 8.0
const SEQUENCE_SECONDS: float = 6.4

var game: PrototypeGame = null
var out_dir: String = ""
var _manifest: Array[Dictionary] = []
var _sequence_meta: Dictionary = {}


func run(p_game: PrototypeGame, p_out_dir: String) -> void:
	game = p_game
	out_dir = p_out_dir
	call_deferred("_execute_suite")


func run_resolution_shot(p_game: PrototypeGame, p_out_path: String) -> void:
	game = p_game
	out_dir = p_out_path.get_base_dir()
	call_deferred("_execute_resolution", p_out_path)


func run_benchmark(p_game: PrototypeGame, p_out_path: String) -> void:
	game = p_game
	call_deferred("_execute_benchmark", p_out_path)


func _execute_suite() -> void:
	await _settle(12)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _capture(OFFICIAL_NAMES[0])

	game.hud.toggle_hud()
	await _settle(4)
	await _capture(OFFICIAL_NAMES[1])
	game.hud.toggle_hud()
	await _settle(3)

	game.player.set_body_screen_height(90)
	await _settle(5)
	await _capture(OFFICIAL_NAMES[2])
	game.player.set_body_screen_height(120)
	await _settle(5)
	await _capture(OFFICIAL_NAMES[3])
	game.player.set_body_screen_height(105)
	await _settle(4)

	# This hand-authored point is next to the pond/water boundary and walkable.
	game.player.reset_to_position(Vector2(590.0, 470.0))
	game.camera.snap_to_target()
	await _settle(8)
	await _capture(OFFICIAL_NAMES[4])

	game.player.reset_to_position(game.portal.get_trigger_world())
	game.camera.snap_to_target()
	await _settle(8)
	await _capture(OFFICIAL_NAMES[5])
	game.hud.open_portal_dialog()
	await _settle(8)
	await _capture(OFFICIAL_NAMES[6])
	game.hud.simulate_continue_pressed()
	await _settle(5)
	await _capture("07B_PORTAL_CONTINUE_NOTICE.png")
	game.hud.close_portal_dialog()
	await _settle(4)

	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	game._set_collision_debug(true)
	var debug_route: PackedVector2Array = game.navigation.find_path(game.start_position, game.portal.get_trigger_world())
	game.navigation.set_debug_route(debug_route)
	await _settle(8)
	await _capture(OFFICIAL_NAMES[7])
	game.navigation.set_debug_route(PackedVector2Array())
	game._set_collision_debug(false)
	await _settle(3)

	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	if not game.hud.is_camera_debug_visible():
		game.hud.toggle_camera_debug()
	game.hud._chat_panel.clear_messages()
	game.hud.show_system_message("Система: проверка информации о камере.")
	await get_tree().create_timer(2.4).timeout
	await _settle(5)
	await _capture(OFFICIAL_NAMES[8])
	if game.hud.is_camera_debug_visible():
		game.hud.toggle_camera_debug()
	await _settle(4)

	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	game.hud._chat_panel.clear_messages()
	game.hud.show_system_message("Система: проверка бега — Shift + →.")
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	await get_tree().create_timer(0.55).timeout
	await _capture(OFFICIAL_NAMES[9])
	Input.action_release(&"run")
	Input.action_release(&"move_right")
	await _settle(5)
	await _record_sequence()

	var file: FileAccess = FileAccess.open(out_dir.path_join("capture_manifest.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"images": _manifest, "movement_sequence": _sequence_meta}, "  "))
		file.close()
	print("[Capture] SUITE_COMPLETE images=%d sequence_frames=%s" % [_manifest.size(), str(_sequence_meta.get("total_frames", 0))])
	get_tree().quit(0)


func _execute_resolution(out_path: String) -> void:
	await _settle(20)
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var result: Dictionary = await _capture(out_path.get_file(), out_path)
	get_tree().quit(0)


func _execute_benchmark(out_path: String) -> void:
	await _settle(30)
	await get_tree().create_timer(1.0).timeout
	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	await _settle(8)
	var idle: Dictionary = await _sample_frame_times(4.0)
	game._handle_ground_click(game.portal.get_trigger_world())
	var walking: Dictionary = await _sample_frame_times(3.0)
	game.player.set_auto_path(PackedVector2Array())
	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	var data: Dictionary = {
		"renderer": RenderingServer.get_video_adapter_name(), "api": RenderingServer.get_video_adapter_api_version(),
		"godot": Engine.get_version_info().get("string", "unknown"),
		"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"viewport_logical": [game.get_viewport().get_visible_rect().size.x, game.get_viewport().get_visible_rect().size.y],
		"vsync_window": DisplayServer.window_get_vsync_mode(),
		"idle_4s_real_render": idle, "auto_walk_to_gate_3s": walking,
		"engine_fps_at_end": Engine.get_frames_per_second(),
		"notes": "Measured on real GL Compatibility window, no screenshot capture during sampling. Frame intervals include the full running game with HUD.",
	}
	var file: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "  "))
		file.close()
	print("[Benchmark] idle_avg_fps=%s moving_avg_fps=%s p95_idle_ms=%s p95_move_ms=%s" % [
		str(idle.get("average_fps")), str(walking.get("average_fps")), str(idle.get("p95_ms")), str(walking.get("p95_ms"))])
	get_tree().quit(0)


func _sample_frame_times(duration_s: float) -> Dictionary:
	var deltas_ms: Array[float] = []
	var start_us: int = Time.get_ticks_usec()
	var last_us: int = start_us
	while float(Time.get_ticks_usec() - start_us) / 1000000.0 < duration_s:
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		deltas_ms.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
	var total_ms: float = float(Time.get_ticks_usec() - start_us) / 1000.0
	deltas_ms.sort()
	var count: int = deltas_ms.size()
	var sum_ms: float = 0.0
	for value: float in deltas_ms:
		sum_ms += value
	var average_ms: float = sum_ms / float(maxi(count, 1))
	return {
		"frames": count, "elapsed_ms": snappedf(total_ms, 0.01),
		"average_fps": snappedf(1000.0 / average_ms, 0.01) if average_ms > 0.0 else 0.0,
		"mean_ms": snappedf(average_ms, 0.001), "min_frame_ms": snappedf(deltas_ms[0], 0.001) if count > 0 else 0.0,
		"p50_ms": snappedf(deltas_ms[int(count * 0.50)], 0.001) if count > 0 else 0.0,
		"p95_ms": snappedf(deltas_ms[mini(int(count * 0.95), count - 1)], 0.001) if count > 0 else 0.0,
		"p99_ms": snappedf(deltas_ms[mini(int(count * 0.99), count - 1)], 0.001) if count > 0 else 0.0,
		"max_ms": snappedf(deltas_ms[count - 1], 0.001) if count > 0 else 0.0,
		"average_engine_fps": snappedf(Engine.get_frames_per_second(), 0.01),
	}


func _settle(frames: int) -> void:
	for i: int in range(frames):
		await get_tree().process_frame


func _capture(file_name: String, absolute_override: String = "") -> Dictionary:
	await RenderingServer.frame_post_draw
	var image: Image = game.get_viewport().get_texture().get_image()
	var absolute_path: String = absolute_override if not absolute_override.is_empty() else out_dir.path_join(file_name)
	var error_code: Error = image.save_png(absolute_path)
	var entry: Dictionary = {
		"file": absolute_path.replace("\\", "/"), "width": image.get_width(), "height": image.get_height(),
		"format": "PNG", "save_error": error_code,
	}
	_manifest.append(entry)
	print("[Capture] %s size=%dx%d err=%d" % [file_name, image.get_width(), image.get_height(), error_code])
	return entry


func _record_sequence() -> void:
	if game.hud.is_portal_dialog_open():
		game.hud.close_portal_dialog()
	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	game.hud.show_system_message("Система: демонстрация маршрута Луны по площади.")
	await _settle(8)
	var seq_dir: String = out_dir.path_join("movement_sequence")
	DirAccess.make_dir_recursive_absolute(seq_dir)
	var frames: Array[Dictionary] = []
	var positions: Array = []
	var speeds: Array = []
	var legs: Array[String] = []
	var leg: int = 0
	game._handle_ground_click(game.portal.get_trigger_world())
	await _settle(3)
	var started_ms: int = Time.get_ticks_msec()
	var next_capture_s: float = 0.0
	var frame_index: int = 0
	var last_recorded_position: Vector2 = game.player.global_position
	while true:
		var elapsed_s: float = float(Time.get_ticks_msec() - started_ms) / 1000.0
		if elapsed_s >= SEQUENCE_SECONDS:
			break
		await get_tree().process_frame
		last_recorded_position = game.player.global_position
		elapsed_s = float(Time.get_ticks_msec() - started_ms) / 1000.0
		if not game.player.is_auto_moving() and leg == 0:
			leg = 1
			await _settle(1)
			game._handle_ground_click(game.start_position)
			continue
		if not game.player.is_auto_moving() and leg == 1:
			leg = 2
			await _settle(1)
			game._handle_ground_click(Vector2(800.0, 406.0))
			continue
		if elapsed_s >= next_capture_s:
			await RenderingServer.frame_post_draw
			var image: Image = game.get_viewport().get_texture().get_image().duplicate()
			image.convert(Image.FORMAT_RGB8)
			var fname: String = "frame_%03d.jpg" % frame_index
			var err: int = image.save_jpg(seq_dir.path_join(fname), 0.90)
			frames.append({"file": "movement_sequence/" + fname, "index": frame_index, "elapsed_s": elapsed_s, "save_error": err})
			positions.append([snappedf(game.player.global_position.x, 0.1), snappedf(game.player.global_position.y, 0.1)])
			speeds.append(snappedf(game.player.get_current_speed(), 0.1))
			var leg_name: String = "to_portal"
			if leg == 1:
				leg_name = "return_to_start"
			elif leg == 2:
				leg_name = "to_central_plaza"
			legs.append(leg_name)
			frame_index += 1
			next_capture_s += 1.0 / SEQUENCE_FPS
	game.player.set_auto_path(PackedVector2Array())
	game.player.reset_to_position(game.start_position)
	game.camera.snap_to_target()
	await _settle(3)
	_sequence_meta = {
		"fps": SEQUENCE_FPS, "duration_s": SEQUENCE_SECONDS, "total_frames": frame_index,
		"format": "JPEG quality90 from actual 1280x720 Godot viewport captures",
		"samples": frames, "sample_positions": positions, "sample_speeds": speeds, "sample_legs": legs,
		"route": "real click-to-move A* start→Ancient Gate trigger→near start→open central plaza point (800,406); automatic walking; no teleport during recording",
		"last_recorded_position_before_stop": [last_recorded_position.x, last_recorded_position.y],
		"reset_position_for_next_capture": [game.player.global_position.x, game.player.global_position.y],
	}
