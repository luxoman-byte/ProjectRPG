class_name PrototypeHud
extends CanvasLayer
## Real CanvasLayer + Control HUD for ProjectRPG Playable Prototype 0.1.
## Presentation only: gameplay truth stays in PlayerState / player / camera nodes.
## GameRoot owns keyboard actions (F4/F6/Esc) and calls the public methods below.

signal joystick_vector_changed(value: Vector2)
signal modal_changed(blocked: bool)
signal hud_visibility_changed(is_visible: bool)
signal debug_visibility_changed(is_visible: bool)

const PlayerStateRes = preload("res://scripts/player/player_state.gd")
const StatusPanelScript = preload("res://scripts/ui/status_panel.gd")
const QuestCardScript = preload("res://scripts/ui/quest_card.gd")
const MinimapScript = preload("res://scripts/ui/minimap.gd")
const VirtualJoystickScript = preload("res://scripts/ui/virtual_joystick.gd")
const AbilityButtonScript = preload("res://scripts/ui/ability_button.gd")
const MainAttackButtonScript = preload("res://scripts/ui/main_attack_button.gd")
const ChatPanelScript = preload("res://scripts/ui/chat_panel.gd")
const InteractionPromptScript = preload("res://scripts/ui/interaction_prompt.gd")
const NoticeToastScript = preload("res://scripts/ui/notice_toast.gd")
const CameraDebugPanelScript = preload("res://scripts/ui/camera_debug_panel.gd")
const PortalDialogScript = preload("res://scripts/ui/portal_dialog.gd")

const ABILITY_IDS: Array = ["arcane_star", "healing", "shield", "lightning", "teleport"]
const ABILITY_TITLES: Array = ["Звёздный разряд", "Исцеление", "Щит", "Молния", "Телепорт"]
const ABILITY_ICON_PATHS: Array = [
	"res://prototype_assets/icons/arcane_star.png",
	"res://prototype_assets/icons/healing.png",
	"res://prototype_assets/icons/arcane_shield.png",
	"res://prototype_assets/icons/lightning.png",
	"res://prototype_assets/icons/teleportation.png",
]
## Top-left corners inside ControlsRoot (page center minus 40px hit-radius).
const ABILITY_OFFSETS: Array = [
	Vector2(2.0, 224.0),
	Vector2(18.0, 142.0),
	Vector2(66.0, 72.0),
	Vector2(142.0, 28.0),
	Vector2(224.0, 32.0),
]
const ATTACK_OFFSET: Vector2 = Vector2(144.0, 178.0)
const CONTINUE_NOTICE: String = "Следующая локация появится в последующей версии прототипа"
const PORTAL_OPEN_MESSAGE: String = "Древние врата откликаются."
const WELCOME_MESSAGE: String = "Добро пожаловать в GREEN PLAZA."
const HINT_MESSAGE: String = "Исследуйте площадь и найдите Древние врата."
const ATTACK_NOTICE: String = "«Атака»: пока не реализовано."
const INTERACTION_PROMPT_TEXT: String = "[E] Войти в портал"

var _state: PlayerStateRes = null
var _camera: Node = null
var _player_node: Node = null
var _layout: Dictionary = {}
var _world_size: Vector2 = Vector2(1280.0, 704.0)
var _portal_world_pos: Vector2 = Vector2.ZERO
var _has_portal_position: bool = false

var _has_external_player_position: bool = false
var _external_player_position: Vector2 = Vector2.ZERO
var _external_facing_left: bool = false
var _has_player_world_position: bool = false
var _last_player_world_pos: Vector2 = Vector2.ZERO
var _last_move_direction: Vector2 = Vector2.ZERO

var _hud_visible: bool = true
var _debug_visible: bool = false
var _interaction_prompt_requested: bool = false
var _interaction_state: String = ""
var _portal_dialog_open: bool = false
var _last_notice: String = ""
var _initial_messages_added: bool = false
var _debug_snapshot: Dictionary = {}
var _built: bool = false

var _hud_layout: Control
var _status_panel: StatusPanelScript
var _quest_card: QuestCardScript
var _minimap: MinimapScript
var _joystick: VirtualJoystickScript
var _chat_panel: ChatPanelScript
var _controls_root: Control
var _ability_buttons: Dictionary = {}
var _main_attack_button: MainAttackButtonScript
var _interaction_prompt: InteractionPromptScript
var _notice_toast: NoticeToastScript
var _debug_panel: CameraDebugPanelScript
var _portal_dialog: PortalDialogScript


