extends Node
## Autoload inventory manager (hotbar + backpack + item registry).

signal inventory_changed
signal selected_slot_changed(slot_index: int)
signal inventory_toggled(is_open: bool)
signal important_items_changed
signal equipment_changed
signal item_dropped(item_id: String, amount: int)
signal inventory_reset

const HOTBAR_SIZE := 6
const TOTAL_SLOTS := 18
const STARTER_TOOLS: Array[String] = ["stone_sword", "stone_pickaxe", "stone_axe"]
const EQUIPMENT_SLOTS: Array[String] = [
	"off_hand",
	"head",
	"chest",
	"legs",
	"feet",
	"face",
	"neck",
	"ring_1",
	"ring_2",
	"backpack",
]

var _registry: Dictionary = {}
var slots: Array[Dictionary] = []
var important_items: Array[Dictionary] = []
var equipment: Dictionary = {}
var equipment_counts: Dictionary = {}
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
	equipment.clear()
	equipment_counts.clear()
	for eq_slot in EQUIPMENT_SLOTS:
		equipment[eq_slot] = ""
		equipment_counts[eq_slot] = 0

	inventory_reset.emit()
	inventory_changed.emit()
	selected_slot_changed.emit(selected_hotbar_index)
	inventory_toggled.emit(false)
	important_items_changed.emit()
	equipment_changed.emit()


func has_backpack_equipped() -> bool:
	return not String(equipment.get("backpack", "")).is_empty()


func get_active_slot_count() -> int:
	return TOTAL_SLOTS if has_backpack_equipped() else HOTBAR_SIZE


func get_equipment_item_id(slot_key: String) -> String:
	return String(equipment.get(slot_key, ""))


func get_equipment_item_count(slot_key: String) -> int:
	if get_equipment_item_id(slot_key).is_empty():
		return 0
	return maxi(1, int(equipment_counts.get(slot_key, 1)))


func get_equipment_item_data(slot_key: String) -> ItemData:
	var item_id := get_equipment_item_id(slot_key)
	if item_id.is_empty():
		return null
	return get_item_data(item_id)


func _set_equipment_entry(slot_key: String, item_id: String, count: int = 1) -> void:
	if item_id.is_empty() or count <= 0:
		equipment[slot_key] = ""
		equipment_counts[slot_key] = 0
	else:
		equipment[slot_key] = item_id
		equipment_counts[slot_key] = count


func has_items_in_extra_backpack_slots() -> bool:
	for i in range(HOTBAR_SIZE, TOTAL_SLOTS):
		if i < slots.size() and not slots[i].is_empty():
			return true
	return false


func can_unequip_backpack() -> Dictionary:
	if not has_backpack_equipped():
		return {"ok": false, "reason": "Nenhuma mochila equipada."}
	if has_items_in_extra_backpack_slots():
		return {"ok": false, "reason": "Remova os itens das fileiras extras antes de tirar a mochila!"}
	var has_hotbar_space := false
	for i in range(HOTBAR_SIZE):
		if slots[i].is_empty():
			has_hotbar_space = true
			break
	if not has_hotbar_space:
		return {"ok": false, "reason": "Libere um espaço na 1ª fileira para guardar a mochila!"}
	return {"ok": true, "reason": ""}


func unequip_backpack() -> Dictionary:
	var check := can_unequip_backpack()
	if not bool(check.get("ok", false)):
		return check
	var bp_id := String(equipment.get("backpack", ""))
	_set_equipment_entry("backpack", "", 0)
	for i in range(HOTBAR_SIZE):
		if slots[i].is_empty():
			slots[i] = {"item_id": bp_id, "count": 1}
			break
	equipment_changed.emit()
	inventory_changed.emit()
	selected_slot_changed.emit(selected_hotbar_index)
	return {"ok": true, "reason": "Mochila removida. Inventário reduzido para 1 fileira."}


func equip_backpack(item_id: String = "watcher_backpack", from_slot_index: int = -1) -> bool:
	if has_backpack_equipped():
		return false
	if get_item_data(item_id) == null:
		return false
	if from_slot_index >= 0:
		if from_slot_index >= get_active_slot_count():
			return false
		if String(slots[from_slot_index].get("item_id", "")) != item_id:
			return false
		var cnt := int(slots[from_slot_index].get("count", 1))
		if cnt <= 1:
			slots[from_slot_index] = {}
		else:
			slots[from_slot_index]["count"] = cnt - 1
	_set_equipment_entry("backpack", item_id, 1)
	equipment_changed.emit()
	inventory_changed.emit()
	selected_slot_changed.emit(selected_hotbar_index)
	return true


