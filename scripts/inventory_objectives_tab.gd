class_name InventoryObjectivesTab
extends VBoxContainer
## Inventory tab displaying discovered objectives with Ativos / Concluídos / Todos filters.

const EMPTY_SCROLL_HEIGHT := 28.0
const MIN_SCROLL_HEIGHT := 30.0
const MAX_SCROLL_HEIGHT := 134.0

signal layout_changed

var _filter_mode: String = "all"
var _content_width: float = 264.0
var _active_style: StyleBoxFlat
var _idle_style: StyleBoxFlat

var _filter_active_btn: Button
var _filter_completed_btn: Button
var _filter_all_btn: Button
var _summary_lbl: Label
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _empty_lbl: Label


func setup(content_width: float, active_style: StyleBoxFlat, idle_style: StyleBoxFlat) -> void:
	_content_width = content_width
	_active_style = active_style
	_idle_style = idle_style
	add_theme_constant_override("separation", 4)
	_build_ui()
	_apply_filter_styles()


func get_filter_mode() -> String:
	return _filter_mode


func set_filter_mode(mode: String, objective_hud: ObjectiveHud = null) -> void:
	if mode != "active" and mode != "completed":
		_filter_mode = "all"
	else:
		_filter_mode = mode
	_apply_filter_styles()
	if objective_hud != null:
		objective_hud.refresh()
		refresh_from(objective_hud)


func _build_ui() -> void:
	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 3)
	add_child(filter_row)

	_filter_active_btn = _make_filter_button("Ativos", "active")
	filter_row.add_child(_filter_active_btn)

	_filter_completed_btn = _make_filter_button("Concluídos", "completed")
	filter_row.add_child(_filter_completed_btn)

	_filter_all_btn = _make_filter_button("Todos", "all")
	filter_row.add_child(_filter_all_btn)

	_summary_lbl = Label.new()
	_summary_lbl.add_theme_font_size_override("font_size", 7)
	_summary_lbl.add_theme_color_override("font_color", Color(0.88, 0.80, 0.68, 0.95))
	add_child(_summary_lbl)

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
		var hud := _find_objective_hud()
		set_filter_mode(target_mode, hud)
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
		[_filter_active_btn, "active"],
		[_filter_completed_btn, "completed"],
		[_filter_all_btn, "all"],
	]
	for pair in pairs:
		var btn: Button = pair[0]
		var mode: String = pair[1]
		if btn:
			var s := _active_style if _filter_mode == mode else _idle_style
			btn.add_theme_stylebox_override("normal", s)
			btn.add_theme_stylebox_override("hover", _active_style)
			btn.add_theme_stylebox_override("pressed", _active_style)


func refresh_from(objective_hud: ObjectiveHud) -> void:
	if objective_hud == null or _list_box == null:
		return

	var counts := objective_hud.get_objective_counts()
	var active_cnt := int(counts.get("active", 0))
	var completed_cnt := int(counts.get("completed", 0))
	var all_cnt := int(counts.get("all", 0))

	if _filter_active_btn:
		_filter_active_btn.text = "Ativos"
	if _filter_completed_btn:
		_filter_completed_btn.text = "Concluídos"
	if _filter_all_btn:
		_filter_all_btn.text = "Todos"
	if _summary_lbl:
		_summary_lbl.text = "Ativos: %d  •  Concluídos: %d  •  Total: %d" % [active_cnt, completed_cnt, all_cnt]

	for child in _list_box.get_children():
		if child != _empty_lbl:
			_list_box.remove_child(child)
			child.queue_free()

	var entries := objective_hud.get_objectives(_filter_mode)
	_empty_lbl.visible = entries.is_empty()
	if entries.is_empty():
		match _filter_mode:
			"active":
				_empty_lbl.text = "Nenhum objetivo ativo no momento."
			"completed":
				_empty_lbl.text = "Nenhum objetivo concluído ainda."
			_:
				_empty_lbl.text = "Explore a clareira para descobrir objetivos."
		_sync_scroll_height()
		call_deferred("_sync_scroll_height")
		return

	for entry in entries:
		_list_box.add_child(_build_objective_card(entry))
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


func _build_objective_card(entry: Dictionary) -> PanelContainer:
	var done := bool(entry.get("done", false))
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.21, 0.17, 0.92) if done else Color(0.22, 0.16, 0.20, 0.92)
	sb.border_color = Color(0.45, 0.72, 0.48, 0.90) if done else Color(0.62, 0.49, 0.44, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(4)
	card.add_theme_stylebox_override("panel", sb)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	card.add_child(col)

	var title_lbl := Label.new()
	title_lbl.text = "%s %s" % ["[x]" if done else "[ ]", String(entry.get("text", ""))]
	title_lbl.custom_minimum_size = Vector2(_content_width - 26.0, 0)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_size_override("font_size", 7)
	title_lbl.add_theme_color_override(
		"font_color",
		Color(0.66, 0.94, 0.64, 1.0) if done else Color(1.0, 0.94, 0.76, 1.0)
	)
	col.add_child(title_lbl)

	var detail := String(entry.get("detail", ""))
	if not detail.is_empty():
		var detail_lbl := Label.new()
		detail_lbl.text = detail
		detail_lbl.custom_minimum_size = Vector2(_content_width - 26.0, 0)
		detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail_lbl.add_theme_font_size_override("font_size", 6)
		detail_lbl.add_theme_color_override("font_color", Color(0.86, 0.82, 0.78, 0.90))
		col.add_child(detail_lbl)

	return card
