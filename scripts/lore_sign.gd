class_name LoreSign
extends Node2D
## Collectible/readable parchment letter left in the clearing (ground, wall, trees, rocks, or future props).

signal sign_read(sign_id: String)

const LetterCatalog := preload("res://scripts/lore_letter_catalog.gd")
const ReaderModalScript := preload("res://scripts/lore_reader_modal.gd")
const WorldKeyPromptScript := preload("res://scripts/world_key_prompt.gd")
const LETTER_TEX := preload("res://assets/sprites/lore_letter.png")

const POEM_TEXT := """\"Além deste muro de pedra e de musgo,
os altos pinheiros escondem o breu.
Mil olhos amarelos vigiam no escuro
o menor descuido de quem se perdeu.

As luzes no muro seguram o que espreita,
mantendo a clareira em paz e segurança.
Jamais entre aí sem levar uma luz —
quem vai no escuro não volta à bonança.\""""

@export var sign_id: String = "north_gate"
@export var header_text: String = "Carta do Portão:"
@export var lore_text: String = POEM_TEXT
@export var collect_on_read: bool = true

var has_been_read: bool = false
var anchor_kind: String = "ground"
var place_hint: String = "Encontrada caída no chão"

var _sprite: Sprite2D
var _shadow: Sprite2D
var _glint_dot: Sprite2D
var _prompt_label: WorldKeyPrompt
var _owned_reader: LoreReaderModal = null
var _is_open: bool = false
var _closing: bool = false
var _player_near: bool = false
var _pulse_time: float = 0.0
var _host_node: Node2D = null
var _visual_offset: Vector2 = Vector2(0.0, -3.0)
var _letter_rot: float = 0.0
var _letter_z: int = 0


func setup(p_id: String, p_header: String, p_text: String, p_place_hint: String = "") -> void:
	sign_id = p_id
	header_text = p_header
	lore_text = p_text
	if not p_place_hint.is_empty():
		place_hint = p_place_hint


func attach_to_anchor(anchor: Dictionary, rng: RandomNumberGenerator = null) -> void:
	_unbind_host()
	anchor_kind = String(anchor.get("kind", "ground"))
	var target_pos: Vector2 = anchor.get("world_pos", position)
	if is_inside_tree():
		global_position = target_pos
	else:
		position = target_pos
	_visual_offset = anchor.get("visual_offset", Vector2(0.0, -3.0))
	_letter_z = int(anchor.get("z_offset", 1 if anchor_kind != "ground" else 0))
	place_hint = LetterCatalog.get_place_hint(anchor_kind, String(anchor.get("place_hint", "")))

	var rot_range := 0.28 if anchor_kind == "ground" else (0.18 if anchor_kind == "rock" else 0.08)
	_letter_rot = rng.randf_range(-rot_range, rot_range) if rng else randf_range(-rot_range, rot_range)

	var host := anchor.get("host", null) as Node2D
	if host and is_instance_valid(host):
		_bind_host(host)
	_apply_anchor_visuals()