func equip_backpack_from_inventory() -> Dictionary:
	if has_backpack_equipped():
		return {"ok": false, "reason": "Você já está usando uma mochila."}
	var active_limit := get_active_slot_count()
	for i in range(active_limit):
		if String(slots[i].get("item_id", "")) == "watcher_backpack":
			if equip_backpack("watcher_backpack", i):
				return {"ok": true, "reason": ""}
	return {"ok": false, "reason": "Nenhuma mochila encontrada no inventário."}


func can_item_fit_equipment_slot(item_id: String, eq_slot: String) -> bool:
	var data := get_item_data(item_id)
	if data == null or not EQUIPMENT_SLOTS.has(eq_slot):
		return false
	if eq_slot == "off_hand":
		return true
	if eq_slot == "ring_1" or eq_slot == "ring_2":
		return data.equip_slot == "ring" or data.equip_slot == eq_slot
	return data.equip_slot == eq_slot


func swap_hotbar_slot_with_offhand(slot_index: int = -1) -> bool:
	var idx := selected_hotbar_index if slot_index < 0 else slot_index
	if idx < 0 or idx >= get_active_slot_count():
		return false
	var hot_slot := slots[idx]
	var off_id := get_equipment_item_id("off_hand")
	var off_count := get_equipment_item_count("off_hand")
	if hot_slot.is_empty() and off_id.is_empty():
		return false

	if hot_slot.is_empty():
		slots[idx] = {"item_id": off_id, "count": off_count}
		_set_equipment_entry("off_hand", "", 0)
	elif off_id.is_empty():
		var h_id := String(hot_slot.get("item_id", ""))
		var h_count := maxi(1, int(hot_slot.get("count", 1)))
		_set_equipment_entry("off_hand", h_id, h_count)
		slots[idx] = {}
	else:
		var h_id := String(hot_slot.get("item_id", ""))
		var h_count := maxi(1, int(hot_slot.get("count", 1)))
		if h_id == off_id:
			var data := get_item_data(h_id)
			if data and data.max_stack > 1:
				var space := data.max_stack - off_count
				if space > 0:
					var moved := mini(h_count, space)
					_set_equipment_entry("off_hand", off_id, off_count + moved)
					var left := h_count - moved
					slots[idx] = {} if left <= 0 else {"item_id": h_id, "count": left}
				else:
					_set_equipment_entry("off_hand", h_id, h_count)
					slots[idx] = {"item_id": off_id, "count": off_count}
			else:
				_set_equipment_entry("off_hand", h_id, h_count)
				slots[idx] = {"item_id": off_id, "count": off_count}
		else:
			_set_equipment_entry("off_hand", h_id, h_count)
			slots[idx] = {"item_id": off_id, "count": off_count}

	equipment_changed.emit()
	inventory_changed.emit()
	if idx == selected_hotbar_index:
		selected_slot_changed.emit(selected_hotbar_index)
	return true


func equip_from_inventory_slot(from_index: int, eq_slot: String) -> Dictionary:
	if from_index < 0 or from_index >= get_active_slot_count():
		return {"ok": false, "reason": "Slot inválido."}
	var src := slots[from_index]
	if src.is_empty():
		return {"ok": false, "reason": "Slot vazio."}
	var item_id := String(src.get("item_id", ""))
	if not can_item_fit_equipment_slot(item_id, eq_slot):
		return {"ok": false, "reason": "Esse item não cabe nesse slot."}

	if eq_slot == "off_hand":
		swap_hotbar_slot_with_offhand(from_index)
		return {"ok": true, "reason": ""}

	var prev_eq := get_equipment_item_id(eq_slot)
	var prev_cnt := get_equipment_item_count(eq_slot)
	var src_count := int(src.get("count", 1))
	if not prev_eq.is_empty():
		if src_count == 1:
			slots[from_index] = {"item_id": prev_eq, "count": prev_cnt}
		else:
			if not has_space_for(prev_eq, prev_cnt):
				return {"ok": false, "reason": "Sem espaço para trocar o item equipado."}
			slots[from_index]["count"] = src_count - 1
			add_item(prev_eq, prev_cnt)
	else:
		if src_count <= 1:
			slots[from_index] = {}
		else:
			slots[from_index]["count"] = src_count - 1

	_set_equipment_entry(eq_slot, item_id, 1)
	equipment_changed.emit()
	inventory_changed.emit()
	if from_index == selected_hotbar_index:
		selected_slot_changed.emit(selected_hotbar_index)
	return {"ok": true, "reason": ""}