func _init() -> void:
	layer = 10


func _enter_tree() -> void:
	layer = 10
	_ensure_built()


func _ready() -> void:
	layer = 10
	_ensure_built()
	_sync_from_state()
	_sync_world_visuals()
	_refresh_debug()


func _process(_delta: float) -> void:
	if not _built:
		_ensure_built()
	_sync_from_state()
	_sync_world_visuals()
	_refresh_debug()


# ---------------------------------------------------------------------------
# Public integration API
# ---------------------------------------------------------------------------

func setup(state: PlayerStateRes, camera: Node, layout: Dictionary) -> void:
	_ensure_built()
	_state = state
	_camera = camera
	set_layout(layout)
	_connect_state_signals()
	_has_external_player_position = false
	_has_player_world_position = false
	_last_move_direction = Vector2.ZERO
	_sync_from_state()
	_sync_world_visuals()
	_refresh_debug()


func set_state(state: PlayerStateRes) -> void:
	_ensure_built()
	if _state == state:
		return
	if _state != null and _state.changed.is_connected(_on_state_changed):
		_state.changed.disconnect(_on_state_changed)
	_state = state
	_connect_state_signals()
	_sync_from_state()
	_refresh_debug()


func set_camera(camera: Node) -> void:
	_ensure_built()
	_camera = camera
	_refresh_debug()


func set_player_node(player: Node) -> void:
	_ensure_built()
	_player_node = player
	_has_player_world_position = false


## Optional direct feed for the player's world-space foot position. GameRoot can
## use this if it does not rely on camera.get_state_snapshot().target_position.
func set_player_world_position(world_pos: Vector2, facing_left: bool = false) -> void:
	_ensure_built()
	_external_player_position = world_pos
	_external_facing_left = facing_left
	_has_external_player_position = true


func set_layout(layout: Dictionary) -> void:
	_ensure_built()
	_layout = layout.duplicate(true)
	_parse_layout(_layout)
	_minimap.set_layout(_layout)
	if _has_portal_position:
		_minimap.set_portal(_portal_world_pos, true)
	else:
		_minimap.set_portal(Vector2.ZERO, false)
	_refresh_debug()


func toggle_hud() -> void:
	_ensure_built()
	if _hud_visible:
		if _portal_dialog_open:
			close_portal_dialog()
		_release_joystick()
		_hud_visible = false
	else:
		_hud_visible = true
	_hud_layout.visible = _hud_visible
	_debug_panel.visible = _debug_visible and _hud_visible
	_update_interaction_prompt_visibility()
	_refresh_debug()
	hud_visibility_changed.emit(_hud_visible)
	debug_visibility_changed.emit(is_camera_debug_visible())


func is_hud_visible() -> bool:
	return _hud_visible


func toggle_camera_debug() -> void:
	_ensure_built()
	_debug_visible = not _debug_visible
	_debug_panel.visible = _debug_visible and _hud_visible
	_refresh_debug()
	debug_visibility_changed.emit(is_camera_debug_visible())


func is_camera_debug_visible() -> bool:
	if _built and _debug_panel != null:
		return _debug_panel.visible
	return _debug_visible and _hud_visible


func set_interaction_prompt(want_visible: bool) -> void:
	_ensure_built()
	_interaction_prompt_requested = want_visible
	_update_interaction_prompt_visibility()
	_refresh_debug()


func set_interaction_state(text: String) -> void:
	_ensure_built()
	_interaction_state = text
	_refresh_debug()


func open_portal_dialog() -> void:
	_ensure_built()
	if _portal_dialog_open:
		return
	if not _hud_visible:
		_hud_visible = true
		_hud_layout.visible = true
		_debug_panel.visible = _debug_visible and _hud_visible
		_update_interaction_prompt_visibility()
		hud_visibility_changed.emit(true)
	_release_joystick()
	_portal_dialog_open = true
	_notice_toast.hide_toast()
	_update_interaction_prompt_visibility()
	_set_background_button_focus(false)
	_portal_dialog.open_dialog()
	show_system_message(PORTAL_OPEN_MESSAGE)
	_refresh_debug()
	modal_changed.emit(true)


