class_name LoreReaderModal
extends CanvasLayer
## Cozy high-contrast parchment reader for world lore letters and Inventory Important Items re-reading.

signal closed(entry_id: String)
signal active_entry_changed(entry_id: String)

const LETTER_TEX := preload("res://assets/sprites/lore_letter.png")
const CHARS_PER_SECOND: float = 54.0

var _backdrop: ColorRect
var _panel: PanelContainer
var _icon_rect: TextureRect
var _title_lbl: Label
var _page_lbl: Label
var _subtitle_lbl: Label
var _scroll: ScrollContainer
var _body_lbl: Label
var _footer_hint_lbl: Label
var _prev_btn: Button
var _next_btn: Button
var _action_btn: Button

var _entries: Array[Dictionary] = []
var _current_index: int = 0
var _current_text: String = ""
var _is_open: bool = false
var _is_typing: bool = false
var _char_float: float = 0.0
var _shown_chars: int = 0
var _blip_counter: int = 0
var _need_scroll_bottom: bool = false
var _on_close_callback: Callable = Callable()


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("lore_reader_modal")
	_build_ui()
	visible = false


func is_open() -> bool:
	return _is_open


func is_typing() -> bool:
	return _is_typing


func get_panel_min_size() -> Vector2:
	if _panel:
		return _panel.get_combined_minimum_size()
	return Vector2.ZERO


func get_current_entry_id() -> String:
	if _current_index >= 0 and _current_index < _entries.size():
		return String(_entries[_current_index].get("id", ""))
	return ""


func open_single(
	entry: Dictionary,
	instant: bool = false,
	on_close: Callable = Callable()
) -> void:
	open_collection([entry], 0, instant, on_close)


func open_collection(
	entries: Array,
	start_index: int = 0,
	instant: bool = true,
	on_close: Callable = Callable()
) -> void:
	if entries.is_empty():
		return
	_entries = []
	for e in entries:
		if e is Dictionary and not e.is_empty():
			_entries.append(e)
	if _entries.is_empty():
		return

	_current_index = clampi(start_index, 0, _entries.size() - 1)
	_on_close_callback = on_close
	_is_open = true
	visible = true
	_load_entry(_current_index, instant)
	AudioManager.play_sfx("inv_open", 0.08, -5.0)


func finish_typing() -> void:
	if not _is_open or not _is_typing:
		return
	_is_typing = false
	_shown_chars = _current_text.length()
	_body_lbl.text = _current_text
	_refresh_buttons()
	_scroll_to_top.call_deferred()


func close() -> void:
	if not _is_open:
		return
	var closed_id := get_current_entry_id()
	_is_open = false
	_is_typing = false
	visible = false
	var cb := _on_close_callback
	_on_close_callback = Callable()
	AudioManager.play_sfx("inv_open", 0.10, -7.0)
	if cb.is_valid():
		cb.call()
	closed.emit(closed_id)


func step_entry(delta_idx: int) -> void:
	if not _is_open or _entries.size() <= 1:
		return
	_current_index = posmod(_current_index + delta_idx, _entries.size())
	_load_entry(_current_index, true)
	AudioManager.play_sfx("inv_move", 0.05, -4.0)


