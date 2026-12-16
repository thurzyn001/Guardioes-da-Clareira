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

var slots: Array[Dictionary] = []
var max_hp: int = 3
var _hp: int = 3
var _is_breaking: bool = false
var _is_open: bool = false
var _player_near: bool = false
var _pulse_time: float = 0.0

var _sprite: Sprite2D
var _hp_bar_bg: ColorRect
var _hp_bar_fill: ColorRect
var _prompt_label: Label
var _hit_tween: Tween
var _base_sprite_pos := Vector2(0.0, -5.0)


func _init() -> void:
	slots.resize(CHEST_SLOTS)
	for i in range(CHEST_SLOTS):
		slots[i] = {}


func _ready() -> void:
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

	_prompt_label = Label.new()
	_prompt_label.text = "[R / Clique] Abrir"
	_prompt_label.position = Vector2(-26.0, -24.0)
	_prompt_label.custom_minimum_size = Vector2(52.0, 12.0)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_prompt_label.add_theme_font_size_override("font_size", 7)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 1.0))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.14, 0.98))
	_prompt_label.add_theme_constant_override("outline_size", 2)
	_prompt_label.visible = false
	_prompt_label.z_index = 25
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
		or player.get("is_reading_sign") == true
		or player.get("is_in_cutscene") == true
		or player.get("is_using_chest") == true
	)
	_player_near = not blocked and player.global_position.distance_to(global_position) <= 38.0
	_prompt_label.visible = _player_near
	if _player_near:
		_prompt_label.position.y = -24.0 + sin(_pulse_time * 4.5) * 1.1


func _unhandled_input(event: InputEvent) -> void:
	if _is_breaking or _is_open or not _player_near or Inventory.is_inventory_open or get_tree().paused:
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
	if _is_breaking or _is_open:
		return
	var tree := get_tree()
	if tree == null:
		return
	var modal := tree.get_first_node_in_group("chest_modal")
	if modal and modal.has_method("open_for_chest"):
		modal.call("open_for_chest", self)


func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= CHEST_SLOTS:
		return {}
	return slots[index]


func add_item(item_id: String, amount: int = 1) -> int:
	var data := Inventory.get_item_data(item_id)
	if data == null or amount <= 0:
		return amount
	var remaining := amount
	if data.max_stack > 1:
		for i in range(CHEST_SLOTS):
			if slots[i].get("item_id", "") == item_id:
				var cur := int(slots[i].get("count", 0))
				var space := data.max_stack - cur
				if space > 0:
					var add_n := mini(remaining, space)
					slots[i]["count"] = cur + add_n
					remaining -= add_n
					if remaining <= 0:
						break
	if remaining > 0:
		for i in range(CHEST_SLOTS):
			if slots[i].is_empty():
				var add_n := mini(remaining, data.max_stack)
				slots[i] = {"item_id": item_id, "count": add_n}
				remaining -= add_n
				if remaining <= 0:
					break
	if remaining != amount:
		chest_changed.emit()
	return remaining


func move_or_swap_internal(from_idx: int, to_idx: int) -> void:
	if from_idx == to_idx or from_idx < 0 or from_idx >= CHEST_SLOTS or to_idx < 0 or to_idx >= CHEST_SLOTS:
		return
	if slots[from_idx].is_empty():
		return
	var src := slots[from_idx]
	var dst := slots[to_idx]
	if dst.is_empty():
		slots[to_idx] = src
		slots[from_idx] = {}
	elif src.get("item_id", "") == dst.get("item_id", ""):
		var data := Inventory.get_item_data(String(src.get("item_id", "")))
		if data and data.max_stack > 1:
			var space := data.max_stack - int(dst.get("count", 0))
			if space > 0:
				var moved := mini(int(src.get("count", 0)), space)
				dst["count"] = int(dst.get("count", 0)) + moved
				var left := int(src.get("count", 0)) - moved
				slots[from_idx] = {} if left <= 0 else {"item_id": src["item_id"], "count": left}
			else:
				slots[to_idx] = src
				slots[from_idx] = dst
		else:
			slots[to_idx] = src
			slots[from_idx] = dst
	else:
		slots[to_idx] = src
		slots[from_idx] = dst
	chest_changed.emit()


func transfer_from_inventory(inv_idx: int, chest_idx: int) -> void:
	if inv_idx < 0 or inv_idx >= Inventory.get_active_slot_count() or chest_idx < 0 or chest_idx >= CHEST_SLOTS:
		return
	var inv_slot := Inventory.slots[inv_idx]
	if inv_slot.is_empty():
		return
	var ch_slot := slots[chest_idx]
	if ch_slot.is_empty():
		slots[chest_idx] = inv_slot.duplicate(true)
		Inventory.slots[inv_idx] = {}
	elif inv_slot.get("item_id", "") == ch_slot.get("item_id", ""):
		var data := Inventory.get_item_data(String(inv_slot.get("item_id", "")))
		if data and data.max_stack > 1:
			var space := data.max_stack - int(ch_slot.get("count", 0))
			if space > 0:
				var moved := mini(int(inv_slot.get("count", 0)), space)
				ch_slot["count"] = int(ch_slot.get("count", 0)) + moved
				var left := int(inv_slot.get("count", 0)) - moved
				Inventory.slots[inv_idx] = {} if left <= 0 else {"item_id": inv_slot["item_id"], "count": left}
			else:
				slots[chest_idx] = inv_slot.duplicate(true)
				Inventory.slots[inv_idx] = ch_slot.duplicate(true)
		else:
			slots[chest_idx] = inv_slot.duplicate(true)
			Inventory.slots[inv_idx] = ch_slot.duplicate(true)
	else:
		slots[chest_idx] = inv_slot.duplicate(true)
		Inventory.slots[inv_idx] = ch_slot.duplicate(true)

	chest_changed.emit()
	Inventory.inventory_changed.emit()
	if inv_idx == Inventory.selected_hotbar_index:
		Inventory.selected_slot_changed.emit(Inventory.selected_hotbar_index)


