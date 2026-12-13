class_name InventorySlotButton
extends Button
## Inventory slot button supporting drag-and-drop item moving.

var slot_index: int = -1
var on_drop_callback: Callable


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not Inventory.is_inventory_open:
		return null
	var slot := Inventory.get_slot(slot_index)
	if slot.is_empty():
		return null

	var data := Inventory.get_item_data(slot.get("item_id", ""))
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

	return {"from_index": slot_index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return Inventory.is_inventory_open and data is Dictionary and data.has("from_index")


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if on_drop_callback.is_valid():
		on_drop_callback.call(int(data["from_index"]), slot_index)
