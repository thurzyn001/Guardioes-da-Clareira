class_name InventoryObjectivesTab
extends VBoxContainer
## Inventory quest journal tab with filters (Todos / Ativos / Fixados / Concluídos),
## 1-click sorting (Padrão, A-Z, Z-A, Recentes, Status), pinning to the HUD, and expandable quest cards.

const EMPTY_SCROLL_HEIGHT := 28.0
const MIN_SCROLL_HEIGHT := 30.0
const MAX_SCROLL_HEIGHT := 134.0

signal layout_changed

var _filter_mode: String = "all"
var _sort_mode: String = "default"
var _content_width: float = 284.0
var _active_style: StyleBoxFlat
var _idle_style: StyleBoxFlat
var _sort_active_style: StyleBoxFlat
var _sort_idle_style: StyleBoxFlat
var _card_btn_normal_style: StyleBox
var _card_btn_hover_style: StyleBoxFlat
var _pin_on_style: StyleBoxFlat
var _pin_off_style: StyleBoxFlat

var _chevron_down_tex: Texture2D
var _chevron_right_tex: Texture2D
var _pin_on_tex: Texture2D
var _pin_off_tex: Texture2D

var _filter_all_btn: Button
var _filter_active_btn: Button
var _filter_pinned_btn: Button
var _filter_completed_btn: Button
var _sort_buttons: Dictionary = {} # sort_id -> Button
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _empty_lbl: Label

var _rendered_ids: Array[String] = []
var _card_nodes: Dictionary = {} # obj_id -> PanelContainer
var _card_detail_nodes: Dictionary = {} # obj_id -> VBoxContainer


func setup(content_width: float, active_style: StyleBoxFlat, idle_style: StyleBoxFlat) -> void:
	_content_width = content_width
	_active_style = active_style
	_idle_style = idle_style
	_chevron_down_tex = _build_chevron_icon(true)
	_chevron_right_tex = _build_chevron_icon(false)
	_pin_on_tex = _build_pin_icon(true)
	_pin_off_tex = _build_pin_icon(false)
	_create_local_styles()
	add_theme_constant_override("separation", 4)
	_build_ui()
	_apply_filter_styles()
	_apply_sort_styles()


func get_filter_mode() -> String:
	return _filter_mode


func set_filter_mode(mode: String, objective_hud: ObjectiveHud = null) -> void:
	if mode != "active" and mode != "completed" and mode != "pinned":
		_filter_mode = "all"
	else:
		_filter_mode = mode
	_apply_filter_styles()
	if objective_hud != null:
		objective_hud.refresh()
		refresh_from(objective_hud)


func get_sort_mode() -> String:
	return _sort_mode


func set_sort_mode(mode: String, objective_hud: ObjectiveHud = null) -> void:
	var valid := false
	for opt in ObjectiveHud.SORT_MODES:
		if String(opt["id"]) == mode:
			valid = true
			break
	_sort_mode = mode if valid else "default"
	_apply_sort_styles()
	if objective_hud != null:
		objective_hud.set_sort_mode(_sort_mode)
		refresh_from(objective_hud)


func get_rendered_objective_ids() -> Array[String]:
	return _rendered_ids.duplicate()


func get_card_node(obj_id: String) -> PanelContainer:
	var node: Variant = _card_nodes.get(obj_id, null)
	return node as PanelContainer if node != null and is_instance_valid(node) else null


func is_card_details_visible(obj_id: String) -> bool:
	var det: Variant = _card_detail_nodes.get(obj_id, null)
	if det != null and is_instance_valid(det):
		return (det as Control).visible
	return false


func _create_local_styles() -> void:
	_sort_idle_style = StyleBoxFlat.new()
	_sort_idle_style.bg_color = Color(0.20, 0.14, 0.18, 0.90)
	_sort_idle_style.border_color = Color(0.45, 0.34, 0.37, 0.92)
	_sort_idle_style.set_border_width_all(1)
	_sort_idle_style.set_corner_radius_all(3)
	_sort_idle_style.set_content_margin_all(2)

	_sort_active_style = _sort_idle_style.duplicate() as StyleBoxFlat
	_sort_active_style.bg_color = Color(0.35, 0.25, 0.22, 0.98)
	_sort_active_style.border_color = Color(0.98, 0.82, 0.42, 1.0)

	_card_btn_normal_style = StyleBoxEmpty.new()
	_card_btn_hover_style = StyleBoxFlat.new()
	_card_btn_hover_style.bg_color = Color(1.0, 0.94, 0.78, 0.08)
	_card_btn_hover_style.set_corner_radius_all(2)

	_pin_off_style = StyleBoxFlat.new()
	_pin_off_style.bg_color = Color(0.20, 0.14, 0.18, 0.75)
	_pin_off_style.border_color = Color(0.46, 0.36, 0.38, 0.85)
	_pin_off_style.set_border_width_all(1)
	_pin_off_style.set_corner_radius_all(3)

	_pin_on_style = _pin_off_style.duplicate() as StyleBoxFlat
	_pin_on_style.bg_color = Color(0.42, 0.30, 0.18, 0.96)
	_pin_on_style.border_color = Color(1.0, 0.84, 0.42, 1.0)