func close_portal_dialog() -> void:
	if not _portal_dialog_open:
		return
	_portal_dialog_open = false
	_portal_dialog.close_dialog()
	_set_background_button_focus(true)
	_update_interaction_prompt_visibility()
	_refresh_debug()
	modal_changed.emit(false)


func is_portal_dialog_open() -> bool:
	return _portal_dialog_open


func show_system_message(text: String) -> void:
	_ensure_built()
	_chat_panel.push_system_message(text)


func show_toast(text: String, duration: float = 2.5) -> void:
	_ensure_built()
	_show_notice_internal(text, duration)


func get_last_notice() -> String:
	return _last_notice


func get_chat_lines() -> Array:
	if not _built:
		return []
	return _chat_panel.get_messages()


func get_visible_chat_lines() -> Array:
	if not _built:
		return []
	return _chat_panel.get_visible_lines()


func get_ability_button_states() -> Dictionary:
	var states: Dictionary = {}
	if not _built:
		return states
	for id_value: Variant in ABILITY_IDS:
		var id: String = str(id_value)
		var button: AbilityButtonScript = _ability_buttons.get(id) as AbilityButtonScript
		if button != null:
			states[id] = button.get_visual_state()
	return states


func get_attack_button_state() -> String:
	if not _built or _main_attack_button == null:
		return "ready"
	return _main_attack_button.get_visual_state()


func get_joystick_vector() -> Vector2:
	if not _built or _joystick == null:
		return Vector2.ZERO
	return _joystick.get_value()


func get_interaction_prompt_text() -> String:
	if not _built or _interaction_prompt == null:
		return INTERACTION_PROMPT_TEXT
	return _interaction_prompt.get_prompt_text()


func get_debug_lines() -> Dictionary:
	if not _built or _debug_panel == null:
		return _debug_snapshot.duplicate()
	return _debug_panel.get_lines()


func get_portal_dialog_texts() -> Dictionary:
	if not _built or _portal_dialog == null:
		return {}
	var texts: Dictionary = _portal_dialog.get_button_texts()
	texts["title"] = _portal_dialog.get_title_text()
	texts["body"] = _portal_dialog.get_body_text()
	texts["inline_status"] = _portal_dialog.get_inline_status()
	return texts


func set_quest(title: String, objective: String) -> void:
	_ensure_built()
	_quest_card.set_quest(title, objective)


func simulate_ability_press(id: String) -> void:
	_ensure_built()
	var button: AbilityButtonScript = _ability_buttons.get(id) as AbilityButtonScript
	if button == null:
		push_warning("PrototypeHud: unknown ability id '%s'." % id)
		return
	button.simulate_press()


func simulate_attack_press() -> void:
	_ensure_built()
	_main_attack_button.simulate_press()


func simulate_continue_pressed() -> void:
	_ensure_built()
	if _portal_dialog_open:
		_portal_dialog.simulate_continue()


