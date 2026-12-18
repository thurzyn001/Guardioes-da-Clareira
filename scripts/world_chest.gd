class_name WorldChest
extends StaticBody2D
## Placeable wooden chest with 12 storage slots, interactive UI, and full item drop when broken with an axe.

signal chest_changed
signal broken(chest: WorldChest)

const CHEST_SLOTS := 12
const CLOSED_TEX := preload("res://assets/sprites/items/chest.png")
const OPEN_TEX := preload("res://assets/sprites/world_chest_open.png")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const PlacementGridScript := preload("res://scripts/placement_grid.gd")
const WorldKeyPromptScript := preload("res://scripts/world_key_prompt.gd")
const SlotOpsScript := preload("res://scripts/slot_ops.gd")

var net_id: String = ""
var slots: Array[Dictionary] = []
var max_hp: int = 3
var _hp: int = 3
var _is_breaking: bool = false
var _is_open: bool = false
var _applying_network_slots: bool = false
var _player_near: bool = false
var _pulse_time: float = 0.0

var _sprite: Sprite2D
var _hp_bar_bg: ColorRect
var _hp_bar_fill: ColorRect
var _prompt_label: WorldKeyPrompt
var _hit_tween: Tween
var _base_sprite_pos := Vector2(0.0, -5.0)


func _init() -> void:
	slots.resize(CHEST_SLOTS)
	for i in range(CHEST_SLOTS):
		slots[i] = {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_hp = max_hp
	collision_layer = 16 # Buildings
	collision_mask = 0
	add_to_group("world_chests")
	_build_visuals()


func _build_visuals() -> void:
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 7.0
	shape_node.shape = circle
	shape_node.position = Vector2(0.0, 0.0)
	add_child(shape_node)

	var shadow := Sprite2D.new()
	var sh_img := Image.create(14, 5, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.18, 0.12, 0.16, 0.30))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0.0, 2.0)
	shadow.z_index = -1
	add_child(shadow)

	_sprite = Sprite2D.new()
	_sprite.texture = CLOSED_TEX
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.position = _base_sprite_pos
	add_child(_sprite)

	_hp_bar_bg = ColorRect.new()
	_hp_bar_bg.color = Color(0.16, 0.10, 0.14, 0.90)
	_hp_bar_bg.position = Vector2(-7.0, -16.0)
	_hp_bar_bg.size = Vector2(14.0, 3.0)
	_hp_bar_bg.visible = false
	_hp_bar_bg.z_index = 10
	add_child(_hp_bar_bg)

	_hp_bar_fill = ColorRect.new()
	_hp_bar_fill.color = Color(0.96, 0.72, 0.34, 1.0)
	_hp_bar_fill.position = Vector2(1.0, 1.0)
	_hp_bar_fill.size = Vector2(12.0, 1.0)
	_hp_bar_bg.add_child(_hp_bar_fill)

	_prompt_label = WorldKeyPromptScript.new()
	_prompt_label.set_anchor_pos(Vector2(0.0, -19.0))
	add_child(_prompt_label)


func _process(delta: float) -> void:
	_pulse_time += delta
	if _is_breaking:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		_player_near = false
		_prompt_label.visible = false
		return
	var blocked: bool = (
		_is_open
		or Inventory.is_inventory_open
		or get_tree().paused
		or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking())
		or player.get("is_reading_sign") == true
		or player.get("is_in_cutscene") == true
		or player.get("is_using_chest") == true
	)
	_player_near = not blocked and player.global_position.distance_to(global_position) <= 38.0
	_prompt_label.visible = _player_near


func _unhandled_input(event: InputEvent) -> void:
	if _is_breaking or _is_open or not _player_near or Inventory.is_inventory_open or get_tree().paused or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()):
		return
	var player := get_tree().get_first_node_in_group("player")
	if player and (player.get("is_reading_sign") == true or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true):
		return

	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		var click_center := _sprite.global_position if _sprite else global_position
		if get_global_mouse_position().distance_to(click_center) <= 16.0:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				open_chest()
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				var equipped := Inventory.get_equipped_item()
				var holding_axe := equipped != null and equipped.is_tool and equipped.tool_kind == "axe"
				if not holding_axe:
					open_chest()
					get_viewport().set_input_as_handled()
					return

	if event is InputEventKey and event.is_action_pressed("interact"):
		open_chest()
		get_viewport().set_input_as_handled()


