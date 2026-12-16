class_name InventoryCharacterTab
extends VBoxContainer
## Compact "Você" character equipment panel rendered side-by-side with the inventory grid,
## supporting drag-and-drop between inventory slots and hands, armor, accessories, face, and backpack.

const PLAYER_PORTRAIT := preload("res://assets/sprites/player.png")
const EQ_SLOT_SIZE := Vector2(26, 26)

signal layout_changed

var _on_rich_drop: Callable = Callable()
var _slot_buttons: Dictionary = {}
var _main_hand_icon: TextureRect
var _main_hand_slot: PanelContainer
var _status_panel: PanelContainer
var _status_lbl: Label
var _last_status_text: String = ""
var _style_normal: StyleBoxFlat
var _style_hover: StyleBoxFlat
var _style_backpack: StyleBoxFlat


func setup(on_rich_drop: Callable) -> void:
	_on_rich_drop = on_rich_drop
	add_theme_constant_override("separation", 4)
	_create_styles()
	_build_ui()
	refresh()


func get_last_status_text() -> String:
	return _last_status_text


func show_feedback(text: String, is_error: bool = false) -> void:
	_last_status_text = text
	if _status_panel and _status_lbl:
		_status_lbl.text = text
		_status_lbl.add_theme_color_override(
			"font_color",
			Color(1.0, 0.58, 0.52, 1.0) if is_error else Color(0.64, 0.94, 0.62, 1.0)
		)
		_status_panel.visible = not text.is_empty()
		layout_changed.emit()


func clear_feedback() -> void:
	var was_visible := _status_panel != null and _status_panel.visible
	_last_status_text = ""
	if _status_panel:
		_status_panel.visible = false
	if was_visible:
		layout_changed.emit()


func _create_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.22, 0.16, 0.20, 0.88)
	_style_normal.border_color = Color(0.50, 0.37, 0.39, 1.0)
	_style_normal.set_border_width_all(1)
	_style_normal.set_corner_radius_all(3)

	_style_hover = _style_normal.duplicate()
	_style_hover.bg_color = Color(0.34, 0.24, 0.27, 0.95)
	_style_hover.border_color = Color(1.0, 0.85, 0.45, 1.0)
	_style_hover.set_border_width_all(2)

	_style_backpack = _style_normal.duplicate()
	_style_backpack.bg_color = Color(0.27, 0.19, 0.17, 0.92)
	_style_backpack.border_color = Color(0.86, 0.70, 0.46, 1.0)


func _build_ui() -> void:
	var title := Label.new()
	title.text = "Você"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 8)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56, 1.0))
	add_child(title)

	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 6)
	add_child(body)

	# Left column: Armaduras (Cabeça, Peito, Pernas, Pés)
	var armor_col := VBoxContainer.new()
	armor_col.add_theme_constant_override("separation", 3)
	body.add_child(armor_col)
	armor_col.add_child(_make_labeled_eq_slot("head", "Cab."))
	armor_col.add_child(_make_labeled_eq_slot("chest", "Peito"))
	armor_col.add_child(_make_labeled_eq_slot("legs", "Pern."))
	armor_col.add_child(_make_labeled_eq_slot("feet", "Pés"))

	# Center column: Portrait + Hands + Backpack slot
	var center_col := VBoxContainer.new()
	center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center_col.add_theme_constant_override("separation", 4)
	body.add_child(center_col)

	var portrait_box := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.14, 0.10, 0.14, 0.86)
	psb.border_color = Color(0.72, 0.58, 0.48, 0.95)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(4)
	psb.set_content_margin_all(5)
	portrait_box.add_theme_stylebox_override("panel", psb)
	center_col.add_child(portrait_box)

	var portrait := TextureRect.new()
	portrait.texture = PLAYER_PORTRAIT
	portrait.custom_minimum_size = Vector2(36, 36)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_box.add_child(portrait)

	var hands_row := HBoxContainer.new()
	hands_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hands_row.add_theme_constant_override("separation", 4)
	center_col.add_child(hands_row)
	hands_row.add_child(_make_main_hand_slot())
	hands_row.add_child(_make_labeled_eq_slot("off_hand", "Esq."))

	var bp_center := CenterContainer.new()
	center_col.add_child(bp_center)
	bp_center.add_child(_make_labeled_eq_slot("backpack", "Mochila", true))

	# Right column: Face & Acessórios
	var acc_col := VBoxContainer.new()
	acc_col.add_theme_constant_override("separation", 3)
	body.add_child(acc_col)
	acc_col.add_child(_make_labeled_eq_slot("face", "Face"))
	acc_col.add_child(_make_labeled_eq_slot("neck", "Colar"))
	acc_col.add_child(_make_labeled_eq_slot("ring_1", "Anel 1"))
	acc_col.add_child(_make_labeled_eq_slot("ring_2", "Anel 2"))

	# Hidden unless an action/error occurs
	_status_panel = PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.12, 0.08, 0.12, 0.84)
	ssb.border_color = Color(0.60, 0.42, 0.42, 0.92)
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(3)
	ssb.set_content_margin_all(3)
	_status_panel.add_theme_stylebox_override("panel", ssb)
	_status_panel.visible = false
	add_child(_status_panel)

	_status_lbl = Label.new()
	_status_lbl.custom_minimum_size = Vector2(126, 0)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 6)
	_status_panel.add_child(_status_lbl)


