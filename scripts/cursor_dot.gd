extends CanvasLayer
## Cute in-game dot cursor rendered on top of all UI layers during gameplay.

var _dot: Node2D
var _pulse_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 200
	_dot = _DotVisual.new()
	add_child(_dot)


func _exit_tree() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _process(_delta: float) -> void:
	var ui_blocking := Inventory.is_inventory_open or get_tree().paused
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("is_reading_sign") == true:
		ui_blocking = true
	var inv_ui := get_tree().get_first_node_in_group("inventory_ui")
	if inv_ui and inv_ui.has_method("is_cursor_ui_open") and bool(inv_ui.call("is_cursor_ui_open")):
		ui_blocking = true
	if ui_blocking:
		_dot.visible = false
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	_dot.visible = true
	if Input.get_mouse_mode() != Input.MOUSE_MODE_HIDDEN:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	_dot.position = get_viewport().get_mouse_position()

	if Input.is_action_just_pressed("interact"):
		_play_click_pulse()


func _play_click_pulse() -> void:
	if _pulse_tween:
		_pulse_tween.kill()
	_dot.scale = Vector2(1.45, 1.45)
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(_dot, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


class _DotVisual extends Node2D:
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 3.5, Color(0.27, 0.18, 0.24, 0.95))
		draw_circle(Vector2.ZERO, 2.2, Color(1.0, 0.98, 0.90, 1.0))
