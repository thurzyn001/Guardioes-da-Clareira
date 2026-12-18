class_name BeachShell
extends Node2D
## Collectible seashell resting on the beach sand. Can be picked up with R or click to receive the "shell" item.

signal collected(shell_node: BeachShell)

const SHELL_TEX := preload("res://assets/sprites/items/shell.png")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const WorldKeyPromptScript := preload("res://scripts/world_key_prompt.gd")

var net_id: String = ""
var is_collected: bool = false
var _sprite: Sprite2D
var _glint: Sprite2D
var _prompt_label: WorldKeyPrompt
var _player_near: bool = false
var _pulse_time: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("beach_shells")
	z_index = -5
	_build_visuals()


func _build_visuals() -> void:
	var shadow := Sprite2D.new()
	var sh_img := Image.create(10, 4, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.28, 0.20, 0.14, 0.24))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0.0, 2.0)
	shadow.z_index = -1
	add_child(shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = SHELL_TEX
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(0.76, 0.76)
	_sprite.rotation = randf_range(-0.35, 0.35)
	add_child(_sprite)

	_glint = Sprite2D.new()
	var g_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	g_img.fill(Color(1.0, 0.96, 0.80, 0.90))
	_glint.texture = ImageTexture.create_from_image(g_img)
	_glint.position = Vector2(3.0, -4.0)
	add_child(_glint)

	_prompt_label = WorldKeyPromptScript.new()
	_prompt_label.set_anchor_pos(Vector2(0.0, -16.0))
	add_child(_prompt_label)


func _process(delta: float) -> void:
	_pulse_time += delta
	if is_collected:
		return
	if _glint:
		_glint.modulate.a = 0.25 + 0.75 * maxf(0.0, sin(_pulse_time * 3.2))

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		_player_near = false
		_prompt_label.visible = false
		return

	var blocked: bool = (
		Inventory.is_inventory_open
		or get_tree().paused
		or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking())
		or player.get("is_reading_sign") == true
		or player.get("is_in_cutscene") == true
		or player.get("is_using_chest") == true
	)
	_player_near = not blocked and player.global_position.distance_to(global_position) <= 32.0
	_prompt_label.visible = _player_near


func _unhandled_input(event: InputEvent) -> void:
	if is_collected or not _player_near or Inventory.is_inventory_open or get_tree().paused or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()):
		return
	var triggered := false
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if get_global_mouse_position().distance_to(global_position) <= 13.0:
			triggered = true
	elif event.is_action_pressed("interact"):
		triggered = true
	if not triggered:
		return
	if MultiplayerManager and MultiplayerManager.is_in_game() and not net_id.is_empty():
		MultiplayerManager.request_collect_shell(net_id)
	else:
		collect()
	get_viewport().set_input_as_handled()


func apply_network_collect(emit_respawn: bool = false) -> void:
	if is_collected:
		return
	is_collected = true
	if _prompt_label:
		_prompt_label.visible = false
	if emit_respawn:
		collected.emit(self)
	if is_inside_tree() and _sprite:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_sprite, "position:y", -8.0, 0.16)
		tw.tween_property(_sprite, "modulate:a", 0.0, 0.16)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()


func collect() -> bool:
	if is_collected:
		return false
	is_collected = true
	if _prompt_label:
		_prompt_label.visible = false

	var rem := Inventory.add_item("shell", 1)
	if rem > 0 and get_parent():
		var pickup := PICKUP_SCENE.instantiate()
		pickup.global_position = global_position
		pickup.setup("shell", rem, Vector2.UP)
		get_parent().call_deferred("add_child", pickup)

	AudioManager.play_sfx("pickup", 0.12, -3.0)
	collected.emit(self)

	if is_inside_tree() and _sprite:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_sprite, "position:y", -8.0, 0.16)
		tw.tween_property(_sprite, "modulate:a", 0.0, 0.16)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()
	return true
