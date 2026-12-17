class_name InventoryImportantTab
extends VBoxContainer
## Inventory "Importantes" tab displaying collected letters, key items, and relics with adaptive height.

signal layout_changed
signal reread_requested(entry_id: String)

const EMPTY_SCROLL_HEIGHT := 30.0
const MAX_SCROLL_HEIGHT := 96.0
const DEFAULT_LETTER_ICON := preload("res://assets/sprites/lore_letter.png")

var selected_id: String = ""

var _content_width: float = 264.0
var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat

var _summary_lbl: Label
var _scroll: ScrollContainer
var _list: VBoxContainer
var _empty_lbl: Label
var _detail_box: PanelContainer
var _detail_title: Label
var _detail_sub: Label
var _reread_btn: Button


func setup(content_width: float, style_normal: StyleBoxFlat, style_selected: StyleBoxFlat) -> void:
	_content_width = content_width
	_style_normal = style_normal
	_style_selected = style_selected
	add_theme_constant_override("separation", 4)

	_summary_lbl = Label.new()
	_summary_lbl.add_theme_font_size_override("font_size", 7)
	_summary_lbl.add_theme_color_override("font_color", Color(0.88, 0.80, 0.68, 0.95))
	add_child(_summary_lbl)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(_content_width, EMPTY_SCROLL_HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list)

	_empty_lbl = Label.new()
	_empty_lbl.text = "Nenhum item importante guardado ainda.\nLeia as cartas pela clareira para guardá-las aqui."
	_empty_lbl.custom_minimum_size = Vector2(_content_width - 14.0, 24.0)
	_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_lbl.add_theme_font_size_override("font_size", 7)
	_empty_lbl.add_theme_color_override("font_color", Color(0.80, 0.75, 0.70, 0.88))
	_list.add_child(_empty_lbl)

	_detail_box = PanelContainer.new()
	var imp_sb := StyleBoxFlat.new()
	imp_sb.bg_color = Color(0.14, 0.10, 0.13, 0.88)
	imp_sb.border_color = Color(0.49, 0.36, 0.38, 0.95)
	imp_sb.set_border_width_all(1)
	imp_sb.set_corner_radius_all(3)
	imp_sb.set_content_margin_all(5)
	_detail_box.add_theme_stylebox_override("panel", imp_sb)
	_detail_box.visible = false
	add_child(_detail_box)

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 6)
	_detail_box.add_child(detail_row)

	var detail_text := VBoxContainer.new()
	detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_text.add_theme_constant_override("separation", 1)
	detail_row.add_child(detail_text)

	_detail_title = Label.new()
	_detail_title.clip_text = true
	_detail_title.add_theme_font_size_override("font_size", 8)
	_detail_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55, 1.0))
	detail_text.add_child(_detail_title)

	_detail_sub = Label.new()
	_detail_sub.custom_minimum_size = Vector2(_content_width - 76.0, 0)
	_detail_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_sub.add_theme_font_size_override("font_size", 7)
	_detail_sub.add_theme_color_override("font_color", Color(0.90, 0.86, 0.80, 0.95))
	detail_text.add_child(_detail_sub)

	_reread_btn = SettingsPanels.make_button("Reler", func() -> void:
		if not selected_id.is_empty():
			reread_requested.emit(selected_id)
	, 54.0, 18.0, 8)
	_reread_btn.focus_mode = Control.FOCUS_NONE
	_reread_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	detail_row.add_child(_reread_btn)


func refresh() -> void:
	var items := Inventory.get_important_items()
	var letter_count := Inventory.get_important_item_count("letter")
	if _summary_lbl:
		_summary_lbl.text = "Cartas e Itens-Chave  •  %d cartas guardadas" % letter_count

	if _list == null:
		return

	for child in _list.get_children():
		if child != _empty_lbl:
			_list.remove_child(child)
			child.queue_free()

	_empty_lbl.visible = items.is_empty()
	if items.is_empty():
		selected_id = ""
		if _scroll:
			_scroll.custom_minimum_size = Vector2(_content_width, EMPTY_SCROLL_HEIGHT)
		if _detail_box:
			_detail_box.visible = false
		_update_detail(null)
		layout_changed.emit()
		return

	var has_selected := false
	for item in items:
		if String(item.get("id", "")) == selected_id:
			has_selected = true
			break
	if not has_selected:
		selected_id = String(items[0].get("id", ""))

	for item in items:
		_list.add_child(_create_row(item))

	if _scroll:
		var desired_h := clampf(float(items.size()) * 23.0 + 4.0, 26.0, MAX_SCROLL_HEIGHT)
		_scroll.custom_minimum_size = Vector2(_content_width, desired_h)
	if _detail_box:
		_detail_box.visible = true
	_update_detail(Inventory.get_important_item(selected_id))
	layout_changed.emit()


func _create_row(entry: Dictionary) -> Button:
	var entry_id := String(entry.get("id", ""))
	var is_sel := entry_id == selected_id
	var is_readable := bool(entry.get("readable", false))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0.0, 20.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	var sb := _style_selected if is_sel else _style_normal
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", _style_selected)
	btn.add_theme_stylebox_override("pressed", _style_selected)
	btn.pressed.connect(_on_row_pressed.bind(entry_id))

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 4
	hbox.offset_right = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 5)
	btn.add_child(hbox)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(14, 14)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_path := String(entry.get("icon_path", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	else:
		var item_data := Inventory.get_item_data(String(entry.get("item_id", "")))
		icon.texture = item_data.icon if item_data and item_data.icon else DEFAULT_LETTER_ICON
	hbox.add_child(icon)

	var title_lbl := Label.new()
	title_lbl.text = String(entry.get("title", "Item"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 8)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 1.0))
	hbox.add_child(title_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = "Ler >" if is_readable else "Chave"
	tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.add_theme_font_size_override("font_size", 7)
	tag_lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.87, 0.48, 1.0) if is_readable else Color(0.75, 0.84, 0.92, 0.95)
	)
	hbox.add_child(tag_lbl)

	return btn


func _on_row_pressed(entry_id: String) -> void:
	var already_selected := selected_id == entry_id
	selected_id = entry_id
	AudioManager.play_sfx("inv_move", 0.05, -4.0)
	refresh()
	if already_selected:
		var entry := Inventory.get_important_item(entry_id)
		if bool(entry.get("readable", false)):
			reread_requested.emit(entry_id)


func _update_detail(entry: Variant) -> void:
	if not (entry is Dictionary) or (entry as Dictionary).is_empty():
		_detail_title.text = "Nenhum item selecionado"
		_detail_sub.text = "Cartas e relíquias encontradas aparecem aqui."
		_reread_btn.visible = false
		return

	var d := entry as Dictionary
	_detail_title.text = String(d.get("title", "Item Importante"))
	var sub := String(d.get("subtitle", ""))
	if sub.is_empty():
		sub = String(d.get("body", ""))
	_detail_sub.text = sub
	var can_read := bool(d.get("readable", false))
	_reread_btn.visible = can_read
	_reread_btn.text = "Reler" if String(d.get("category", "")) == "letter" else "Ler"
