extends Node
## Autoload inventory manager (hotbar + backpack + item registry).

signal inventory_changed
signal selected_slot_changed(slot_index: int)
signal inventory_toggled(is_open: bool)

const HOTBAR_SIZE := 6
const TOTAL_SLOTS := 18

var _registry: Dictionary = {}
var slots: Array[Dictionary] = []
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

	add_item("stone_sword", 1)
	add_item("stone_pickaxe", 1)
	add_item("stone_axe", 1)
	selected_slot_changed.emit(selected_hotbar_index)
	inventory_toggled.emit(false)


func _register_default_items() -> void:
	_register("stone_sword", "Espada de Pedra", "Causa dano apenas em criaturas e inimigos.", "res://assets/sprites/items/stone_sword.png", true, "sword", 1, "enemy", 2, 1)
	_register("stone_pickaxe", "Picareta de Pedra", "Quebra apenas pedras e minerios.", "res://assets/sprites/items/stone_pickaxe.png", true, "pickaxe", 0, "rock", 2, 1)
	_register("stone_axe", "Machado de Pedra", "Corta apenas arvores.", "res://assets/sprites/items/stone_axe.png", true, "axe", 0, "tree", 2, 1)
	_register("wood", "Madeira", "Recurso obtido ao cortar arvores.", "res://assets/sprites/items/wood.png", false, "", 0, "", 0, 99)
	_register("stone", "Pedra", "Recurso obtido ao quebrar rochas.", "res://assets/sprites/items/stone.png", false, "", 0, "", 0, 99)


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