func detach_to_ground() -> void:
	_unbind_host()
	anchor_kind = "ground"
	place_hint = LetterCatalog.get_place_hint("ground")
	_visual_offset = Vector2(0.0, -3.0)
	if _place_lbl_noop():
		pass
	_letter_z = 0
	if _shadow:
		_shadow.visible = true
	if _glint_dot:
		_glint_dot.position = _visual_offset + Vector2(4.0, -5.0)
	if _sprite:
		_sprite.z_index = 0
		if is_inside_tree():
			var tw := create_tween().set_parallel(true)
			tw.tween_property(_sprite, "position", _visual_offset, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			tw.tween_property(_sprite, "rotation", randf_range(-0.26, 0.26), 0.32)
		else:
			_sprite.position = _visual_offset
	if _prompt_label:
		_prompt_label.set_anchor_pos(Vector2(0.0, _visual_offset.y - 14.0))


func _place_lbl_noop() -> bool:
	return false


func _bind_host(host: Node2D) -> void:
	_host_node = host
	if _host_node.has_signal("destroyed") and not _host_node.is_connected("destroyed", _on_host_lost):
		_host_node.connect("destroyed", _on_host_lost.unbind(1), CONNECT_ONE_SHOT)
	if not _host_node.tree_exiting.is_connected(_on_host_lost):
		_host_node.tree_exiting.connect(_on_host_lost, CONNECT_ONE_SHOT)


func _unbind_host() -> void:
	if _host_node and is_instance_valid(_host_node):
		if _host_node.has_signal("destroyed") and _host_node.is_connected("destroyed", _on_host_lost):
			_host_node.disconnect("destroyed", _on_host_lost)
		if _host_node.tree_exiting.is_connected(_on_host_lost):
			_host_node.tree_exiting.disconnect(_on_host_lost)
	_host_node = null


func _on_host_lost() -> void:
	if not is_instance_valid(self) or is_queued_for_deletion():
		return
	detach_to_ground()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("lore_signs")
	_build_sign_node()
	_apply_anchor_visuals()


func _exit_tree() -> void:
	_unbind_host()


func _build_sign_node() -> void:
	_shadow = Sprite2D.new()
	var sh_img := Image.create(10, 4, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.18, 0.12, 0.16, 0.28))
	_shadow.texture = ImageTexture.create_from_image(sh_img)
	_shadow.position = Vector2(0.0, 0.0)
	_shadow.z_index = -1
	add_child(_shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = LETTER_TEX
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(0.85, 0.85)
	_sprite.position = _visual_offset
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
	_glint_dot.position = _visual_offset + Vector2(4.0, -5.0)
	_glint_dot.z_index = 2
	add_child(_glint_dot)

	_prompt_label = WorldKeyPromptScript.new()
	_prompt_label.set_anchor_pos(Vector2(0.0, _visual_offset.y - 14.0))
	add_child(_prompt_label)


func _apply_anchor_visuals() -> void:
	if _sprite:
		_sprite.position = _visual_offset
		_sprite.rotation = _letter_rot
		_sprite.z_index = _letter_z
	if _shadow:
		_shadow.visible = (anchor_kind == "ground")
	if _glint_dot:
		_glint_dot.position = _visual_offset + Vector2(4.0, -5.0)
		_glint_dot.z_index = _letter_z + 1
	if _prompt_label:
		_prompt_label.set_anchor_pos(Vector2(0.0, _visual_offset.y - 14.0))


func _get_reader_modal() -> LoreReaderModal:
	var tree := get_tree()
	if tree:
		var shared := tree.get_first_node_in_group("lore_reader_modal") as LoreReaderModal
		if shared and is_instance_valid(shared):
			return shared
	if _owned_reader == null or not is_instance_valid(_owned_reader):
		_owned_reader = ReaderModalScript.new()
		add_child(_owned_reader)
	return _owned_reader


func _process(delta: float) -> void:
	_pulse_time += delta
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player or not is_instance_valid(player):
		_player_near = false
		_prompt_label.visible = false
	else:
		var dist := player.global_position.distance_to(global_position)
		var reading_other: bool = (player.get("is_reading_sign") == true and not _is_open) or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true
		var mp_blocked := MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()
		_player_near = dist <= 36.0 and not _is_open and not Inventory.is_inventory_open and not get_tree().paused and not mp_blocked and not reading_other
		_prompt_label.visible = _player_near

	if _glint_dot:
		_glint_dot.visible = not has_been_read and not _is_open
		if _glint_dot.visible:
			_glint_dot.modulate.a = 0.55 + 0.45 * sin(_pulse_time * 4.0)


func _unhandled_input(event: InputEvent) -> void:
	if _is_open or Inventory.is_inventory_open or get_tree().paused or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()):
		return
	if not _player_near:
		return

	var player := get_tree().get_first_node_in_group("player")
	if player and (player.get("is_reading_sign") == true or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true):
		return

	var clicked_sign := false
	if event is InputEventMouseButton and ev_is_left_click(event):
		var mouse_world := get_global_mouse_position()
		var click_center := _sprite.global_position if _sprite else global_position
		if mouse_world.distance_to(click_center) <= 20.0:
			clicked_sign = true

	if clicked_sign or event.is_action_pressed("interact"):
		open_poem()
		get_viewport().set_input_as_handled()


func ev_is_left_click(event: InputEventMouseButton) -> bool:
	return event.pressed and event.button_index == MOUSE_BUTTON_LEFT


func open_poem() -> void:
	if _is_open:
		return
	_is_open = true
	has_been_read = true
	if _sprite:
		_sprite.visible = false
	if _shadow:
		_shadow.visible = false
	if _glint_dot:
		_glint_dot.visible = false
	if _prompt_label:
		_prompt_label.visible = false

	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = true

	if collect_on_read:
		Inventory.add_important_letter(sign_id, header_text, lore_text, place_hint, anchor_kind)
		if MultiplayerManager and MultiplayerManager.is_in_game():
			MultiplayerManager.notify_letter_collected(sign_id, header_text, lore_text, place_hint, anchor_kind)

	sign_read.emit(sign_id)

	var reader := _get_reader_modal()
	reader.open_single({
		"id": "letter_" + sign_id,
		"item_id": "lore_letter",
		"category": "letter",
		"title": header_text.trim_suffix(":"),
		"subtitle": place_hint,
		"body": lore_text,
		"icon_path": "res://assets/sprites/lore_letter.png",
		"readable": true,
	}, false, close_poem)


func close_poem() -> void:
	if not _is_open or _closing:
		return
	_closing = true
	_is_open = false

	var reader := get_tree().get_first_node_in_group("lore_reader_modal") as LoreReaderModal
	if reader and is_instance_valid(reader) and reader.is_open():
		reader.close()
	elif _owned_reader and is_instance_valid(_owned_reader) and _owned_reader.is_open():
		_owned_reader.close()

	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = false

	_closing = false
	if collect_on_read:
		queue_free()
	else:
		if _sprite:
			_sprite.visible = true
		if _shadow:
			_shadow.visible = (anchor_kind == "ground")


func apply_network_collected() -> void:
	if _is_open:
		return
	has_been_read = true
	if _prompt_label:
		_prompt_label.visible = false
	if _glint_dot:
		_glint_dot.visible = false
	if collect_on_read:
		queue_free()
