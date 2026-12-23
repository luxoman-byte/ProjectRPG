extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _mouse_move(pos: Vector2) -> void:
	var ev: InputEventMouseMotion = InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev)
	await _frames(2)


func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	root.push_input(ev)
	await _frames(2)


func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.physical_keycode = keycode
		ev.keycode = keycode
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _frames(2)


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	await _frames(2)
	var game: PrototypeGame = (load("res://main.tscn") as PackedScene).instantiate() as PrototypeGame
	root.add_child(game)
	current_scene = game
	await _frames(6)
	print("[PROBE] size=", root.get_visible_rect().size, " snapshot=", game.get_public_snapshot())
	var btn: Control = game.hud.get_node("HudLayout/ControlsRoot/Ability_arcane_star") as Control
	var c: Vector2 = btn.get_global_rect().get_center()
	print("[PROBE] ability rect=", btn.get_global_rect(), " center=", c, " state0=", game.hud.get_ability_button_states())
	await _mouse_move(c)
	print("[PROBE] hover state=", game.hud.get_ability_button_states())
	await _mouse_button(c, true)
	print("[PROBE] down state=", game.hud.get_ability_button_states())
	await _mouse_button(c, false)
	print("[PROBE] up state=", game.hud.get_ability_button_states(), " notice=", game.hud.get_last_notice())
	var chat: Control = game.hud.get_node("HudLayout/ChatPanel") as Control
	await _mouse_move(chat.get_global_rect().get_center())
	await _mouse_button(chat.get_global_rect().get_center(), true)
	await _mouse_button(chat.get_global_rect().get_center(), false)
	await _frames(3)
	print("[PROBE] after chat click auto=", game.player.is_auto_moving(), " pos=", game.player.global_position, " route=", game.navigation.get_debug_route())
	var target: Vector2 = Vector2(800.0, 406.0)
	var screen: Vector2 = game.camera.world_to_screen(target)
	print("[PROBE] ground screen=", screen, " target=", target, " hovered=", root.gui_get_hovered_control())
	await _mouse_move(screen)
	await _mouse_button(screen, true)
	await _mouse_button(screen, false)
	await _frames(4)
	print("[PROBE] after ground click target=", target, " auto=", game.player.is_auto_moving(), " route=", game.navigation.get_debug_route(), " notice=", game.hud.get_last_notice())
	await _key(KEY_F1)
	print("[PROBE] after F1 body=", game.player.state.body_screen_height, " toast=", game.hud.get_last_notice())
	Input.action_release(&"move_right")
	quit(0)
