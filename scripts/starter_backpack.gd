class_name StarterBackpack
extends Node2D
## Interactable traveler's backpack placed beside the Last Watcher's letter containing the starter stone tools.

signal collected(backpack_id: String, granted_items: Array[String])

const BACKPACK_TEX := preload("res://assets/sprites/starter_backpack.png")

@export var backpack_id: String = "watcher_backpack"
@export var item_ids: Array[String] = ["stone_sword", "stone_pickaxe", "stone_axe"]

var is_collected: bool = false

var _companion_letter: Node2D = null
var _sprite: Sprite2D
var _shadow: Sprite2D
var _glint_dot: Sprite2D
var _prompt_label: Label
var _player_near: bool = false
var _pulse_time: float = 0.0


func setup(
	p_id: String = "watcher_backpack",
	p_items: Array = ["stone_sword", "stone_pickaxe", "stone_axe"],
	p_letter: Node2D = null
) -> void:
	backpack_id = p_id
	item_ids.clear()
	for it in p_items:
		item_ids.append(String(it))
	_companion_letter = p_letter


func _ready() -> void:
	add_to_group("starter_backpacks")
	add_to_group("lore_locator_targets")
	_build_visuals()


func _build_visuals() -> void:
	_shadow = Sprite2D.new()
	var sh_img := Image.create(12, 4, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.18, 0.12, 0.16, 0.30))
	_shadow.texture = ImageTexture.create_from_image(sh_img)
	_shadow.position = Vector2(0.0, 1.0)
	_shadow.z_index = -1
	add_child(_shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = BACKPACK_TEX
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(0.95, 0.95)
	_sprite.position = Vector2(0.0, -5.0)
	add_child(_sprite)

	_glint_dot = Sprite2D.new()
	var glint_img := Image.create(3, 3, false, Image.FORMAT_RGBA8)
	glint_img.fill(Color(1.0, 0.92, 0.56, 0.92))
	glint_img.set_pixel(0, 0, Color(0, 0, 0, 0))
	glint_img.set_pixel(2, 0, Color(0, 0, 0, 0))
	glint_img.set_pixel(0, 2, Color(0, 0, 0, 0))
	glint_img.set_pixel(2, 2, Color(0, 0, 0, 0))
	_glint_dot.texture = ImageTexture.create_from_image(glint_img)
	_glint_dot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glint_dot.position = Vector2(5.0, -10.0)
	_glint_dot.z_index = 2
	add_child(_glint_dot)

	_prompt_label = Label.new()
	_prompt_label.text = "[F / Clique] Pegar Mochila"
	_prompt_label.position = Vector2(-50.0, -24.0)
	_prompt_label.custom_minimum_size = Vector2(100.0, 12.0)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_prompt_label.add_theme_font_size_override("font_size", 7)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 1.0))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.14, 0.98))
	_prompt_label.add_theme_constant_override("outline_size", 2)
	_prompt_label.visible = false
	_prompt_label.z_index = 25
	add_child(_prompt_label)


func should_show_locator_arrow() -> bool:
	if is_collected:
		return false
	# While the paired letter right beside the backpack is still unread, let the letter carry the arrow
	# to avoid two overlapping arrows pointing to the same spot.
	if _companion_letter != null and is_instance_valid(_companion_letter) and not _companion_letter.is_queued_for_deletion():
		if _companion_letter.get("has_been_read") != true:
			return false
	return true


func _is_companion_letter_taking_interact() -> bool:
	if _companion_letter == null or not is_instance_valid(_companion_letter) or _companion_letter.is_queued_for_deletion():
		return false
	return _companion_letter.get("has_been_read") != true and _companion_letter.get("_player_near") == true


func _process(delta: float) -> void:
	_pulse_time += delta
	if is_collected:
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player or not is_instance_valid(player):
		_player_near = false
		_prompt_label.visible = false
	else:
		var dist := player.global_position.distance_to(global_position)
		var reading_letter: bool = player.get("is_reading_sign") == true or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true
		_player_near = dist <= 38.0 and not Inventory.is_inventory_open and not get_tree().paused and not reading_letter
		var mouse_hovering := false
		if _player_near and _sprite:
			mouse_hovering = get_global_mouse_position().distance_to(_sprite.global_position) <= 14.0
		var show_prompt := _player_near and (not _is_companion_letter_taking_interact() or mouse_hovering)
		_prompt_label.visible = show_prompt
		if show_prompt:
			_prompt_label.position.y = -24.0 + sin(_pulse_time * 4.5) * 1.2

	if _glint_dot:
		_glint_dot.visible = not is_collected
		_glint_dot.modulate.a = 0.55 + 0.45 * sin(_pulse_time * 4.0 + 1.2)


func _unhandled_input(event: InputEvent) -> void:
	if is_collected or Inventory.is_inventory_open or get_tree().paused or not _player_near:
		return

	var player := get_tree().get_first_node_in_group("player")
	if player and (player.get("is_reading_sign") == true or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true):
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var click_center := _sprite.global_position if _sprite else global_position
		if get_global_mouse_position().distance_to(click_center) <= 14.0:
			collect()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("interact") and not _is_companion_letter_taking_interact():
		collect()
		get_viewport().set_input_as_handled()


func collect() -> Array[String]:
	if is_collected:
		return []

	if not Inventory.has_backpack_equipped():
		Inventory.equip_backpack("watcher_backpack")

	var granted: Array[String] = []
	var remaining: Array[String] = []
	for item_id in item_ids:
		if Inventory.add_item(item_id, 1) == 0:
			granted.append(item_id)
		else:
			remaining.append(item_id)

	if not granted.is_empty():
		Inventory.selected_slot_changed.emit(Inventory.selected_hotbar_index)
		AudioManager.play_sfx("pickup", 0.06, -1.0)
		AudioManager.play_sfx("inv_open", 0.08, -4.0)
		_spawn_feedback_label(_format_granted_label(granted), Color(1.0, 0.94, 0.66, 1.0))

	if not remaining.is_empty():
		item_ids = remaining
		if granted.is_empty():
			AudioManager.play_sfx("clink_immune", 0.08, -10.0)
			_spawn_feedback_label("Inventário cheio!", Color(1.0, 0.72, 0.56, 1.0))
		return granted

	is_collected = true
	remove_from_group("starter_backpacks")
	remove_from_group("lore_locator_targets")
	if _prompt_label:
		_prompt_label.visible = false
	if _glint_dot:
		_glint_dot.visible = false

	collected.emit(backpack_id, granted)

	if is_inside_tree():
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "scale", Vector2(1.22, 0.78), 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2(0.25, 0.25), 0.14).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(self, "modulate:a", 0.0, 0.16).set_delay(0.06)
		tw.chain().tween_callback(queue_free)
	else:
		queue_free()

	return granted


func _format_granted_label(granted: Array[String]) -> String:
	if granted.has("stone_sword") and granted.has("stone_pickaxe") and granted.has("stone_axe"):
		return "+ Espada, Picareta e Machado!"
	var names: Array[String] = []
	for item_id in granted:
		var data := Inventory.get_item_data(item_id)
		names.append(data.display_name if data else item_id)
	return "+ " + ", ".join(names)


func _spawn_feedback_label(text: String, color: Color) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.position = global_position + Vector2(-72.0, -24.0)
	lbl.custom_minimum_size = Vector2(144.0, 12.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.z_index = 40
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	lbl.add_theme_font_size_override("font_size", 7)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.14, 0.96))
	lbl.add_theme_constant_override("outline_size", 2)
	parent.add_child(lbl)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 14.0, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.55).set_delay(0.85)
	tw.chain().tween_callback(lbl.queue_free)