func _build_ui() -> void:
	# Row 1: Filters
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 3)
	add_child(filter_row)

	_filter_all_btn = _make_filter_button("Todos", "all")
	filter_row.add_child(_filter_all_btn)

	_filter_active_btn = _make_filter_button("Ativos", "active")
	filter_row.add_child(_filter_active_btn)

	_filter_pinned_btn = _make_filter_button("Fixados", "pinned")
	filter_row.add_child(_filter_pinned_btn)

	_filter_completed_btn = _make_filter_button("Concluídos", "completed")
	filter_row.add_child(_filter_completed_btn)

	# Row 2: Sort buttons aligned across full width
	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 3)
	add_child(sort_row)

	for opt in ObjectiveHud.SORT_MODES:
		var sid := String(opt["id"])
		var slbl := String(opt["label"])
		var sbtn := _make_sort_button(slbl, sid)
		sort_row.add_child(sbtn)
		_sort_buttons[sid] = sbtn

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(_content_width, EMPTY_SCROLL_HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list_box)

	_empty_lbl = Label.new()
	_empty_lbl.custom_minimum_size = Vector2(_content_width - 14.0, 22.0)
	_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_lbl.add_theme_font_size_override("font_size", 7)
	_empty_lbl.add_theme_color_override("font_color", Color(0.80, 0.75, 0.70, 0.88))
	_list_box.add_child(_empty_lbl)


func _make_filter_button(text: String, target_mode: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 15.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 7)
	btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 1.0))
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -4.0)
		set_filter_mode(target_mode, _find_objective_hud())
	)
	return btn


func _make_sort_button(text: String, sort_id: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 14.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 6)
	btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84, 1.0))
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -5.0)
		set_sort_mode(sort_id, _find_objective_hud())
	)
	return btn


func _find_objective_hud() -> ObjectiveHud:
	var tree := get_tree()
	if tree == null:
		return null
	var inv_ui := tree.get_first_node_in_group("inventory_ui")
	if inv_ui and "_objective_hud" in inv_ui:
		return inv_ui.get("_objective_hud") as ObjectiveHud
	return null


func _apply_filter_styles() -> void:
	if _active_style == null or _idle_style == null:
		return
	var pairs := [
		[_filter_all_btn, "all"],
		[_filter_active_btn, "active"],
		[_filter_pinned_btn, "pinned"],
		[_filter_completed_btn, "completed"],
	]
	for pair in pairs:
		var btn: Button = pair[0]
		var mode: String = pair[1]
		if btn:
			var s := _active_style if _filter_mode == mode else _idle_style
			btn.add_theme_stylebox_override("normal", s)
			btn.add_theme_stylebox_override("hover", _active_style)
			btn.add_theme_stylebox_override("pressed", _active_style)


func _apply_sort_styles() -> void:
	if _sort_active_style == null or _sort_idle_style == null:
		return
	for sid in _sort_buttons.keys():
		var btn := _sort_buttons[sid] as Button
		if btn:
			var is_cur := (_sort_mode == String(sid))
			var s := _sort_active_style if is_cur else _sort_idle_style
			btn.add_theme_stylebox_override("normal", s)
			btn.add_theme_stylebox_override("hover", _sort_active_style)
			btn.add_theme_stylebox_override("pressed", _sort_active_style)
			btn.add_theme_color_override(
				"font_color",
				Color(1.0, 0.90, 0.56, 1.0) if is_cur else Color(0.88, 0.84, 0.78, 0.95)
			)


