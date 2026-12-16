class_name SaveSlotsPanel
extends PanelContainer
## Cozy, content-adaptive save list panel: shows saved games with creation
## date/time, Continue, inline Rename, and inline Delete confirmation.

signal save_selected(save_id: String)
signal back_requested

const SettingsPanelsScript := preload("res://scripts/settings_panels.gd")

const PANEL_CONTENT_WIDTH := 326.0
const ROW_ESTIMATED_HEIGHT := 36.0
const EMPTY_SCROLL_HEIGHT := 24.0
const MAX_SCROLL_HEIGHT := 156.0

var _close_button: Button
var _scroll: ScrollContainer
var _list_box: VBoxContainer

var _editing_save_id: String = ""
var _confirm_delete_id: String = ""
var _active_rename_input: LineEdit = null


func _ready() -> void:
	name = "SaveSlotsPanel"
	_apply_panel_style()
	_build_ui()
	if SaveManager and not SaveManager.saves_changed.is_connected(refresh):
		SaveManager.saves_changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if SaveManager and SaveManager.saves_changed.is_connected(refresh):
		SaveManager.saves_changed.disconnect(refresh)


func _apply_panel_style() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.11, 0.15, 0.92)
	sb.border_color = Color(0.86, 0.72, 0.56, 0.96)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(7)
	add_theme_stylebox_override("panel", sb)


static func style_line_edit(le: LineEdit) -> void:
	le.add_theme_font_size_override("font_size", 8)
	le.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))
	le.add_theme_color_override("font_placeholder_color", Color(0.75, 0.67, 0.63, 0.80))
	le.add_theme_color_override("caret_color", Color(1.0, 0.88, 0.52, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.10, 0.14, 0.98)
	normal.border_color = Color(0.58, 0.45, 0.44, 1.0)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.set_content_margin_all(3)

	var focused := normal.duplicate()
	focused.border_color = Color(1.0, 0.85, 0.45, 1.0)
	focused.set_border_width_all(2)

	le.add_theme_stylebox_override("normal", normal)
	le.add_theme_stylebox_override("focus", focused)


static func make_accent_button(label_text: String, callback: Callable, width: float, accent: String = "default") -> Button:
	var btn := SettingsPanelsScript.make_button(label_text, callback, width, 18.0, 8)
	if accent == "play":
		var n := StyleBoxFlat.new()
		n.bg_color = Color(0.24, 0.36, 0.24, 1.0)
		n.border_color = Color(0.56, 0.80, 0.50, 1.0)
		n.set_border_width_all(1)
		n.set_corner_radius_all(4)
		var h := n.duplicate()
		h.bg_color = Color(0.32, 0.48, 0.30, 1.0)
		h.border_color = Color(1.0, 0.88, 0.50, 1.0)
		h.set_border_width_all(2)
		btn.add_theme_stylebox_override("normal", n)
		btn.add_theme_stylebox_override("hover", h)
		btn.add_theme_stylebox_override("focus", h)
		btn.add_theme_stylebox_override("pressed", h)
	elif accent == "danger":
		var n := StyleBoxFlat.new()
		n.bg_color = Color(0.36, 0.18, 0.20, 1.0)
		n.border_color = Color(0.76, 0.40, 0.40, 1.0)
		n.set_border_width_all(1)
		n.set_corner_radius_all(4)
		var h := n.duplicate()
		h.bg_color = Color(0.50, 0.22, 0.24, 1.0)
		h.border_color = Color(1.0, 0.56, 0.50, 1.0)
		h.set_border_width_all(2)
		btn.add_theme_stylebox_override("normal", n)
		btn.add_theme_stylebox_override("hover", h)
		btn.add_theme_stylebox_override("focus", h)
		btn.add_theme_stylebox_override("pressed", h)
	return btn


func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(PANEL_CONTENT_WIDTH, 0.0)
	vbox.add_theme_constant_override("separation", 5)
	add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 4)
	vbox.add_child(header_row)

	var title := Label.new()
	title.text = "Saves"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
	header_row.add_child(title)

	_close_button = SettingsPanelsScript.make_button("X", _on_back_pressed, 18.0, 16.0, 8)
	header_row.add_child(_close_button)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(PANEL_CONTENT_WIDTH, EMPTY_SCROLL_HEIGHT)
	vbox.add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_box)


func has_active_inline_edit() -> bool:
	return not _editing_save_id.is_empty() or not _confirm_delete_id.is_empty()


func cancel_inline_edit() -> void:
	if not has_active_inline_edit():
		return
	_editing_save_id = ""
	_confirm_delete_id = ""
	_active_rename_input = null
	refresh()


func focus_primary_control() -> void:
	SettingsPanelsScript.focus_first_button(_list_box)
	if get_viewport() and get_viewport().gui_get_focus_owner() == null and _close_button:
		_close_button.grab_focus()