func _load_entry(index: int, instant: bool) -> void:
	var entry: Dictionary = _entries[index]
	var title := String(entry.get("title", "Carta")).trim_suffix(":")
	var subtitle := String(entry.get("subtitle", ""))
	_current_text = String(entry.get("body", ""))

	var icon_tex: Texture2D = LETTER_TEX
	var icon_path := String(entry.get("icon_path", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		var loaded := load(icon_path)
		if loaded is Texture2D:
			icon_tex = loaded
	elif entry.has("item_id"):
		var item_data := Inventory.get_item_data(String(entry.get("item_id", "")))
		if item_data and item_data.icon:
			icon_tex = item_data.icon

	_icon_rect.texture = icon_tex
	_title_lbl.text = title
	_subtitle_lbl.text = subtitle
	_subtitle_lbl.visible = not subtitle.is_empty()

	_char_float = 0.0
	_shown_chars = 0
	_blip_counter = 0
	_scroll.scroll_vertical = 0

	if instant or _current_text.is_empty():
		_is_typing = false
		_shown_chars = _current_text.length()
		_body_lbl.text = _current_text
	else:
		_is_typing = true
		_body_lbl.text = ""

	_refresh_buttons()
	active_entry_changed.emit(String(entry.get("id", "")))


func _refresh_buttons() -> void:
	var multi := _entries.size() > 1
	_prev_btn.visible = multi
	_next_btn.visible = multi
	_page_lbl.visible = multi
	if multi:
		_page_lbl.text = "%d / %d" % [_current_index + 1, _entries.size()]

	if _is_typing:
		_action_btn.text = "Mostrar Tudo [F]"
		_footer_hint_lbl.text = "F / Clique: revelar texto  •  Esc: fechar"
	else:
		_action_btn.text = "Fechar [Esc]"
		if multi:
			_footer_hint_lbl.text = "Guardada no arquivo  •  Use as setas para navegar"
		elif Inventory.is_inventory_open:
			_footer_hint_lbl.text = "Guardada na aba Importantes"
		else:
			_footer_hint_lbl.text = "Carta guardada em Itens Importantes (E)"


func _process(delta: float) -> void:
	if not _is_open:
		return
	if _is_typing:
		_char_float += delta * CHARS_PER_SECOND
		var target_chars := mini(_current_text.length(), int(floorf(_char_float)))
		if target_chars > _shown_chars:
			var newly_added := _current_text.substr(_shown_chars, target_chars - _shown_chars)
			_shown_chars = target_chars
			_body_lbl.text = _current_text.substr(0, _shown_chars)
			_need_scroll_bottom = true
			for idx in range(newly_added.length()):
				var ch := newly_added[idx]
				if ch != " " and ch != "\n" and ch != "\"":
					_blip_counter += 1
					if _blip_counter % 2 == 1:
						AudioManager.play_sfx("speech_blip", 0.16, -10.0)
			if _shown_chars >= _current_text.length():
				finish_typing()
	if _need_scroll_bottom:
		_need_scroll_bottom = false
		_scroll_to_bottom.call_deferred()


func _scroll_to_bottom() -> void:
	if _scroll and _scroll.get_v_scroll_bar():
		var bar := _scroll.get_v_scroll_bar()
		if bar.max_value > _scroll.size.y:
			_scroll.scroll_vertical = int(bar.max_value)


func _scroll_to_top() -> void:
	if _scroll:
		_scroll.scroll_vertical = 0


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		close()
		get_viewport().set_input_as_handled()
		return
	if _entries.size() > 1:
		if event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
			step_entry(-1)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
			step_entry(1)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("interact") or event.is_action_pressed("jump"):
		if _is_typing:
			finish_typing()
		else:
			close()
		get_viewport().set_input_as_handled()


func _on_action_btn() -> void:
	if _is_typing:
		finish_typing()
	else:
		close()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.05, 0.04, 0.08, 0.62)
	_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _is_typing:
				finish_typing()
			else:
				close()
	)
	root.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "LoreReaderPanel"
	var outer_sb := StyleBoxFlat.new()
	outer_sb.bg_color = Color(0.95, 0.90, 0.78, 0.99)
	outer_sb.border_color = Color(0.45, 0.29, 0.20, 1.0)
	outer_sb.set_border_width_all(3)
	outer_sb.set_corner_radius_all(6)
	outer_sb.content_margin_left = 12
	outer_sb.content_margin_right = 10
	outer_sb.content_margin_top = 9
	outer_sb.content_margin_bottom = 9
	_panel.add_theme_stylebox_override("panel", outer_sb)
	_panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _is_typing:
			finish_typing()
	)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(318, 0)
	vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(vbox)

	# Header: parchment icon + title + optional page badge
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)
	vbox.add_child(header_row)

	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(16, 16)
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header_row.add_child(_icon_rect)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	header_row.add_child(title_box)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 11)
	_title_lbl.add_theme_color_override("font_color", Color(0.32, 0.16, 0.12, 1.0))
	title_box.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.add_theme_font_size_override("font_size", 7)
	_subtitle_lbl.add_theme_color_override("font_color", Color(0.46, 0.34, 0.25, 0.96))
	title_box.add_child(_subtitle_lbl)

	_page_lbl = Label.new()
	_page_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_page_lbl.add_theme_font_size_override("font_size", 8)
	_page_lbl.add_theme_color_override("font_color", Color(0.45, 0.30, 0.21, 1.0))
	header_row.add_child(_page_lbl)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = Color(0.70, 0.56, 0.40, 0.85)
	vbox.add_child(divider)

	# Generous readable body area on warm paper (fits 8-line poems cleanly with no scroll needed)
	var paper_inset := PanelContainer.new()
	var inset_sb := StyleBoxFlat.new()
	inset_sb.bg_color = Color(0.98, 0.94, 0.85, 0.92)
	inset_sb.border_color = Color(0.80, 0.68, 0.52, 0.85)
	inset_sb.set_border_width_all(1)
	inset_sb.set_corner_radius_all(4)
	inset_sb.content_margin_left = 10
	inset_sb.content_margin_right = 8
	inset_sb.content_margin_top = 7
	inset_sb.content_margin_bottom = 7
	paper_inset.add_theme_stylebox_override("panel", inset_sb)
	paper_inset.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _is_typing:
			finish_typing()
	)
	vbox.add_child(paper_inset)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(304, 134)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	paper_inset.add_child(_scroll)

	_body_lbl = Label.new()
	_body_lbl.custom_minimum_size = Vector2(292, 0)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_size_override("font_size", 9)
	_body_lbl.add_theme_constant_override("line_spacing", 2)
	_body_lbl.add_theme_color_override("font_color", Color(0.18, 0.12, 0.10, 1.0))
	_scroll.add_child(_body_lbl)

	# Footer bar with discovery tip and navigation/close actions
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 4)
	vbox.add_child(footer)

	_footer_hint_lbl = Label.new()
	_footer_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_hint_lbl.clip_text = true
	_footer_hint_lbl.add_theme_font_size_override("font_size", 6)
	_footer_hint_lbl.add_theme_color_override("font_color", Color(0.45, 0.33, 0.24, 0.95))
	footer.add_child(_footer_hint_lbl)

	_prev_btn = _make_parchment_button("<", step_entry.bind(-1), 22.0)
	_prev_btn.focus_mode = Control.FOCUS_NONE
	footer.add_child(_prev_btn)

	_next_btn = _make_parchment_button(">", step_entry.bind(1), 22.0)
	_next_btn.focus_mode = Control.FOCUS_NONE
	footer.add_child(_next_btn)

	_action_btn = _make_parchment_button("Fechar [Esc]", _on_action_btn, 88.0)
	_action_btn.focus_mode = Control.FOCUS_NONE
	footer.add_child(_action_btn)


func _make_parchment_button(label_text: String, callback: Callable, width: float) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(width, 16.0)
	btn.add_theme_font_size_override("font_size", 7)
	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.42, 0.27, 0.20, 1.0)
	normal.border_color = Color(0.28, 0.17, 0.13, 1.0)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)

	var hover := normal.duplicate()
	hover.bg_color = Color(0.55, 0.36, 0.24, 1.0)
	hover.border_color = Color(0.86, 0.64, 0.32, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.pressed.connect(callback)
	return btn