func transfer_to_inventory(chest_idx: int, inv_idx: int) -> void:
	if chest_idx < 0 or chest_idx >= CHEST_SLOTS or inv_idx < 0 or inv_idx >= Inventory.get_active_slot_count():
		return
	var ch_slot := slots[chest_idx]
	if ch_slot.is_empty():
		return
	var inv_slot := Inventory.slots[inv_idx]
	if inv_slot.is_empty():
		Inventory.slots[inv_idx] = ch_slot.duplicate(true)
		slots[chest_idx] = {}
	elif ch_slot.get("item_id", "") == inv_slot.get("item_id", ""):
		var data := Inventory.get_item_data(String(ch_slot.get("item_id", "")))
		if data and data.max_stack > 1:
			var space := data.max_stack - int(inv_slot.get("count", 0))
			if space > 0:
				var moved := mini(int(ch_slot.get("count", 0)), space)
				inv_slot["count"] = int(inv_slot.get("count", 0)) + moved
				var left := int(ch_slot.get("count", 0)) - moved
				slots[chest_idx] = {} if left <= 0 else {"item_id": ch_slot["item_id"], "count": left}
			else:
				Inventory.slots[inv_idx] = ch_slot.duplicate(true)
				slots[chest_idx] = inv_slot.duplicate(true)
		else:
			Inventory.slots[inv_idx] = ch_slot.duplicate(true)
			slots[chest_idx] = inv_slot.duplicate(true)
	else:
		Inventory.slots[inv_idx] = ch_slot.duplicate(true)
		slots[chest_idx] = inv_slot.duplicate(true)

	chest_changed.emit()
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
	chest_changed.emit()
	return true


func take_hit(tool_item: ItemData, hit_origin: Vector2) -> void:
	if _is_breaking:
		return
	var is_axe := tool_item != null and tool_item.is_tool and tool_item.tool_kind == "axe"
	if not is_axe:
		AudioManager.play_sfx("clink_immune", 0.08, -4.0)
		_play_hit_nudge(hit_origin, 1.2)
		return

	_hp = maxi(0, _hp - 1)
	if _hp_bar_bg and _hp_bar_fill:
		_hp_bar_bg.visible = _hp > 0 and _hp < max_hp
		_hp_bar_fill.size.x = floorf(12.0 * float(_hp) / float(maxi(1, max_hp)))
	_play_hit_nudge(hit_origin, 2.4)

	if _hp <= 0:
		AudioManager.play_sfx("tree_break", 0.06, -1.0)
		_break_chest()
	else:
		AudioManager.play_sfx("axe_wood", 0.08, -2.0)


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
	if container:
		for i in range(drops.size()):
			var pickup := PICKUP_SCENE.instantiate()
			pickup.global_position = global_position + Vector2(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0))
			var angle := (TAU / float(maxi(1, drops.size()))) * float(i) + randf_range(-0.35, 0.35)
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
	var exported_slots: Array = []
	for i in range(CHEST_SLOTS):
		if i < slots.size() and not slots[i].is_empty():
			exported_slots.append({
				"item_id": String(slots[i].get("item_id", "")),
				"count": maxi(1, int(slots[i].get("count", 1))),
			})
		else:
			exported_slots.append({})
	return {
		"pos": [global_position.x, global_position.y],
		"hp": _hp,
		"slots": exported_slots,
	}


func import_save_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	slots.resize(CHEST_SLOTS)
	for i in range(CHEST_SLOTS):
		slots[i] = {}
	var raw_slots: Variant = data.get("slots", [])
	if raw_slots is Array:
		for i in range(mini(CHEST_SLOTS, (raw_slots as Array).size())):
			var entry: Variant = raw_slots[i]
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				var item_id := String((entry as Dictionary).get("item_id", ""))
				var count := int((entry as Dictionary).get("count", 0))
				if count > 0 and Inventory.get_item_data(item_id) != null:
					slots[i] = {"item_id": item_id, "count": count}
	_hp = clampi(int(data.get("hp", max_hp)), 1, max_hp)
	if _hp_bar_bg and _hp_bar_fill:
		_hp_bar_bg.visible = _hp < max_hp and _hp > 0
		_hp_bar_fill.size.x = floorf(12.0 * float(_hp) / float(maxi(1, max_hp)))
	chest_changed.emit()