func refresh() -> void:
	if _list_box == null:
		return
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	_active_rename_input = null

	var saves: Array[Dictionary] = SaveManager.list_saves() if SaveManager else []
	if saves.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nenhum save encontrado."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 8)
		empty_lbl.add_theme_color_override("font_color", Color(0.82, 0.75, 0.70, 0.90))
		_list_box.add_child(empty_lbl)
		_scroll.custom_minimum_size = Vector2(PANEL_CONTENT_WIDTH, EMPTY_SCROLL_HEIGHT)
	else:
		for meta in saves:
			_list_box.add_child(_build_save_card(meta))
		var desired_h := float(saves.size()) * ROW_ESTIMATED_HEIGHT + float(maxi(0, saves.size() - 1)) * 4.0 + 2.0
		_scroll.custom_minimum_size = Vector2(PANEL_CONTENT_WIDTH, clampf(desired_h, ROW_ESTIMATED_HEIGHT, MAX_SCROLL_HEIGHT))

	reset_size()
	reset_size.call_deferred()
	if _active_rename_input and is_instance_valid(_active_rename_input):
		_active_rename_input.grab_focus()
		_active_rename_input.caret_column = _active_rename_input.text.length()


func _build_save_card(meta: Dictionary) -> PanelContainer:
	var save_id := String(meta.get("id", ""))
	var save_name := String(meta.get("name", "Aventura"))
	var created_display := String(meta.get("created_display", ""))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.17, 0.22, 0.95)
	sb.border_color = Color(0.58, 0.45, 0.44, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(5)
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	card.add_child(row)

	if _editing_save_id == save_id:
		var edit_input := LineEdit.new()
		edit_input.text = save_name
		edit_input.max_length = SaveManager.MAX_NAME_LENGTH if SaveManager else 28
		edit_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit_input.custom_minimum_size = Vector2(0.0, 18.0)
		style_line_edit(edit_input)
		edit_input.text_submitted.connect(func(new_text: String) -> void: _commit_rename(save_id, new_text))
		row.add_child(edit_input)
		_active_rename_input = edit_input

		row.add_child(make_accent_button("Salvar", func() -> void: _commit_rename(save_id, edit_input.text), 44.0, "play"))
		row.add_child(make_accent_button("Cancelar", cancel_inline_edit, 48.0))
		return card

	if _confirm_delete_id == save_id:
		var warn := Label.new()
		warn.text = "Deletar \"%s\"?" % save_name
		warn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		warn.clip_text = true
		warn.add_theme_font_size_override("font_size", 8)
		warn.add_theme_color_override("font_color", Color(1.0, 0.72, 0.66, 1.0))
		row.add_child(warn)

		row.add_child(make_accent_button("Sim", func() -> void: _commit_delete(save_id), 34.0, "danger"))
		row.add_child(make_accent_button("Não", cancel_inline_edit, 34.0))
		return card

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 1)
	row.add_child(info_col)

	var name_lbl := Label.new()
	name_lbl.text = save_name
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", 9)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86, 1.0))
	info_col.add_child(name_lbl)

	var date_lbl := Label.new()
	date_lbl.text = created_display
	date_lbl.add_theme_font_size_override("font_size", 7)
	date_lbl.add_theme_color_override("font_color", Color(0.82, 0.75, 0.68, 0.92))
	info_col.add_child(date_lbl)

	var actions := HBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("separation", 3)
	row.add_child(actions)

	actions.add_child(make_accent_button("Continuar", func() -> void: _on_continue_save(save_id), 54.0, "play"))
	actions.add_child(make_accent_button("Editar", func() -> void: _start_rename(save_id), 38.0))
	actions.add_child(make_accent_button("Deletar", func() -> void: _start_delete_confirm(save_id), 42.0, "danger"))
	return card


func _on_continue_save(save_id: String) -> void:
	_editing_save_id = ""
	_confirm_delete_id = ""
	save_selected.emit(save_id)


func _start_rename(save_id: String) -> void:
	_confirm_delete_id = ""
	_editing_save_id = save_id
	refresh()


func _commit_rename(save_id: String, new_name: String) -> void:
	if SaveManager == null:
		return
	if SaveManager.rename_save(save_id, new_name):
		_editing_save_id = ""
		_active_rename_input = null
		refresh()


func _start_delete_confirm(save_id: String) -> void:
	_editing_save_id = ""
	_confirm_delete_id = save_id
	refresh()


func _commit_delete(save_id: String) -> void:
	if SaveManager == null:
		return
	_confirm_delete_id = ""
	SaveManager.delete_save(save_id)


func _on_back_pressed() -> void:
	cancel_inline_edit()
	back_requested.emit()
