class_name InventorySlotButton
extends Button
## Universal slot button supporting drag-and-drop across inventory, equipment ("Você"), and chests.

var slot_index: int = -1
var slot_kind: String = "inventory" # "inventory", "equipment", "chest"
var slot_key: String = ""           # equipment slot key when slot_kind == "equipment"
var can_drag_callable: Callable = Callable()
var get_drag_item_callable: Callable = Callable()
var on_drop_callback: Callable = Callable()
var on_rich_drop_callback: Callable = Callable()


func _get_drag_data(_at_position: Vector2) -> Variant:
	if can_drag_callable.is_valid():
		if not bool(can_drag_callable.call()):
			return null
	elif not Inventory.is_inventory_open:
		return null

	var item_id := ""
	if get_drag_item_callable.is_valid():
		item_id = String(get_drag_item_callable.call())
	elif slot_kind == "inventory":
		var slot := Inventory.get_slot(slot_index)
		if slot.is_empty():
			return null
		item_id = String(slot.get("item_id", ""))
	elif slot_kind == "equipment":
		item_id = Inventory.get_equipment_item_id(slot_key)

	if item_id.is_empty():
		return null

	var data := Inventory.get_item_data(item_id)
	if data and data.icon:
		var preview := Control.new()
		var tex := TextureRect.new()
		tex.texture = data.icon
		tex.custom_minimum_size = Vector2(16, 16)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tex.position = Vector2(-8, -8)
		preview.add_child(tex)
		set_drag_preview(preview)

	return {
		"source_kind": slot_kind,
		"from_index": slot_index,
		"from_key": slot_key,
		"item_id": item_id,
	}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	if can_drag_callable.is_valid():
		if not bool(can_drag_callable.call()):
			return false
	elif not Inventory.is_inventory_open:
		return false
	return data.has("from_index") or data.has("from_key")


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	if on_rich_drop_callback.is_valid():
		on_rich_drop_callback.call(data, {
			"target_kind": slot_kind,
			"to_index": slot_index,
			"to_key": slot_key,
		})
		return
	if on_drop_callback.is_valid() and String(data.get("source_kind", "inventory")) == "inventory":
		on_drop_callback.call(int(data["from_index"]), slot_index)
