class_name PortalController
extends Area2D
## Ancient Gate interaction zone in world space. The painted blue doorway stays
## part of the raw B3 backdrop; this Area2D only represents its approach trigger.

signal player_entered(player: Node2D)
signal player_exited(player: Node2D)

@export var fallback_center: Vector2 = Vector2(1010.0, 136.0)
@export var fallback_radius: float = 96.0

var portal_data: Dictionary = {}
var center_world: Vector2 = Vector2(1010.0, 136.0)
var interaction_radius_world: float = 96.0
var trigger_point_world: Vector2 = Vector2(978.0, 220.0)
var _player: Node2D = null
var _was_inside: bool = false
var _shape_node: CollisionShape2D = null
var _circle: CircleShape2D = null


func _ready() -> void:
	monitoring = true
	monitorable = true
	collision_layer = 0
	collision_mask = 1
	input_pickable = false
	if _shape_node == null:
		_ensure_shape()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


func setup(data: Dictionary, player_node: Node2D) -> void:
	portal_data = data
	var raw_center: Variant = portal_data.get("center_world", null)
	if raw_center is Array and (raw_center as Array).size() >= 2:
		center_world = Vector2(float((raw_center as Array)[0]), float((raw_center as Array)[1]))
	else:
		center_world = fallback_center
	interaction_radius_world = float(portal_data.get("interaction_radius_world", fallback_radius))
	var raw_trigger: Variant = portal_data.get("trigger_point_world", null)
	if raw_trigger is Array and (raw_trigger as Array).size() >= 2:
		trigger_point_world = Vector2(float((raw_trigger as Array)[0]), float((raw_trigger as Array)[1]))
	_player = player_node
	global_position = center_world
	_ensure_shape()
	_was_inside = is_player_in_range()


func _ensure_shape() -> void:
	_shape_node = get_node_or_null("InteractionShape") as CollisionShape2D
	if _shape_node == null:
		_shape_node = CollisionShape2D.new()
		_shape_node.name = "InteractionShape"
		add_child(_shape_node)
	if _shape_node.shape is CircleShape2D:
		_circle = _shape_node.shape as CircleShape2D
	else:
		_circle = CircleShape2D.new()
		_shape_node.shape = _circle
	_circle.radius = interaction_radius_world
	_shape_node.position = Vector2.ZERO
	_shape_node.disabled = false


func _on_body_entered(body: Node2D) -> void:
	if _player != null and body == _player:
		player_entered.emit(body)


func _on_body_exited(body: Node2D) -> void:
	if _player != null and body == _player:
		player_exited.emit(body)


func is_player_in_range() -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	return global_position.distance_to(_player.global_position) <= interaction_radius_world


func update_overlap_state() -> bool:
	## Returns true only on the frame the player newly enters the real range.
	var inside: bool = is_player_in_range()
	var entered: bool = inside and not _was_inside
	_was_inside = inside
	return entered


func get_interaction_distance() -> float:
	if _player == null or not is_instance_valid(_player):
		return INF
	return global_position.distance_to(_player.global_position)


func get_trigger_world() -> Vector2:
	return trigger_point_world


func get_radius_world() -> float:
	return interaction_radius_world


func get_debug_statistics() -> Dictionary:
	return {
		"center_world": center_world, "radius_world": interaction_radius_world,
		"trigger_point_world": trigger_point_world, "in_range": is_player_in_range(),
		"distance": get_interaction_distance(), "area_node": "Area2D",
	}
