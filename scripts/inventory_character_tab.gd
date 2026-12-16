class_name InventoryCharacterTab
extends VBoxContainer
## "Você" character sheet tab displaying hands, armor, accessories/face, and removable backpack slot.

const PLAYER_PORTRAIT := preload("res://assets/sprites/player.png")

var _content_width: float = 376.0
var _slot_widgets: Dictionary = {}
var _backpack_btn: Button
var _capacity_lbl: Label
var _status_lbl: Label
var _last_status_text: String = "Equipamentos, mãos e mochila do personagem."
var _last_status_color: Color = Color(0.88, 0.82, 0.72, 0.95)


func setup(content_width: float) -> void:
	_content_width = content_width
	add_theme_constant_override("separation", 4)
	_build_ui()
	refresh()


func get_last_status_text() -> String:
	return _last_status_text


func _build_ui() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 6)
	add_child(columns)

	# Left Column: Armaduras
	var armor_col := VBoxContainer.new()
	armor_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armor_col.add_theme_constant_override("separation", 3)
	columns.add_child(armor_col)
	armor_col.add_child(_make_section_header("Armaduras"))
	armor_col.add_child(_make_equip_row("head", "Cabeça"))
	armor_col.add_child(_make_equip_row("chest", "Peito"))
	armor_col.add_child(_make_equip_row("legs", "Pernas"))
	armor_col.add_child(_make_equip_row("feet", "Pés"))

	# Center Column: Character Portrait + Hands + Removable Backpack
	var center_col := VBoxContainer.new()
	center_col.custom_minimum_size = Vector2(132, 0)
	center_col.add_theme_constant_override("separation", 3)
	columns.add_child(center_col)

	var portrait_panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.14, 0.10, 0.14, 0.84)
	psb.border_color = Color(0.72, 0.58, 0.48, 0.95)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(4)
	psb.set_content_margin_all(4)
	portrait_panel.add_theme_stylebox_override("panel", psb)
	center_col.add_child(portrait_panel)

	var portrait_row := HBoxContainer.new()
	portrait_row.alignment = BoxContainer.ALIGNMENT_CENTER
	portrait_row.add_theme_constant_override("separation", 6)
	portrait_panel.add_child(portrait_row)

	var portrait := TextureRect.new()
	portrait.texture = PLAYER_PORTRAIT
	portrait.custom_minimum_size = Vector2(28, 28)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_row.add_child(portrait)

	var bio_col := VBoxContainer.new()
	bio_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bio_col.add_theme_constant_override("separation", 1)
	portrait_row.add_child(bio_col)

	var name_lbl := Label.new()
	name_lbl.text = "Você"
	name_lbl.add_theme_font_size_override("font_size", 8)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56, 1.0))
	bio_col.add_child(name_lbl)

	_capacity_lbl = Label.new()
	_capacity_lbl.add_theme_font_size_override("font_size", 6)
	_capacity_lbl.add_theme_color_override("font_color", Color(0.88, 0.84, 0.78, 0.95))
	bio_col.add_child(_capacity_lbl)

	center_col.add_child(_make_section_header("Mãos e Mochila"))
	center_col.add_child(_make_equip_row("main_hand", "Mão Dir."))
	center_col.add_child(_make_equip_row("off_hand", "Mão Esq."))
	center_col.add_child(_make_backpack_row())

	# Right Column: Face & Acessórios
	var acc_col := VBoxContainer.new()
	acc_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acc_col.add_theme_constant_override("separation", 3)
	columns.add_child(acc_col)
	acc_col.add_child(_make_section_header("Acessórios"))
	acc_col.add_child(_make_equip_row("face", "Face"))
	acc_col.add_child(_make_equip_row("neck", "Colar"))
	acc_col.add_child(_make_equip_row("ring_1", "Anel 1"))
	acc_col.add_child(_make_equip_row("ring_2", "Anel 2"))

	var status_panel := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.12, 0.08, 0.12, 0.78)
	ssb.border_color = Color(0.49, 0.37, 0.39, 0.90)
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(3)
	ssb.set_content_margin_all(4)
	status_panel.add_theme_stylebox_override("panel", ssb)
	add_child(status_panel)

	_status_lbl = Label.new()
	_status_lbl.text = _last_status_text
	_status_lbl.custom_minimum_size = Vector2(_content_width - 14.0, 12)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 7)
	_status_lbl.add_theme_color_override("font_color", _last_status_color)
	status_panel.add_child(_status_lbl)


