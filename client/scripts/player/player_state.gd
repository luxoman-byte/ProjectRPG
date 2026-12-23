class_name PlayerState
extends RefCounted
## Pure player data. Visual nodes read/copy this state; they do not own gameplay truth.
## Prototype 0.1 intentionally has no combat/resource-spending mechanics.

signal changed

var display_name: String = "Луна"
var title: String = "Хранительница звёзд"
var level: int = 25
var max_hp: int = 12480
var hp: int = 12480
var max_mp: int = 8650
var mp: int = 7640
var body_screen_height: int = 105
var movement_speed: float = 0.0
var is_running: bool = false
var facing_left: bool = false
var is_moving: bool = false


func set_body_screen_height(value: int) -> void:
	if body_screen_height == value:
		return
	body_screen_height = value
	changed.emit()


func set_movement(speed: float, running: bool, moving: bool) -> void:
	if is_equal_approx(movement_speed, speed) and is_running == running and is_moving == moving:
		return
	movement_speed = speed
	is_running = running
	is_moving = moving
	changed.emit()


func hp_ratio() -> float:
	return float(hp) / float(max_hp) if max_hp > 0 else 0.0


func mp_ratio() -> float:
	return float(mp) / float(max_mp) if max_mp > 0 else 0.0