# ---------------------------------------------------------------------------
# UI construction and layout
# ---------------------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_hud_layout = get_node_or_null("HudLayout") as Control
	if _hud_layout == null:
		_hud_layout = Control.new()
		_hud_layout.name = "HudLayout"
		add_child(_hud_layout)
	_set_anchors_offsets(_hud_layout, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0)
	_hud_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layout.visible = _hud_visible

	_status_panel = StatusPanelScript.new()
	_set_anchors_offsets(_status_panel, 0.0, 0.0, 0.0, 0.0, 14.0, 18.0, 420.0, 126.0)
	_hud_layout.add_child(_status_panel)

	_quest_card = QuestCardScript.new()
	_set_anchors_offsets(_quest_card, 0.0, 0.0, 0.0, 0.0, 16.0, 146.0, 304.0, 282.0)
	_hud_layout.add_child(_quest_card)

	_minimap = MinimapScript.new()
	_set_anchors_offsets(_minimap, 1.0, 0.0, 1.0, 0.0, -180.0, 16.0, -20.0, 176.0)
	_hud_layout.add_child(_minimap)
	_minimap.set_layout(_layout)

	_joystick = VirtualJoystickScript.new()
	_set_anchors_offsets(_joystick, 0.0, 1.0, 0.0, 1.0, 18.0, -198.0, 198.0, -18.0)
	_hud_layout.add_child(_joystick)
	_joystick.vector_changed.connect(_on_joystick_vector_changed)

	_chat_panel = ChatPanelScript.new()
	_set_anchors_offsets(_chat_panel, 0.5, 1.0, 0.5, 1.0, -224.0, -140.0, 224.0, -16.0)
	_hud_layout.add_child(_chat_panel)

	_controls_root = Control.new()
	_controls_root.name = "ControlsRoot"
	_controls_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_anchors_offsets(_controls_root, 1.0, 1.0, 1.0, 1.0, -320.0, -362.0, -16.0, -16.0)
	_hud_layout.add_child(_controls_root)

	for i: int in ABILITY_IDS.size():
		var ability_button: AbilityButtonScript = AbilityButtonScript.new()
		ability_button.position = ABILITY_OFFSETS[i] as Vector2
		ability_button.size = Vector2(80.0, 80.0)
		var icon: Texture2D = load(ABILITY_ICON_PATHS[i] as String) as Texture2D
		if icon == null:
			push_warning("PrototypeHud: could not load ability icon %s" % str(ABILITY_ICON_PATHS[i]))
		ability_button.configure(str(ABILITY_IDS[i]), str(ABILITY_TITLES[i]), icon)
		ability_button.ability_pressed.connect(_on_ability_pressed)
		_controls_root.add_child(ability_button)
		_ability_buttons[str(ABILITY_IDS[i])] = ability_button

	_main_attack_button = MainAttackButtonScript.new()
	_main_attack_button.position = ATTACK_OFFSET
	_main_attack_button.size = Vector2(144.0, 170.0)
	_main_attack_button.attack_pressed.connect(_on_attack_pressed)
	_controls_root.add_child(_main_attack_button)

	_interaction_prompt = InteractionPromptScript.new()
	_set_anchors_offsets(_interaction_prompt, 0.5, 1.0, 0.5, 1.0, -170.0, -206.0, 170.0, -160.0)
	_hud_layout.add_child(_interaction_prompt)

	_notice_toast = NoticeToastScript.new()
	_hud_layout.add_child(_notice_toast)

	_debug_panel = CameraDebugPanelScript.new()
	_set_anchors_offsets(_debug_panel, 0.5, 0.0, 0.5, 0.0, -210.0, 12.0, 210.0, 212.0)
	_hud_layout.add_child(_debug_panel)
	_debug_panel.visible = _debug_visible and _hud_visible

	_portal_dialog = PortalDialogScript.new()
	_set_anchors_offsets(_portal_dialog, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0)
	_hud_layout.add_child(_portal_dialog)
	_portal_dialog.continue_pressed.connect(_on_portal_continue_pressed)
	_portal_dialog.close_requested.connect(_on_portal_close_requested)

	_built = true
	_update_interaction_prompt_visibility()
	_add_initial_messages()
	_refresh_debug()


func _set_anchors_offsets(
		control: Control,
		left_anchor: float,
		top_anchor: float,
		right_anchor: float,
		bottom_anchor: float,
		left: float,
		top: float,
		right: float,
		bottom: float
) -> void:
	control.anchor_left = left_anchor
	control.anchor_top = top_anchor
	control.anchor_right = right_anchor
	control.anchor_bottom = bottom_anchor
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


func _add_initial_messages() -> void:
	if _initial_messages_added:
		return
	_initial_messages_added = true
	_chat_panel.push_system_message(WELCOME_MESSAGE)
	_chat_panel.push_system_message(HINT_MESSAGE)


# ---------------------------------------------------------------------------
# State and world synchronization
# ---------------------------------------------------------------------------

func _connect_state_signals() -> void:
	if _state != null and not _state.changed.is_connected(_on_state_changed):
		_state.changed.connect(_on_state_changed)


func _on_state_changed() -> void:
	_sync_from_state()
	_refresh_debug()


func _sync_from_state() -> void:
	if _state == null or _status_panel == null:
		return
	_status_panel.set_identity(_state.display_name, _state.title, _state.level)
	_status_panel.set_vitals(_state.hp, _state.max_hp, _state.mp, _state.max_mp)


