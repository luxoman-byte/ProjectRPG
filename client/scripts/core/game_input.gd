extends Node
## Autoload: one InputMap definition for keyboard now and future touch/gamepad.
## Gameplay code reads actions only, never physical key codes.

const MOVE_ACTIONS: Dictionary = {
	&"move_up": [KEY_W, KEY_UP],
	&"move_down": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"run": [KEY_SHIFT],
	&"interact": [KEY_E],
	&"cancel": [KEY_ESCAPE],
	&"scale_90": [KEY_F1],
	&"scale_105": [KEY_F2],
	&"scale_120": [KEY_F3],
	&"toggle_hud": [KEY_F4],
	&"toggle_collision_debug": [KEY_F5],
	&"toggle_camera_info": [KEY_F6],
	&"cycle_camera_mode": [KEY_F7],
	&"screenshot": [KEY_F8],
	&"toggle_technical_animation": [KEY_F9],
	&"toggle_fullscreen": [KEY_F11],
	&"reset_position": [KEY_R],
}


func _enter_tree() -> void:
	for action: StringName in MOVE_ACTIONS.keys():
		_ensure_action(action)
		for keycode: int in MOVE_ACTIONS[action]:
			_add_physical_key(action, keycode)


func _ensure_action(action: StringName) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


func _add_physical_key(action: StringName, keycode: int) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode as Key
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)