func set_lid_open(open_state: bool) -> void:
	_is_open = open_state
	if _sprite:
		_sprite.texture = OPEN_TEX if open_state else CLOSED_TEX
	if _prompt_label and open_state:
		_prompt_label.visible = false


func open_chest() -> void:
	if _is_breaking:
		return
	if MultiplayerManager and MultiplayerManager.is_in_game() and not net_id.is_empty():
		MultiplayerManager.request_open_chest(net_id)
		return
	if _is_open:
		return
	var tree := get_tree()
	if tree == null:
		return
	var modal := tree.get_first_node_in_group("chest_modal")
	if modal and modal.has_method("open_for_chest"):
		modal.call("open_for_chest", self)


func _emit_chest_changed_and_sync() -> void:
	chest_changed.emit()
	if not _applying_network_slots and MultiplayerManager and MultiplayerManager.is_in_game() and not net_id.is_empty():
		MultiplayerManager.sync_chest_slots(net_id, slots)


func apply_network_slots(raw_slots: Array) -> void:
	_applying_network_slots = true
	SlotOpsScript.import_slots(slots, CHEST_SLOTS, raw_slots, func(id: String) -> bool: return Inventory.get_item_data(id) != null)
	_applying_network_slots = false
	chest_changed.emit()


func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= CHEST_SLOTS:
		return {}
	return slots[index]


func add_item(item_id: String, amount: int = 1) -> int:
	var remaining: int = SlotOpsScript.add_to_slots(slots, CHEST_SLOTS, item_id, amount, Inventory.get_item_data)
	if remaining != amount:
		_emit_chest_changed_and_sync()
	return remaining


func move_or_swap_internal(from_idx: int, to_idx: int) -> void:
	if SlotOpsScript.move_or_merge_between(slots, from_idx, slots, to_idx, Inventory.get_item_data):
		_emit_chest_changed_and_sync()


func transfer_from_inventory(inv_idx: int, chest_idx: int) -> void:
	if inv_idx < 0 or inv_idx >= Inventory.get_active_slot_count() or chest_idx < 0 or chest_idx >= CHEST_SLOTS:
		return
	if not SlotOpsScript.move_or_merge_between(Inventory.slots, inv_idx, slots, chest_idx, Inventory.get_item_data):
		return
	_emit_chest_changed_and_sync()
	Inventory.inventory_changed.emit()
	if inv_idx == Inventory.selected_hotbar_index:
		Inventory.selected_slot_changed.emit(Inventory.selected_hotbar_index)


func transfer_to_inventory(chest_idx: int, inv_idx: int) -> void:
	if chest_idx < 0 or chest_idx >= CHEST_SLOTS or inv_idx < 0 or inv_idx >= Inventory.get_active_slot_count():
		return
	if not SlotOpsScript.move_or_merge_between(slots, chest_idx, Inventory.slots, inv_idx, Inventory.get_item_data):
		return
	_emit_chest_changed_and_sync()
	Inventory.inventory_changed.emit()
	if inv_idx == Inventory.selected_hotbar_index:
		Inventory.selected_slot_changed.emit(Inventory.selected_hotbar_index)


func quick_transfer_from_inventory(inv_idx: int) -> bool:
	if inv_idx < 0 or inv_idx >= Inventory.get_active_slot_count():
		return false
	var inv_slot := Inventory.slots[inv_idx]
	if inv_slot.is_empty():
		return false
	var item_id := String(inv_slot.get("item_id", ""))
	var count := int(inv_slot.get("count", 0))
	var rem := add_item(item_id, count)
	if rem == count:
		return false
	if rem <= 0:
		Inventory.slots[inv_idx] = {}
	else:
		Inventory.slots[inv_idx]["count"] = rem
	Inventory.inventory_changed.emit()
	if inv_idx == Inventory.selected_hotbar_index:
		Inventory.selected_slot_changed.emit(Inventory.selected_hotbar_index)
	return true