func unequip_to_inventory_slot(eq_slot: String, to_index: int = -1) -> Dictionary:
	if not EQUIPMENT_SLOTS.has(eq_slot):
		return {"ok": false, "reason": "Slot inválido."}
	var eq_item_id := get_equipment_item_id(eq_slot)
	var eq_item_count := get_equipment_item_count(eq_slot)
	if eq_item_id.is_empty():
		return {"ok": false, "reason": "Slot vazio."}

	if eq_slot == "backpack":
		var check := can_unequip_backpack()
		if not bool(check.get("ok", false)):
			return check
		var target_idx := -1
		if to_index >= 0 and to_index < HOTBAR_SIZE and slots[to_index].is_empty():
			target_idx = to_index
		else:
			for i in range(HOTBAR_SIZE):
				if slots[i].is_empty():
					target_idx = i
					break
		if target_idx == -1:
			return {"ok": false, "reason": "Libere um espaço na 1ª fileira para guardar a mochila!"}
		_set_equipment_entry("backpack", "", 0)
		slots[target_idx] = {"item_id": eq_item_id, "count": 1}
		equipment_changed.emit()
		inventory_changed.emit()
		selected_slot_changed.emit(selected_hotbar_index)
		return {"ok": true, "reason": ""}

	var active_limit := get_active_slot_count()
	if to_index >= 0 and to_index < active_limit:
		var dst := slots[to_index]
		if dst.is_empty():
			_set_equipment_entry(eq_slot, "", 0)
			slots[to_index] = {"item_id": eq_item_id, "count": eq_item_count}
			equipment_changed.emit()
			inventory_changed.emit()
			if to_index == selected_hotbar_index:
				selected_slot_changed.emit(selected_hotbar_index)
			return {"ok": true, "reason": ""}
		var dst_id := String(dst.get("item_id", ""))
		if dst_id == eq_item_id:
			var data := get_item_data(eq_item_id)
			if data and int(dst.get("count", 1)) < data.max_stack:
				var space := data.max_stack - int(dst.get("count", 1))
				var moved := mini(eq_item_count, space)
				dst["count"] = int(dst.get("count", 1)) + moved
				var rem := eq_item_count - moved
				_set_equipment_entry(eq_slot, eq_item_id if rem > 0 else "", rem)
				equipment_changed.emit()
				inventory_changed.emit()
				return {"ok": true, "reason": ""}
		if eq_slot == "off_hand":
			swap_hotbar_slot_with_offhand(to_index)
			return {"ok": true, "reason": ""}
		if can_item_fit_equipment_slot(dst_id, eq_slot) and int(dst.get("count", 1)) == 1:
			_set_equipment_entry(eq_slot, dst_id, 1)
			slots[to_index] = {"item_id": eq_item_id, "count": eq_item_count}
			equipment_changed.emit()
			inventory_changed.emit()
			if to_index == selected_hotbar_index:
				selected_slot_changed.emit(selected_hotbar_index)
			return {"ok": true, "reason": ""}

	if not has_space_for(eq_item_id, eq_item_count):
		return {"ok": false, "reason": "Inventário cheio!"}
	_set_equipment_entry(eq_slot, "", 0)
	add_item(eq_item_id, eq_item_count)
	equipment_changed.emit()
	return {"ok": true, "reason": ""}


func remove_from_slot(slot_index: int, amount: int = 1) -> bool:
	if amount <= 0 or slot_index < 0 or slot_index >= get_active_slot_count():
		return false
	var slot := slots[slot_index]
	if slot.is_empty():
		return false
	var cur := int(slot.get("count", 0))
	if cur < amount:
		return false
	if cur - amount <= 0:
		slots[slot_index] = {}
	else:
		slots[slot_index]["count"] = cur - amount
	inventory_changed.emit()
	if slot_index == selected_hotbar_index:
		selected_slot_changed.emit(selected_hotbar_index)
	return true


func drop_from_slot(slot_index: int, amount: int) -> Dictionary:
	if slot_index < 0 or slot_index >= get_active_slot_count():
		return {"ok": false, "item_id": "", "amount": 0}
	var slot := slots[slot_index]
	if slot.is_empty():
		return {"ok": false, "item_id": "", "amount": 0}
	var item_id := String(slot.get("item_id", ""))
	var cur := int(slot.get("count", 0))
	var qty := clampi(amount, 1, cur)
	if not remove_from_slot(slot_index, qty):
		return {"ok": false, "item_id": "", "amount": 0}
	item_dropped.emit(item_id, qty)
	return {"ok": true, "item_id": item_id, "amount": qty}


