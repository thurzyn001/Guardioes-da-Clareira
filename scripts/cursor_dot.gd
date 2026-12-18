extends CanvasLayer
## Cute in-game dot cursor rendered on top of all UI layers during gameplay.

var _dot: Node2D
var _pulse_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 200
	_dot = _DotVisual.new()
	_dot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_dot)


func _exit_tree() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _is_ui_blocking() -> bool:
	var tree := get_tree()
	if tree == null:
		return true
	if Inventory.is_inventory_open or tree.paused or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()):
		return true
	var inv_ui := tree.get_first_node_in_group("inventory_ui")
	if inv_ui and inv_ui.has_method("is_cursor_ui_open") and bool(inv_ui.call("is_cursor_ui_open")):
		return true
	return false


func _input(event: InputEvent) -> void:
	if not _dot or not _dot.visible:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _is_ui_blocking():
			_play_click_pulse()


func _process(_delta: float) -> void:
	if _is_ui_blocking():
		_dot.visible = false
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	_dot.visible = true
	if Input.get_mouse_mode() != Input.MOUSE_MODE_HIDDEN:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	_dot.position = get_viewport().get_mouse_position()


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