func quick_transfer_to_inventory(chest_idx: int) -> bool:
	if chest_idx < 0 or chest_idx >= CHEST_SLOTS:
		return false
	var ch_slot := slots[chest_idx]
	if ch_slot.is_empty():
		return false
	var item_id := String(ch_slot.get("item_id", ""))
	var count := int(ch_slot.get("count", 0))
	var rem := Inventory.add_item(item_id, count)
	if rem == count:
		return false
	if rem <= 0:
		slots[chest_idx] = {}
	else:
		slots[chest_idx]["count"] = rem
	_emit_chest_changed_and_sync()
	return true


func take_hit(tool_item: ItemData, hit_origin: Vector2) -> void:
	if _is_breaking:
		return
	if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty() and MultiplayerManager.is_chest_locked(net_id):
		AudioManager.play_sfx("clink_immune", 0.08, -4.0)
		_play_hit_nudge(hit_origin, 1.0)
		MultiplayerManager.notify_host_entity_hit(net_id, _hp, hit_origin, true, false)
		return
	var is_axe := tool_item != null and tool_item.is_tool and tool_item.tool_kind == "axe"
	if not is_axe:
		AudioManager.play_sfx("clink_immune", 0.08, -4.0)
		_play_hit_nudge(hit_origin, 1.2)
		if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty():
			MultiplayerManager.notify_host_entity_hit(net_id, _hp, hit_origin, true, false)
		return

	_hp = maxi(0, _hp - 1)
	if _hp_bar_bg and _hp_bar_fill:
		_hp_bar_bg.visible = _hp > 0 and _hp < max_hp
		_hp_bar_fill.size.x = floorf(12.0 * float(_hp) / float(maxi(1, max_hp)))
	_play_hit_nudge(hit_origin, 2.4)

	if _hp <= 0:
		AudioManager.play_sfx("tree_break", 0.06, -1.0)
		_break_chest()
		if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty():
			MultiplayerManager.notify_host_entity_hit(net_id, 0, hit_origin, false, true)
	else:
		AudioManager.play_sfx("axe_wood", 0.08, -2.0)
		if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty():
			MultiplayerManager.notify_host_entity_hit(net_id, _hp, hit_origin, false, false)


func apply_network_hit(new_hp: int, hit_origin: Vector2, was_immune: bool) -> void:
	if _is_breaking:
		return
	if was_immune:
		AudioManager.play_sfx("clink_immune", 0.08, -4.0)
		_play_hit_nudge(hit_origin, 1.2)
		return
	_hp = clampi(new_hp, 0, max_hp)
	if _hp_bar_bg and _hp_bar_fill:
		_hp_bar_bg.visible = _hp > 0 and _hp < max_hp
		_hp_bar_fill.size.x = floorf(12.0 * float(_hp) / float(maxi(1, max_hp)))
	_play_hit_nudge(hit_origin, 2.4)
	AudioManager.play_sfx("axe_wood", 0.08, -2.0)


func apply_network_break() -> void:
	if _is_breaking:
		return
	_is_breaking = true
	if _hp_bar_bg:
		_hp_bar_bg.visible = false
	if _prompt_label:
		_prompt_label.visible = false
	var tree := get_tree()
	if tree:
		var modal := tree.get_first_node_in_group("chest_modal")
		if modal and modal.has_method("close_if_chest"):
			modal.call("close_if_chest", self)
	for child in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", true)
	AudioManager.play_sfx("tree_break", 0.06, -1.0)
	broken.emit(self)
	if is_inside_tree() and _sprite:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_sprite, "scale", Vector2(1.2, 0.25), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(_sprite, "modulate:a", 0.0, 0.15)
		tw.finished.connect(queue_free)
	else:
		queue_free()