func has_starter_tools() -> bool:
	for tool_id in STARTER_TOOLS:
		if get_item_count(tool_id) <= 0:
			return false
	return true


func give_starter_tools() -> Array[String]:
	if not has_backpack_equipped():
		equip_backpack("watcher_backpack")
	var granted: Array[String] = []
	for tool_id in STARTER_TOOLS:
		if get_item_count(tool_id) > 0:
			continue
		if add_item(tool_id, 1) == 0:
			granted.append(tool_id)
	if not granted.is_empty():
		selected_slot_changed.emit(selected_hotbar_index)
	return granted


func _register_default_items() -> void:
	_register("stone_sword", "Espada de Pedra", "Corta grama do chão e causa dano em criaturas.", "res://assets/sprites/items/stone_sword.png", true, "sword", 1, "enemy", 2, 1)
	_register("stone_pickaxe", "Picareta de Pedra", "Quebra apenas pedras e minérios.", "res://assets/sprites/items/stone_pickaxe.png", true, "pickaxe", 0, "rock", 2, 1)
	_register("stone_axe", "Machado de Pedra", "Corta apenas árvores.", "res://assets/sprites/items/stone_axe.png", true, "axe", 0, "tree", 2, 1)
	_register("wood", "Madeira", "Recurso obtido ao cortar árvores.", "res://assets/sprites/items/wood.png", false, "", 0, "", 0, 99)
	_register("stone", "Pedra", "Recurso obtido ao quebrar rochas.", "res://assets/sprites/items/stone.png", false, "", 0, "", 0, 99)
	_register("grass", "Grama", "Fibras de grama colhidas no chão com a espada.", "res://assets/sprites/items/grass.png", false, "", 0, "", 0, 99)
	_register("sap", "Seiva", "Seiva dourada colhida de árvores da clareira.", "res://assets/sprites/items/sap.png", false, "", 0, "", 0, 99)
	_register("stick", "Graveto", "Obtido de árvores ou refinado a partir de madeira.", "res://assets/sprites/items/stick.png", false, "", 0, "", 0, 99)
	_register("shell", "Concha", "Uma concha lisa trazida pelas ondas da praia.", "res://assets/sprites/items/shell.png", false, "", 0, "", 0, 99)
	_register("chest", "Baú", "Baú de madeira construído com 8 madeiras.", "res://assets/sprites/items/chest.png", false, "", 0, "", 0, 16, "", "chest")
	_register("simple_torch", "Tocha Simples", "Fonte de luz feita com grama, seiva e gravetos (WIP).", "res://assets/sprites/items/simple_torch.png", false, "", 0, "", 0, 1)
	_register("watcher_backpack", "Mochila do Vigia", "Expande o inventário para 3 fileiras.", "res://assets/sprites/starter_backpack.png", false, "", 0, "", 0, 1, "backpack")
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
	max_stack: int,
	equip_slot: String = "",
	placeable_kind: String = ""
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
	item.equip_slot = equip_slot
	item.placeable_kind = placeable_kind
	_registry[id] = item


func get_item_data(item_id: String) -> ItemData:
	return _registry.get(item_id, null)


func get_available_space_for(item_id: String) -> int:
	var data := get_item_data(item_id)
	if data == null:
		return 0
	var space := 0
	var active_limit := get_active_slot_count()
	for i in range(active_limit):
		var slot := slots[i]
		if slot.is_empty():
			space += data.max_stack
		elif slot.get("item_id", "") == item_id:
			space += maxi(0, data.max_stack - int(slot.get("count", 0)))
	return space


func has_space_for(item_id: String, min_amount: int = 1) -> bool:
	return get_available_space_for(item_id) >= maxi(1, min_amount)


func get_item_count(item_id: String, include_equipment: bool = true) -> int:
	var total := 0
	var active_limit := get_active_slot_count()
	for i in range(active_limit):
		var slot := slots[i]
		if slot.get("item_id", "") == item_id:
			total += int(slot.get("count", 0))
	if include_equipment:
		for eq_slot in EQUIPMENT_SLOTS:
			if get_equipment_item_id(eq_slot) == item_id:
				total += get_equipment_item_count(eq_slot)
	return total


func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= get_active_slot_count():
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
	var active_limit := get_active_slot_count()
	# Stack onto existing slots first
	if data.max_stack > 1:
		for i in range(active_limit):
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
		for i in range(active_limit):
			if slots[i].is_empty():
				var to_add := mini(remaining, data.max_stack)
				slots[i] = {"item_id": item_id, "count": to_add}
				remaining -= to_add
				if remaining == 0:
					break

	if remaining != amount:
		inventory_changed.emit()
	return remaining


