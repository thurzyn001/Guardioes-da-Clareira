class_name SlotOps
extends RefCounted
## Shared slot stacking, merging, swapping, and serialization helpers reused by InventoryManager and WorldChest.


static func add_to_slots(
	slots: Array[Dictionary],
	limit: int,
	item_id: String,
	amount: int,
	get_item_data_cb: Callable
) -> int:
	var data: ItemData = get_item_data_cb.call(item_id)
	if data == null or amount <= 0:
		return amount

	var remaining := amount
	var max_slots := mini(limit, slots.size())

	if data.max_stack > 1:
		for i in range(max_slots):
			if slots[i].get("item_id", "") == item_id:
				var current := int(slots[i].get("count", 0))
				var space := data.max_stack - current
				if space > 0:
					var to_add := mini(remaining, space)
					slots[i]["count"] = current + to_add
					remaining -= to_add
					if remaining <= 0:
						break

	if remaining > 0:
		for i in range(max_slots):
			if slots[i].is_empty():
				var to_add := mini(remaining, data.max_stack)
				slots[i] = {"item_id": item_id, "count": to_add}
				remaining -= to_add
				if remaining <= 0:
					break

	return remaining


static func available_space(
	slots: Array[Dictionary],
	limit: int,
	item_id: String,
	get_item_data_cb: Callable
) -> int:
	var data: ItemData = get_item_data_cb.call(item_id)
	if data == null:
		return 0
	var space := 0
	var max_slots := mini(limit, slots.size())
	for i in range(max_slots):
		var slot := slots[i]
		if slot.is_empty():
			space += data.max_stack
		elif slot.get("item_id", "") == item_id:
			space += maxi(0, data.max_stack - int(slot.get("count", 0)))
	return space


static func count_in_slots(slots: Array[Dictionary], limit: int, item_id: String) -> int:
	var total := 0
	var max_slots := mini(limit, slots.size())
	for i in range(max_slots):
		if slots[i].get("item_id", "") == item_id:
			total += int(slots[i].get("count", 0))
	return total


static func remove_from_slot_index(slots: Array[Dictionary], limit: int, index: int, amount: int) -> bool:
	var max_slots := mini(limit, slots.size())
	if amount <= 0 or index < 0 or index >= max_slots:
		return false
	var slot := slots[index]
	if slot.is_empty():
		return false
	var cur := int(slot.get("count", 0))
	if cur < amount:
		return false
	if cur - amount <= 0:
		slots[index] = {}
	else:
		slots[index]["count"] = cur - amount
	return true


static func move_or_merge_between(
	src_slots: Array[Dictionary],
	src_idx: int,
	dst_slots: Array[Dictionary],
	dst_idx: int,
	get_item_data_cb: Callable
) -> bool:
	if src_slots == dst_slots and src_idx == dst_idx:
		return false
	if src_idx < 0 or src_idx >= src_slots.size() or dst_idx < 0 or dst_idx >= dst_slots.size():
		return false
	var src := src_slots[src_idx]
	if src.is_empty():
		return false
	var dst := dst_slots[dst_idx]

	if dst.is_empty():
		dst_slots[dst_idx] = src.duplicate(true)
		src_slots[src_idx] = {}
		return true

	var src_id := String(src.get("item_id", ""))
	if src_id == String(dst.get("item_id", "")):
		var data: ItemData = get_item_data_cb.call(src_id)
		if data and data.max_stack > 1:
			var dst_count := int(dst.get("count", 0))
			var space := data.max_stack - dst_count
			if space > 0:
				var src_count := int(src.get("count", 0))
				var moved := mini(src_count, space)
				dst["count"] = dst_count + moved
				var leftover := src_count - moved
				src_slots[src_idx] = {} if leftover <= 0 else {"item_id": src_id, "count": leftover}
				return true

	dst_slots[dst_idx] = src.duplicate(true)
	src_slots[src_idx] = dst.duplicate(true)
	return true


static func export_slots(slots: Array[Dictionary], total: int) -> Array:
	var exported: Array = []
	for i in range(total):
		if i < slots.size() and not slots[i].is_empty():
			exported.append({
				"item_id": String(slots[i].get("item_id", "")),
				"count": maxi(1, int(slots[i].get("count", 1))),
			})
		else:
			exported.append({})
	return exported


static func import_slots(
	slots: Array[Dictionary],
	total: int,
	raw_slots: Variant,
	is_valid_item_cb: Callable
) -> void:
	slots.resize(total)
	for i in range(total):
		slots[i] = {}
	if not (raw_slots is Array):
		return
	var arr := raw_slots as Array
	for i in range(mini(total, arr.size())):
		var entry: Variant = arr[i]
		if entry is Dictionary and not (entry as Dictionary).is_empty():
			var d := entry as Dictionary
			var item_id := String(d.get("item_id", ""))
			var count := int(d.get("count", 0))
			if count > 0 and bool(is_valid_item_cb.call(item_id)):
				slots[i] = {"item_id": item_id, "count": count}
