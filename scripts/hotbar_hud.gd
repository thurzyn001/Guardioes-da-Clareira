class_name HotbarHud
extends VBoxContainer
## Bottom-center HUD hotbar strip displaying the equipped item name and quick-select slots 1..6.

const HOTBAR_SLOT_SIZE := Vector2(24, 24)

var buttons: Array[InventorySlotButton] = []
var equipped_label: Label
var hotbar_box: HBoxContainer


func setup(
	on_pressed: Callable,
	on_hovered: Callable,
	on_drop: Callable,
	on_rich_drop: Callable
) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -46
	offset_bottom = -6
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)

	equipped_label = Label.new()
	equipped_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	equipped_label.add_theme_font_size_override("font_size", 8)
	equipped_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88, 1.0))
	equipped_label.add_theme_color_override("font_outline_color", Color(0.22, 0.14, 0.18, 0.95))
	equipped_label.add_theme_constant_override("outline_size", 1)
	add_child(equipped_label)

	var hotbar_center := CenterContainer.new()
	hotbar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hotbar_center)

	var hotbar_panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.18, 0.12, 0.16, 0.88)
	sb.border_color = Color(0.55, 0.41, 0.42, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	hotbar_panel.add_theme_stylebox_override("panel", sb)
	hotbar_center.add_child(hotbar_panel)

	hotbar_box = HBoxContainer.new()
	hotbar_box.add_theme_constant_override("separation", 3)
	hotbar_panel.add_child(hotbar_box)

	for i in range(Inventory.HOTBAR_SIZE):
		var btn := _create_hotbar_button(i, on_pressed, on_hovered, on_drop, on_rich_drop)
		hotbar_box.add_child(btn)
		buttons.append(btn)


func _create_hotbar_button(
	slot_index: int,
	on_pressed: Callable,
	on_hovered: Callable,
	on_drop: Callable,
	on_rich_drop: Callable
) -> InventorySlotButton:
	var btn := InventorySlotButton.new()
	btn.slot_index = slot_index
	btn.slot_kind = "inventory"
	btn.on_drop_callback = on_drop
	btn.on_rich_drop_callback = on_rich_drop
	btn.custom_minimum_size = HOTBAR_SLOT_SIZE
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(on_pressed.bind(slot_index, true))
	btn.mouse_entered.connect(on_hovered.bind(slot_index))

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.offset_left = -8
	icon.offset_top = -8
	icon.offset_right = 8
	icon.offset_bottom = 8
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(icon)

	var count_lbl := Label.new()
	count_lbl.name = "Count"
	count_lbl.position = Vector2(2, 13)
	count_lbl.size = Vector2(20, 10)
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_lbl.add_theme_font_size_override("font_size", 7)
	count_lbl.add_theme_color_override("font_color", Color.WHITE)
	count_lbl.add_theme_color_override("font_outline_color", Color(0.15, 0.1, 0.12, 1.0))
	count_lbl.add_theme_constant_override("outline_size", 1)
	btn.add_child(count_lbl)

	var key_lbl := Label.new()
	key_lbl.text = str(slot_index + 1)
	key_lbl.position = Vector2(2, 1)
	key_lbl.add_theme_font_size_override("font_size", 6)
	key_lbl.add_theme_color_override("font_color", Color(0.85, 0.8, 0.75, 0.8))
	btn.add_child(key_lbl)

	return btn


func refresh(move_source_index: int, update_slot_cb: Callable) -> void:
	for i in range(Inventory.HOTBAR_SIZE):
		if i < buttons.size():
			update_slot_cb.call(buttons[i], i, i == Inventory.selected_hotbar_index, i == move_source_index)
	var equipped := Inventory.get_equipped_item()
	if equipped_label:
		equipped_label.text = equipped.display_name if equipped else "Mão livre"