func _make_section_header(title: String) -> Label:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 7)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56, 1.0))
	return lbl


func _make_equip_row(slot_key: String, label_text: String) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.14, 0.18, 0.82)
	sb.border_color = Color(0.49, 0.37, 0.39, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(3)
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	card.add_child(row)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(14, 14)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon_rect)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 0)
	row.add_child(text_col)

	var slot_lbl := Label.new()
	slot_lbl.text = label_text
	slot_lbl.add_theme_font_size_override("font_size", 6)
	slot_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 0.72, 0.90))
	text_col.add_child(slot_lbl)

	var val_lbl := Label.new()
	val_lbl.clip_text = true
	val_lbl.add_theme_font_size_override("font_size", 7)
	val_lbl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.88, 1.0))
	text_col.add_child(val_lbl)

	_slot_widgets[slot_key] = {"icon": icon_rect, "value": val_lbl}
	return card


func _make_backpack_row() -> PanelContainer:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.17, 0.16, 0.88)
	sb.border_color = Color(0.84, 0.68, 0.46, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(3)
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	card.add_child(row)

	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(14, 14)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon_rect)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 0)
	row.add_child(text_col)

	var slot_lbl := Label.new()
	slot_lbl.text = "Mochila"
	slot_lbl.add_theme_font_size_override("font_size", 6)
	slot_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56, 1.0))
	text_col.add_child(slot_lbl)

	var val_lbl := Label.new()
	val_lbl.clip_text = true
	val_lbl.add_theme_font_size_override("font_size", 6)
	val_lbl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.88, 1.0))
	text_col.add_child(val_lbl)

	_backpack_btn = SettingsPanels.make_button("Tirar", toggle_backpack, 38.0, 16.0, 6)
	_backpack_btn.focus_mode = Control.FOCUS_NONE
	_backpack_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_backpack_btn)

	_slot_widgets["backpack"] = {"icon": icon_rect, "value": val_lbl}
	return card


func toggle_backpack() -> Dictionary:
	var res: Dictionary
	if Inventory.has_backpack_equipped():
		res = Inventory.unequip_backpack()
	else:
		res = Inventory.equip_backpack_from_inventory()

	_last_status_text = String(res.get("reason", ""))
	if bool(res.get("ok", false)):
		_last_status_color = Color(0.62, 0.94, 0.60, 1.0)
		AudioManager.play_sfx("inv_open", 0.06, -3.0)
	else:
		_last_status_color = Color(1.0, 0.58, 0.52, 1.0)
		AudioManager.play_sfx("clink_immune", 0.08, -5.0)
	refresh()
	return res


func refresh() -> void:
	if _slot_widgets.is_empty():
		return

	var main_item := Inventory.get_equipped_item()
	_apply_widget("main_hand", main_item, "Mão livre")

	for eq_key in Inventory.EQUIPMENT_SLOTS:
		var item_data := Inventory.get_equipment_item_data(eq_key)
		_apply_widget(eq_key, item_data, "Vazio")

	var has_bp := Inventory.has_backpack_equipped()
	var active_slots := Inventory.get_active_slot_count()
	if _capacity_lbl:
		_capacity_lbl.text = "%d slots • %s" % [active_slots, "3 fileiras" if has_bp else "1 fileira"]
	if _backpack_btn:
		_backpack_btn.text = "Tirar" if has_bp else "Equipar"
		_backpack_btn.disabled = (not has_bp) and Inventory.get_item_count("watcher_backpack") <= 0

	if _status_lbl:
		_status_lbl.text = _last_status_text
		_status_lbl.add_theme_color_override("font_color", _last_status_color)


func _apply_widget(slot_key: String, data: ItemData, empty_text: String) -> void:
	if not _slot_widgets.has(slot_key):
		return
	var w: Dictionary = _slot_widgets[slot_key]
	var icon_rect := w["icon"] as TextureRect
	var val_lbl := w["value"] as Label
	if data != null:
		icon_rect.texture = data.icon
		val_lbl.text = data.display_name
		val_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82, 1.0))
	else:
		icon_rect.texture = null
		val_lbl.text = empty_text
		val_lbl.add_theme_color_override("font_color", Color(0.72, 0.67, 0.64, 0.85))
