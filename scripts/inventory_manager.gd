extends Node
## Autoload inventory manager (hotbar + backpack + item registry).

signal inventory_changed
signal selected_slot_changed(slot_index: int)
signal inventory_toggled(is_open: bool)
signal important_items_changed

const HOTBAR_SIZE := 6
const TOTAL_SLOTS := 18

var _registry: Dictionary = {}
var slots: Array[Dictionary] = []
var important_items: Array[Dictionary] = []
var selected_hotbar_index: int = 0
var is_inventory_open: bool = false


func _ready() -> void:
	_register_default_items()
	reset_to_default()


func reset_to_default() -> void:
	is_inventory_open = false
	selected_hotbar_index = 0
	slots.resize(TOTAL_SLOTS)
	for i in range(TOTAL_SLOTS):
		slots[i] = {}
	important_items.clear()

	add_item("stone_sword", 1)
	add_item("stone_pickaxe", 1)
	add_item("stone_axe", 1)
	selected_slot_changed.emit(selected_hotbar_index)
	inventory_toggled.emit(false)
	important_items_changed.emit()


func _register_default_items() -> void:
	_register("stone_sword", "Espada de Pedra", "Causa dano apenas em criaturas e inimigos.", "res://assets/sprites/items/stone_sword.png", true, "sword", 1, "enemy", 2, 1)
	_register("stone_pickaxe", "Picareta de Pedra", "Quebra apenas pedras e minérios.", "res://assets/sprites/items/stone_pickaxe.png", true, "pickaxe", 0, "rock", 2, 1)
	_register("stone_axe", "Machado de Pedra", "Corta apenas árvores.", "res://assets/sprites/items/stone_axe.png", true, "axe", 0, "tree", 2, 1)
	_register("wood", "Madeira", "Recurso obtido ao cortar árvores.", "res://assets/sprites/items/wood.png", false, "", 0, "", 0, 99)
	_register("stone", "Pedra", "Recurso obtido ao quebrar rochas.", "res://assets/sprites/items/stone.png", false, "", 0, "", 0, 99)
	_register("lore_letter", "Carta Deixada", "Registro poético deixado pelos vigias da clareira.", "res://assets/sprites/lore_letter.png", false, "", 0, "", 0, 1)


func _register(
	id: String,
	display_name: String,
	description: String,
	icon_path: String,
	is_tool: bool,
	tool_kind: String,
	base_damage: int,
	bonus_target: String,
	bonus_damage: int,
	max_stack: int
) -> void:
	var item := ItemData.new()
	item.id = id
	item.display_name = display_name
	item.description = description
	item.icon = load(icon_path)
	item.is_tool = is_tool
	item.tool_kind = tool_kind
	item.base_damage = base_damage
	item.bonus_target = bonus_target
	item.bonus_damage = bonus_damage
	item.max_stack = max_stack
	_registry[id] = item


func get_item_data(item_id: String) -> ItemData:
	return _registry.get(item_id, null)


func get_available_space_for(item_id: String) -> int:
	var data := get_item_data(item_id)
	if data == null:
		return 0
	var space := 0
	for slot in slots:
		if slot.is_empty():
			space += data.max_stack
		elif slot.get("item_id", "") == item_id:
			space += maxi(0, data.max_stack - int(slot.get("count", 0)))
	return space


func has_space_for(item_id: String, min_amount: int = 1) -> bool:
	return get_available_space_for(item_id) >= maxi(1, min_amount)


func get_item_count(item_id: String) -> int:
	var total := 0
	for slot in slots:
		if slot.get("item_id", "") == item_id:
			total += int(slot.get("count", 0))
	return total


func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= TOTAL_SLOTS:
		return {}
	return slots[index]


func get_equipped_item() -> ItemData:
	var slot := get_slot(selected_hotbar_index)
	if slot.is_empty():
		return null
	return get_item_data(slot.get("item_id", ""))


func select_hotbar_slot(index: int) -> void:
	var clamped := clampi(index, 0, HOTBAR_SIZE - 1)
	if selected_hotbar_index != clamped:
		selected_hotbar_index = clamped
		selected_slot_changed.emit(selected_hotbar_index)


func cycle_hotbar_slot(step: int) -> void:
	var next_index := posmod(selected_hotbar_index + step, HOTBAR_SIZE)
	select_hotbar_slot(next_index)


func toggle_inventory(force_open: int = -1) -> void:
	var next_state := not is_inventory_open if force_open < 0 else (force_open == 1)
	if is_inventory_open == next_state:
		return
	is_inventory_open = next_state
	inventory_toggled.emit(is_inventory_open)