func _make_main_hand_slot() -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_theme_constant_override("separation", 1)

	var lbl := Label.new()
	lbl.text = "Dir."
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 6)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.72, 0.92))
	wrap.add_child(lbl)

	_main_hand_slot = PanelContainer.new()
	_main_hand_slot.custom_minimum_size = EQ_SLOT_SIZE
	_main_hand_slot.add_theme_stylebox_override("panel", _style_normal)
	_main_hand_slot.tooltip_text = "Mão Principal"
	wrap.add_child(_main_hand_slot)

	var center := CenterContainer.new()
	_main_hand_slot.add_child(center)

	_main_hand_icon = TextureRect.new()
	_main_hand_icon.custom_minimum_size = Vector2(16, 16)
	_main_hand_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_main_hand_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_main_hand_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	center.add_child(_main_hand_icon)
	return wrap


func _make_labeled_eq_slot(slot_key: String, short_label: String, is_backpack: bool = false) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	wrap.add_theme_constant_override("separation", 1)

	var lbl := Label.new()
	lbl.text = short_label
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 6)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56, 1.0) if is_backpack else Color(0.86, 0.80, 0.72, 0.92))
	wrap.add_child(lbl)

	var btn := InventorySlotButton.new()
	btn.slot_kind = "equipment"
	btn.slot_key = slot_key
	btn.custom_minimum_size = EQ_SLOT_SIZE
	btn.focus_mode = Control.FOCUS_NONE
	btn.on_rich_drop_callback = _on_rich_drop
	btn.pressed.connect(_on_equipment_slot_clicked.bind(slot_key))

	var base_style := _style_backpack if is_backpack else _style_normal
	btn.add_theme_stylebox_override("normal", base_style)
	btn.add_theme_stylebox_override("hover", _style_hover)
	btn.add_theme_stylebox_override("pressed", _style_hover)

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.offset_left = -8
	icon.offset_top = -8
	icon.offset_right = 8
	icon.offset_bottom = 8
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(icon)

	wrap.add_child(btn)
	_slot_buttons[slot_key] = btn
	return wrap


func _on_equipment_slot_clicked(slot_key: String) -> void:
	if slot_key == "backpack":
		toggle_backpack()
		return
	var cur := Inventory.get_equipment_item_id(slot_key)
	if not cur.is_empty():
		var res := Inventory.unequip_to_inventory_slot(slot_key, -1)
		if bool(res.get("ok", false)):
			clear_feedback()
			AudioManager.play_sfx("inv_move", 0.05, -4.0)
		else:
			show_feedback(String(res.get("reason", "")), true)
			AudioManager.play_sfx("clink_immune", 0.08, -5.0)
		refresh()


func toggle_backpack() -> Dictionary:
	var res: Dictionary
	if Inventory.has_backpack_equipped():
		res = Inventory.unequip_backpack()
	else:
		res = Inventory.equip_backpack_from_inventory()

	if bool(res.get("ok", false)):
		clear_feedback()
		AudioManager.play_sfx("inv_open", 0.06, -3.0)
	else:
		show_feedback(String(res.get("reason", "")), true)
		AudioManager.play_sfx("clink_immune", 0.08, -5.0)
	refresh()
	return res


func refresh() -> void:
	if _main_hand_icon:
		var main_item := Inventory.get_equipped_item()
		_main_hand_icon.texture = main_item.icon if main_item else null
		if _main_hand_slot:
			_main_hand_slot.tooltip_text = main_item.display_name if main_item else "Mão Principal"

	for slot_key in _slot_buttons.keys():
		var btn := _slot_buttons[slot_key] as InventorySlotButton
		var icon := btn.get_node("Icon") as TextureRect
		var data := Inventory.get_equipment_item_data(String(slot_key))
		icon.texture = data.icon if data else null
		btn.tooltip_text = data.display_name if data else String(slot_key)