func remove_item(item_id: String, amount: int) -> bool:
	if amount <= 0 or get_item_count(item_id) < amount:
		return false
	var remaining := amount
	var active_limit := get_active_slot_count()
	var touched_selected := false
	var touched_equipment := false
	for i in range(active_limit - 1, -1, -1):
		if slots[i].get("item_id", "") == item_id:
			var cur := int(slots[i].get("count", 0))
			var take := mini(cur, remaining)
			if cur - take <= 0:
				slots[i] = {}
			else:
				slots[i]["count"] = cur - take
			if i == selected_hotbar_index:
				touched_selected = true
			remaining -= take
			if remaining <= 0:
				break
	if remaining > 0 and get_equipment_item_id("off_hand") == item_id:
		var eq_cur := get_equipment_item_count("off_hand")
		var take := mini(eq_cur, remaining)
		var left := eq_cur - take
		_set_equipment_entry("off_hand", item_id if left > 0 else "", left)
		remaining -= take
		touched_equipment = true
	if touched_equipment:
		equipment_changed.emit()
	inventory_changed.emit()
	if touched_selected:
		selected_slot_changed.emit(selected_hotbar_index)
	return true


func move_or_swap_slot(from_index: int, to_index: int) -> void:
	if from_index == to_index:
		return
	var active_limit := get_active_slot_count()
	if from_index < 0 or from_index >= active_limit or to_index < 0 or to_index >= active_limit:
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


func export_save_state() -> Dictionary:
	var exported_slots: Array = []
	for i in range(TOTAL_SLOTS):
		if i < slots.size() and not slots[i].is_empty():
			exported_slots.append({
				"item_id": String(slots[i].get("item_id", "")),
				"count": maxi(1, int(slots[i].get("count", 1))),
			})
		else:
			exported_slots.append({})

	var exported_eq: Dictionary = {}
	var exported_eq_counts: Dictionary = {}
	for eq_slot in EQUIPMENT_SLOTS:
		exported_eq[eq_slot] = String(equipment.get(eq_slot, ""))
		exported_eq_counts[eq_slot] = int(equipment_counts.get(eq_slot, 0))

	var exported_important: Array = []
	for item in important_items:
		exported_important.append(item.duplicate(true))

	return {
		"selected_hotbar_index": selected_hotbar_index,
		"slots": exported_slots,
		"equipment": exported_eq,
		"equipment_counts": exported_eq_counts,
		"important_items": exported_important,
	}


func import_save_state(data: Dictionary) -> void:
	is_inventory_open = false
	selected_hotbar_index = clampi(int(data.get("selected_hotbar_index", 0)), 0, HOTBAR_SIZE - 1)

	slots.resize(TOTAL_SLOTS)
	for i in range(TOTAL_SLOTS):
		slots[i] = {}
	var raw_slots: Variant = data.get("slots", [])
	if raw_slots is Array:
		for i in range(mini(TOTAL_SLOTS, (raw_slots as Array).size())):
			var entry: Variant = raw_slots[i]
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				var item_id := String((entry as Dictionary).get("item_id", ""))
				var count := int((entry as Dictionary).get("count", 0))
				if count > 0 and _registry.has(item_id):
					slots[i] = {"item_id": item_id, "count": count}

	equipment.clear()
	equipment_counts.clear()
	var raw_eq: Variant = data.get("equipment", {})
	var raw_eq_counts: Variant = data.get("equipment_counts", {})
	for eq_slot in EQUIPMENT_SLOTS:
		var item_id := String(raw_eq.get(eq_slot, "")) if raw_eq is Dictionary else ""
		var count := int(raw_eq_counts.get(eq_slot, 0)) if raw_eq_counts is Dictionary else 0
		if not item_id.is_empty() and _registry.has(item_id):
			equipment[eq_slot] = item_id
			equipment_counts[eq_slot] = maxi(1, count)
		else:
			equipment[eq_slot] = ""
			equipment_counts[eq_slot] = 0

	important_items.clear()
	var raw_imp: Variant = data.get("important_items", [])
	if raw_imp is Array:
		for item in raw_imp:
			if item is Dictionary and not String((item as Dictionary).get("id", "")).is_empty():
				important_items.append((item as Dictionary).duplicate(true))

	inventory_changed.emit()
	selected_slot_changed.emit(selected_hotbar_index)
	inventory_toggled.emit(false)
	important_items_changed.emit()
	equipment_changed.emit()