func add_item(item_id: String, amount: int = 1) -> int:
	var data := get_item_data(item_id)
	if data == null or amount <= 0:
		return amount

	var remaining := amount
	# Stack onto existing slots first
	if data.max_stack > 1:
		for i in range(TOTAL_SLOTS):
			if slots[i].get("item_id", "") == item_id:
				var current: int = slots[i]["count"]
				var space := data.max_stack - current
				if space > 0:
					var to_add := mini(remaining, space)
					slots[i]["count"] = current + to_add
					remaining -= to_add
					if remaining == 0:
						break

	# Fill empty slots
	if remaining > 0:
		for i in range(TOTAL_SLOTS):
			if slots[i].is_empty():
				var to_add := mini(remaining, data.max_stack)
				slots[i] = {"item_id": item_id, "count": to_add}
				remaining -= to_add
				if remaining == 0:
					break

	if remaining != amount:
		inventory_changed.emit()
	return remaining


func move_or_swap_slot(from_index: int, to_index: int) -> void:
	if from_index == to_index:
		return
	if from_index < 0 or from_index >= TOTAL_SLOTS or to_index < 0 or to_index >= TOTAL_SLOTS:
		return
	if slots[from_index].is_empty():
		return

	var from_slot := slots[from_index]
	var to_slot := slots[to_index]

	if to_slot.is_empty():
		slots[to_index] = from_slot
		slots[from_index] = {}
	elif from_slot.get("item_id", "") == to_slot.get("item_id", ""):
		var data := get_item_data(from_slot.get("item_id", ""))
		if data and data.max_stack > 1:
			var space: int = data.max_stack - int(to_slot["count"])
			if space > 0:
				var moved := mini(int(from_slot["count"]), space)
				to_slot["count"] = int(to_slot["count"]) + moved
				var leftover := int(from_slot["count"]) - moved
				slots[from_index] = {} if leftover <= 0 else {"item_id": from_slot["item_id"], "count": leftover}
			else:
				slots[to_index] = from_slot
				slots[from_index] = to_slot
		else:
			slots[to_index] = from_slot
			slots[from_index] = to_slot
	else:
		slots[to_index] = from_slot
		slots[from_index] = to_slot

	inventory_changed.emit()
	if from_index == selected_hotbar_index or to_index == selected_hotbar_index:
		selected_slot_changed.emit(selected_hotbar_index)


func add_important_item(entry: Dictionary) -> bool:
	var entry_id := String(entry.get("id", "")).strip_edges()
	if entry_id.is_empty():
		return false

	var base_item_id := String(entry.get("item_id", ""))
	var base_data := get_item_data(base_item_id) if not base_item_id.is_empty() else null
	var body_text := String(entry.get("body", ""))
	var raw_meta: Variant = entry.get("meta", {})
	var meta_copy: Dictionary = raw_meta.duplicate(true) if raw_meta is Dictionary else {}

	var normalized := {
		"id": entry_id,
		"item_id": base_item_id,
		"category": String(entry.get("category", "key_item")),
		"title": String(entry.get("title", base_data.display_name if base_data else "Item Importante")),
		"subtitle": String(entry.get("subtitle", "")),
		"body": body_text,
		"icon_path": String(entry.get("icon_path", "")),
		"readable": bool(entry.get("readable", not body_text.is_empty())),
		"meta": meta_copy,
	}

	for idx in range(important_items.size()):
		if String(important_items[idx].get("id", "")) == entry_id:
			var existing := important_items[idx]
			var updated := false
			for field in ["title", "subtitle", "body", "icon_path"]:
				if String(existing.get(field, "")).is_empty() and not String(normalized[field]).is_empty():
					existing[field] = normalized[field]
					updated = true
			if updated:
				important_items_changed.emit()
			return false

	important_items.append(normalized)
	important_items_changed.emit()
	return true


func add_important_letter(
	letter_id: String,
	title: String,
	body: String,
	subtitle: String = "",
	anchor_kind: String = "ground"
) -> bool:
	var clean_id := letter_id.strip_edges()
	if clean_id.is_empty():
		return false
	return add_important_item({
		"id": "letter_" + clean_id,
		"item_id": "lore_letter",
		"category": "letter",
		"title": title.trim_suffix(":"),
		"subtitle": subtitle,
		"body": body,
		"icon_path": "res://assets/sprites/lore_letter.png",
		"readable": true,
		"meta": {
			"sign_id": clean_id,
			"anchor_kind": anchor_kind,
		},
	})


func has_important_item(entry_id: String) -> bool:
	for item in important_items:
		if String(item.get("id", "")) == entry_id:
			return true
	return false


func has_important_letter(letter_id: String) -> bool:
	return has_important_item("letter_" + letter_id.strip_edges())


func get_important_item(entry_id: String) -> Dictionary:
	for item in important_items:
		if String(item.get("id", "")) == entry_id:
			return item.duplicate(true)
	return {}


func get_important_items(category_filter: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in important_items:
		if category_filter.is_empty() or String(item.get("category", "")) == category_filter:
			result.append(item.duplicate(true))
	return result


func get_important_item_count(category_filter: String = "") -> int:
	if category_filter.is_empty():
		return important_items.size()
	var count := 0
	for item in important_items:
		if String(item.get("category", "")) == category_filter:
			count += 1
	return count