func _play_hit_nudge(hit_origin: Vector2, strength: float) -> void:
	if _sprite == null:
		return
	var push := (global_position - hit_origin).normalized()
	if push == Vector2.ZERO:
		push = Vector2.RIGHT
	if _hit_tween:
		_hit_tween.kill()
	_sprite.modulate = Color(1.45, 1.45, 1.45, 1.0)
	_sprite.position = _base_sprite_pos + push * strength
	_hit_tween = create_tween().set_parallel(true)
	_hit_tween.tween_property(_sprite, "modulate", Color.WHITE, 0.14)
	_hit_tween.tween_property(_sprite, "position", _base_sprite_pos, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _break_chest() -> void:
	_is_breaking = true
	if _hp_bar_bg:
		_hp_bar_bg.visible = false
	if _prompt_label:
		_prompt_label.visible = false

	var tree := get_tree()
	if _is_open and tree:
		var modal := tree.get_first_node_in_group("chest_modal")
		if modal and modal.has_method("close_if_chest"):
			modal.call("close_if_chest", self)

	for child in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", true)

	# Drop the chest itself plus every stored item inside!
	var drops: Array[Dictionary] = [{"item_id": "chest", "count": 1}]
	for i in range(CHEST_SLOTS):
		if not slots[i].is_empty():
			drops.append({
				"item_id": String(slots[i].get("item_id", "")),
				"count": int(slots[i].get("count", 1)),
			})
			slots[i] = {}

	var container := get_parent()
	var use_mp_host := MultiplayerManager != null and MultiplayerManager.is_host() and MultiplayerManager.is_in_game()
	if container:
		for i in range(drops.size()):
			var drop_pos := global_position + Vector2(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0))
			var angle := (TAU / float(maxi(1, drops.size()))) * float(i) + randf_range(-0.35, 0.35)
			if use_mp_host:
				MultiplayerManager.spawn_authoritative_pickup(String(drops[i]["item_id"]), int(drops[i]["count"]), drop_pos, Vector2.from_angle(angle), 0.35)
			else:
				var pickup := PICKUP_SCENE.instantiate()
				pickup.global_position = drop_pos
				pickup.setup(String(drops[i]["item_id"]), int(drops[i]["count"]), Vector2.from_angle(angle), 0.35)
				container.call_deferred("add_child", pickup)

	broken.emit(self)
	if is_inside_tree() and _sprite:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_sprite, "scale", Vector2(1.2, 0.25), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(_sprite, "modulate:a", 0.0, 0.15)
		tw.finished.connect(queue_free)
	else:
		queue_free()


static func try_place_at(container: Node2D, player: Node2D, desired_pos: Vector2) -> WorldChest:
	if container == null or player == null or not is_instance_valid(player):
		return null
	var cand: Vector2 = PlacementGridScript.snap_to_cell_center(desired_pos)
	if not PlacementGridScript.can_place_at(container, player, cand, "chest"):
		return null

	var chest_script := load("res://scripts/world_chest.gd")
	var chest: WorldChest = chest_script.new()
	container.add_child(chest)
	chest.global_position = cand
	AudioManager.play_sfx("axe_wood", 0.10, -4.0)
	if chest._sprite:
		chest._sprite.scale = Vector2(1.2, 0.75)
		var tw := chest.create_tween()
		tw.tween_property(chest._sprite, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return chest


func export_save_state() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y],
		"hp": _hp,
		"slots": SlotOpsScript.export_slots(slots, CHEST_SLOTS),
	}


func import_save_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	SlotOpsScript.import_slots(slots, CHEST_SLOTS, data.get("slots", []), func(id: String) -> bool: return Inventory.get_item_data(id) != null)
	_hp = clampi(int(data.get("hp", max_hp)), 1, max_hp)
	if _hp_bar_bg and _hp_bar_fill:
		_hp_bar_bg.visible = _hp < max_hp and _hp > 0
		_hp_bar_fill.size.x = floorf(12.0 * float(_hp) / float(maxi(1, max_hp)))
	chest_changed.emit()