func refresh_from(objective_hud: ObjectiveHud) -> void:
	if objective_hud == null or _list_box == null:
		return

	if _sort_mode != objective_hud.get_sort_mode():
		_sort_mode = objective_hud.get_sort_mode()
		_apply_sort_styles()

	for child in _list_box.get_children():
		if child != _empty_lbl:
			_list_box.remove_child(child)
			child.queue_free()
	_rendered_ids.clear()
	_card_nodes.clear()
	_card_detail_nodes.clear()

	var entries := objective_hud.get_objectives(_filter_mode, _sort_mode)
	_empty_lbl.visible = entries.is_empty()
	if entries.is_empty():
		match _filter_mode:
			"active":
				_empty_lbl.text = "Nenhum objetivo ativo no momento."
			"pinned":
				_empty_lbl.text = "Nenhum objetivo fixado na tela."
			"completed":
				_empty_lbl.text = "Nenhum objetivo concluído ainda."
			_:
				_empty_lbl.text = "Explore a clareira para descobrir objetivos."
		_sync_scroll_height()
		call_deferred("_sync_scroll_height")
		return

	for entry in entries:
		var obj_id := String(entry.get("id", ""))
		_rendered_ids.append(obj_id)
		var card := _build_objective_card(entry, objective_hud)
		_list_box.add_child(card)
		_card_nodes[obj_id] = card

	_sync_scroll_height()
	call_deferred("_sync_scroll_height")


func _sync_scroll_height() -> void:
	if _scroll == null or _list_box == null:
		return
	var desired_h := EMPTY_SCROLL_HEIGHT
	if _empty_lbl == null or not _empty_lbl.visible:
		var natural_h := _list_box.get_combined_minimum_size().y
		desired_h = clampf(natural_h + 4.0, MIN_SCROLL_HEIGHT, MAX_SCROLL_HEIGHT)
	_scroll.custom_minimum_size = Vector2(_content_width, desired_h)
	layout_changed.emit()


func _build_objective_card(entry: Dictionary, objective_hud: ObjectiveHud) -> PanelContainer:
	var obj_id := String(entry.get("id", ""))
	var done := bool(entry.get("done", false))
	var pinned := bool(entry.get("pinned", false))
	var expanded := bool(entry.get("expanded", false))

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	if done:
		sb.bg_color = Color(0.15, 0.21, 0.17, 0.92)
		sb.border_color = Color(0.96, 0.80, 0.40, 0.96) if pinned else Color(0.45, 0.72, 0.48, 0.90)
	elif pinned:
		sb.bg_color = Color(0.26, 0.19, 0.19, 0.95)
		sb.border_color = Color(0.96, 0.80, 0.40, 0.98)
	else:
		sb.bg_color = Color(0.22, 0.16, 0.20, 0.92)
		sb.border_color = Color(0.58, 0.46, 0.42, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(4)
	card.add_theme_stylebox_override("panel", sb)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)

	# Header Row: [Chevron + Status + Title]  [Pin]
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 4)
	col.add_child(hdr_row)

	var header_text := String(entry.get("title", "")) if expanded else String(entry.get("text", ""))
	var header_btn := Button.new()
	header_btn.text = "%s %s" % ["[x]" if done else "[ ]", header_text]
	header_btn.icon = _chevron_down_tex if expanded else _chevron_right_tex
	header_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_btn.custom_minimum_size = Vector2(_content_width - 48.0, 15.0)
	header_btn.focus_mode = Control.FOCUS_NONE
	header_btn.add_theme_font_size_override("font_size", 7)
	header_btn.add_theme_constant_override("h_separation", 4)
	header_btn.add_theme_color_override(
		"font_color",
		Color(0.66, 0.94, 0.64, 1.0) if done else (Color(1.0, 0.95, 0.72, 1.0) if pinned else Color(0.98, 0.93, 0.82, 1.0))
	)
	header_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.88, 1.0))
	header_btn.add_theme_stylebox_override("normal", _card_btn_normal_style)
	header_btn.add_theme_stylebox_override("hover", _card_btn_hover_style)
	header_btn.add_theme_stylebox_override("pressed", _card_btn_hover_style)
	header_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -6.0)
		objective_hud.toggle_objective_expanded(obj_id)
	)
	hdr_row.add_child(header_btn)

	var pin_btn := Button.new()
	pin_btn.icon = _pin_on_tex if pinned else _pin_off_tex
	pin_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pin_btn.custom_minimum_size = Vector2(18.0, 15.0)
	pin_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin_btn.focus_mode = Control.FOCUS_NONE
	pin_btn.tooltip_text = "Desafixar da tela" if pinned else "Fixar na tela"
	pin_btn.add_theme_stylebox_override("normal", _pin_on_style if pinned else _pin_off_style)
	pin_btn.add_theme_stylebox_override("hover", _pin_on_style)
	pin_btn.add_theme_stylebox_override("pressed", _pin_on_style)
	pin_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.06, -4.0)
		objective_hud.toggle_objective_pinned(obj_id)
	)
	hdr_row.add_child(pin_btn)

	# Expandable Body
	var details_box := VBoxContainer.new()
	details_box.visible = expanded
	details_box.add_theme_constant_override("separation", 3)
	col.add_child(details_box)
	_card_detail_nodes[obj_id] = details_box

	if expanded:
		var div := ColorRect.new()
		div.custom_minimum_size = Vector2(0.0, 1.0)
		div.color = Color(0.68, 0.56, 0.48, 0.35)
		details_box.add_child(div)

		var detail := String(entry.get("detail", ""))
		if not detail.is_empty():
			var detail_lbl := Label.new()
			detail_lbl.text = detail
			detail_lbl.custom_minimum_size = Vector2(_content_width - 26.0, 0.0)
			detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail_lbl.add_theme_font_size_override("font_size", 6)
			detail_lbl.add_theme_color_override("font_color", Color(0.88, 0.84, 0.79, 0.94))
			details_box.add_child(detail_lbl)

		var steps: Array = entry.get("steps", []) as Array
		if not steps.is_empty():
			var steps_row := HBoxContainer.new()
			steps_row.add_theme_constant_override("separation", 6)
			details_box.add_child(steps_row)
			for st in steps:
				if not (st is Dictionary):
					continue
				var sd := st as Dictionary
				var st_done := bool(sd.get("done", false))
				var st_lbl := Label.new()
				st_lbl.text = "%s %d/%d" % [String(sd.get("label", "")), int(sd.get("current", 0)), int(sd.get("target", 1))]
				st_lbl.add_theme_font_size_override("font_size", 6)
				st_lbl.add_theme_color_override(
					"font_color",
					Color(0.64, 0.94, 0.62, 1.0) if st_done else Color(0.98, 0.88, 0.62, 1.0)
				)
				steps_row.add_child(st_lbl)

			var ratio := float(entry.get("progress_ratio", -1.0))
			if ratio >= 0.0:
				var bar_bg := ColorRect.new()
				bar_bg.custom_minimum_size = Vector2(0.0, 3.0)
				bar_bg.color = Color(0.14, 0.10, 0.14, 0.88)
				details_box.add_child(bar_bg)

				var bar_fill := ColorRect.new()
				bar_fill.anchor_top = 0.0
				bar_fill.anchor_bottom = 1.0
				bar_fill.anchor_left = 0.0
				bar_fill.anchor_right = clampf(ratio, 0.0, 1.0)
				bar_fill.color = Color(0.54, 0.88, 0.56, 0.96) if done else Color(0.96, 0.80, 0.42, 0.96)
				bar_bg.add_child(bar_fill)

	return card