func _sync_world_visuals() -> void:
	if _minimap == null:
		return
	var resolved: Dictionary = _resolve_player_world_position()
	if bool(resolved.get("ok", false)):
		var pos: Vector2 = resolved["pos"] as Vector2
		if _has_player_world_position:
			var delta: Vector2 = pos - _last_player_world_pos
			if delta.length_squared() > 0.0025:
				_last_move_direction = delta.normalized()
		_last_player_world_pos = pos
		_has_player_world_position = true
		var facing: Vector2 = _last_move_direction
		if facing.length_squared() < 0.0001:
			if _has_external_player_position:
				facing = Vector2(-1.0 if _external_facing_left else 1.0, 0.0)
			elif _state != null:
				facing = Vector2(-1.0 if _state.facing_left else 1.0, 0.0)
			else:
				facing = Vector2(0.0, -1.0)
		_minimap.set_player(pos, facing, true)
	else:
		_has_player_world_position = false
		_minimap.set_player(Vector2.ZERO, Vector2.ZERO, false)


func _resolve_player_world_position() -> Dictionary:
	if _has_external_player_position:
		return {"ok": true, "pos": _external_player_position}
	if _player_node != null and is_instance_valid(_player_node):
		if _player_node is Node2D:
			return {"ok": true, "pos": (_player_node as Node2D).global_position}
		if _player_node.has_method("get_world_position"):
			var node_pos: Variant = _player_node.call("get_world_position")
			if node_pos is Vector2:
				return {"ok": true, "pos": node_pos as Vector2}
	if _state != null:
		for property_name: String in ["world_position", "player_world_position", "global_position", "position"]:
			var state_pos: Variant = _state.get(property_name)
			if state_pos is Vector2:
				return {"ok": true, "pos": state_pos as Vector2}
	if _camera != null and is_instance_valid(_camera):
		for method_name: String in ["get_player_world_position", "get_target_world_position", "get_target_position"]:
			if _camera.has_method(method_name):
				var camera_pos: Variant = _camera.call(method_name)
				if camera_pos is Vector2:
					return {"ok": true, "pos": camera_pos as Vector2}
		if _camera.has_method("get_state_snapshot"):
			var snapshot: Variant = _camera.call("get_state_snapshot")
			if snapshot is Dictionary:
				var target_pos: Variant = (snapshot as Dictionary).get("target_position")
				if target_pos is Vector2:
					return {"ok": true, "pos": target_pos as Vector2}
	return {"ok": false, "pos": Vector2.ZERO}


func _parse_layout(layout: Dictionary) -> void:
	var width: float = 1280.0
	var height: float = 704.0
	if layout.get("world") is Dictionary:
		var world: Dictionary = layout["world"] as Dictionary
		width = float(world.get("width", width))
		height = float(world.get("height", height))
	if width > 0.0 and height > 0.0:
		_world_size = Vector2(width, height)
	_has_portal_position = false
	_portal_world_pos = Vector2.ZERO
	var portal_value: Variant = null
	if layout.get("portal") is Dictionary:
		var portal: Dictionary = layout["portal"] as Dictionary
		if portal.has("center_world"):
			portal_value = portal["center_world"]
	if portal_value == null and layout.has("portal_center_world"):
		portal_value = layout["portal_center_world"]
	var parsed: Variant = _parse_vec2_value(portal_value)
	if parsed is Vector2:
		_portal_world_pos = parsed as Vector2
		_has_portal_position = true


func _parse_vec2_value(value: Variant) -> Variant:
	if value is Vector2:
		return value as Vector2
	if value is Vector2i:
		var vi: Vector2i = value as Vector2i
		return Vector2(float(vi.x), float(vi.y))
	if value is Array:
		var arr: Array = value as Array
		if arr.size() >= 2:
			var x_ok: bool = arr[0] is int or arr[0] is float
			var y_ok: bool = arr[1] is int or arr[1] is float
			if x_ok and y_ok:
				return Vector2(float(arr[0]), float(arr[1]))
	if value is Dictionary:
		var d: Dictionary = value as Dictionary
		if d.has("x") and d.has("y"):
			return Vector2(float(d["x"]), float(d["y"]))
	return null


# ---------------------------------------------------------------------------
# Input proxies, dialog behavior, notices
# ---------------------------------------------------------------------------

func _on_joystick_vector_changed(value: Vector2) -> void:
	joystick_vector_changed.emit(value)


func _release_joystick() -> void:
	if _joystick != null:
		_joystick.release()


func _update_interaction_prompt_visibility() -> void:
	if _interaction_prompt == null:
		return
	_interaction_prompt.visible = (
		_interaction_prompt_requested
		and _hud_visible
		and not _portal_dialog_open
	)


