## Touch/keyboard input -> engine hits. Two pads: left DON, right KA.
## Tap-down only, no gestures (zero-gesture principle).
class_name DrumInput
extends Node

signal hit(side: String)

var enabled := false


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch and event.pressed:
		_side_at(event.position)
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_side_at(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		# desktop testing: A / left arrow = don, L / right arrow = ka
		match event.keycode:
			KEY_A, KEY_LEFT:
				hit.emit("don")
			KEY_L, KEY_RIGHT:
				hit.emit("ka")


func _side_at(pos: Vector2) -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	hit.emit("don" if pos.x < vp_size.x * 0.5 else "ka")