static func _build_chevron_icon(point_down: bool) -> Texture2D:
	var img := Image.create(7, 7, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := Color(0.96, 0.86, 0.64, 1.0)
	if point_down:
		for x in range(1, 6):
			img.set_pixel(x, 2, col)
		for x in range(2, 5):
			img.set_pixel(x, 3, col)
		img.set_pixel(3, 4, col)
	else:
		for y in range(1, 6):
			img.set_pixel(2, y, col)
		for y in range(2, 5):
			img.set_pixel(3, y, col)
		img.set_pixel(4, 3, col)
	return ImageTexture.create_from_image(img)


static func _build_pin_icon(is_pinned: bool) -> Texture2D:
	var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var head := Color(1.0, 0.85, 0.36, 1.0) if is_pinned else Color(0.68, 0.61, 0.62, 0.85)
	var shine := Color(1.0, 0.96, 0.74, 1.0) if is_pinned else Color(0.80, 0.74, 0.74, 0.85)
	var rim := Color(0.28, 0.18, 0.16, 1.0) if is_pinned else Color(0.26, 0.20, 0.22, 0.85)
	var needle := Color(0.92, 0.94, 0.96, 1.0) if is_pinned else Color(0.62, 0.56, 0.58, 0.80)
	# Pushpin head (top bar & body)
	for x in range(2, 7):
		img.set_pixel(x, 1, head)
		img.set_pixel(x, 4, head)
	for y in range(2, 4):
		for x in range(3, 6):
			img.set_pixel(x, y, head)
	img.set_pixel(3, 1, shine)
	img.set_pixel(3, 2, shine)
	img.set_pixel(2, 4, rim)
	img.set_pixel(6, 4, rim)
	# Pin needle pointing down
	for y in range(5, 8):
		img.set_pixel(4, y, needle)
	return ImageTexture.create_from_image(img)