func _effective_interaction_state() -> String:
	if _portal_dialog_open:
		return "диалог открыт"
	if not _interaction_state.is_empty():
		return _interaction_state
	if _interaction_prompt_requested and _hud_visible:
		return "вход в портал доступен"
	return "вне зоны"


func _on_ability_pressed(id: String) -> void:
	var title: String = id
	var index: int = ABILITY_IDS.find(id)
	if index >= 0 and index < ABILITY_TITLES.size():
		title = str(ABILITY_TITLES[index])
	_show_notice_internal("«%s»: пока не реализовано." % title)


func _on_attack_pressed() -> void:
	_show_notice_internal(ATTACK_NOTICE)


func _show_notice_internal(text: String, duration: float = 2.5) -> void:
	_last_notice = text
	_notice_toast.show_toast(text, duration)


func _on_portal_continue_pressed() -> void:
	if not _portal_dialog_open:
		return
	_last_notice = CONTINUE_NOTICE
	_portal_dialog.set_inline_status(CONTINUE_NOTICE)
	show_system_message(CONTINUE_NOTICE)


func _on_portal_close_requested() -> void:
	close_portal_dialog()


func _set_background_button_focus(enabled: bool) -> void:
	var mode: Control.FocusMode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for id_value: Variant in ABILITY_IDS:
		var button: AbilityButtonScript = _ability_buttons.get(str(id_value)) as AbilityButtonScript
		if button != null:
			button.focus_mode = mode
	if _main_attack_button != null:
		_main_attack_button.focus_mode = mode


# ---------------------------------------------------------------------------
# F6 camera / player debug values
# ---------------------------------------------------------------------------

func _refresh_debug() -> void:
	if not _built or _debug_panel == null:
		return
	_debug_snapshot = _build_debug_snapshot()
	_debug_panel.set_snapshot(_debug_snapshot)


func _build_debug_snapshot() -> Dictionary:
	var pos_result: Dictionary = _resolve_player_world_position()
	var player_text: String = "—"
	if bool(pos_result.get("ok", false)):
		var player_pos: Vector2 = pos_result["pos"] as Vector2
		player_text = "x %.1f, y %.1f" % [player_pos.x, player_pos.y]
	return {
		"fps": str(int(Engine.get_frames_per_second())),
		"viewport": _format_viewport_debug(),
		"player": player_text,
		"feet": _format_feet_debug(),
		"body": _format_body_debug(),
		"camera": _format_camera_mode_debug(),
		"speed": _format_speed_debug(),
		"interaction": _effective_interaction_state(),
	}


func _format_viewport_debug() -> String:
	if not is_inside_tree():
		return "—"
	var vp: Viewport = get_viewport()
	if vp == null:
		return "—"
	var logical: Vector2 = vp.get_visible_rect().size
	if logical.x <= 0.0 or logical.y <= 0.0:
		return "—"
	var result: String = "%d×%d" % [roundi(logical.x), roundi(logical.y)]
	var window: Window = get_window()
	if window != null:
		var window_size: Vector2i = window.size
		if window_size.x > 0 and window_size.y > 0:
			if window_size.x != roundi(logical.x) or window_size.y != roundi(logical.y):
				result += " (окно %d×%d)" % [window_size.x, window_size.y]
	return result


func _format_feet_debug() -> String:
	if _camera == null or not is_instance_valid(_camera):
		return "—"
	if not _camera.has_method("get_feet_screen_position"):
		return "—"
	var value: Variant = _camera.call("get_feet_screen_position")
	if value is Vector2:
		var feet: Vector2 = value as Vector2
		return "%d, %d px" % [roundi(feet.x), roundi(feet.y)]
	return "—"


func _format_body_debug() -> String:
	if _state == null:
		return "—"
	return "%d px" % _state.body_screen_height


func _format_camera_mode_debug() -> String:
	if _camera == null or not is_instance_valid(_camera):
		return "—"
	if not _camera.has_method("get_mode_name"):
		return "—"
	var value: Variant = _camera.call("get_mode_name")
	if value == null:
		return "—"
	var text: String = str(value)
	return text if not text.is_empty() else "—"


func _format_speed_debug() -> String:
	if _state == null:
		return "—"
	var mode: String = "покой"
	if _state.is_running:
		mode = "бег"
	elif _state.is_moving:
		mode = "шаг"
	return "%.0f ед/с · %s" % [_state.movement_speed, mode]
