class_name SettingsPanels
extends RefCounted
## Shared UI builders for vertical scrollable "Musica e Sons" menu, Controls, and Credits panels.

const SPEAKER_MUTE := preload("res://assets/sprites/ui/speaker_mute.png")
const SPEAKER_LOW := preload("res://assets/sprites/ui/speaker_low.png")
const SPEAKER_MID := preload("res://assets/sprites/ui/speaker_mid.png")
const SPEAKER_HIGH := preload("res://assets/sprites/ui/speaker_high.png")


static func make_panel(bg: Color = Color(0.19, 0.13, 0.17, 0.96), border: Color = Color(0.84, 0.69, 0.56, 1.0)) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


static func _make_button_styles() -> Dictionary:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.29, 0.21, 0.25, 1.0)
	normal.border_color = Color(0.60, 0.45, 0.46, 1.0)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)

	var hover := normal.duplicate()
	hover.bg_color = Color(0.42, 0.30, 0.32, 1.0)
	hover.border_color = Color(1.0, 0.85, 0.45, 1.0)
	hover.set_border_width_all(2)

	var active := normal.duplicate()
	active.bg_color = Color(0.38, 0.28, 0.22, 1.0)
	active.border_color = Color(1.0, 0.85, 0.45, 1.0)
	active.set_border_width_all(2)

	return {"normal": normal, "hover": hover, "active": active}


static func make_button(label_text: String, callback: Callable, width: float = 150.0, height: float = 20.0, font_size: int = 9) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(width, height)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))

	var styles := _make_button_styles()
	btn.add_theme_stylebox_override("normal", styles["normal"])
	btn.add_theme_stylebox_override("hover", styles["hover"])
	btn.add_theme_stylebox_override("focus", styles["hover"])
	btn.add_theme_stylebox_override("pressed", styles["hover"])
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.04, -3.0)
		callback.call()
	)
	return btn


static func get_speaker_icon(vol: float, muted: bool) -> Texture2D:
	if muted or vol <= 0.01:
		return SPEAKER_MUTE
	if vol <= 0.34:
		return SPEAKER_LOW
	if vol <= 0.67:
		return SPEAKER_MID
	return SPEAKER_HIGH


static func focus_first_button(container: Node) -> void:
	if container == null:
		return
	var first_btn := _find_first_focusable_button(container)
	if first_btn:
		first_btn.grab_focus()


static func _find_first_focusable_button(node: Node) -> Button:
	for child in node.get_children():
		if child is Button:
			var btn := child as Button
			if btn.visible and not btn.disabled and btn.focus_mode != Control.FOCUS_NONE:
				return btn
		var nested := _find_first_focusable_button(child)
		if nested:
			return nested
	return null


static func _add_channel_control(parent: VBoxContainer, channel_id: String, preview_sfx: String = "") -> Callable:
	var styles := _make_button_styles()

	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 1)
	parent.add_child(block)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 4)
	block.add_child(top_row)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 8)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))
	top_row.add_child(lbl)

	var mute_btn := Button.new()
	mute_btn.custom_minimum_size = Vector2(18, 16)
	mute_btn.add_theme_stylebox_override("normal", styles["normal"])
	mute_btn.add_theme_stylebox_override("hover", styles["hover"])
	mute_btn.add_theme_stylebox_override("focus", styles["hover"])
	mute_btn.add_theme_stylebox_override("pressed", styles["hover"])
	mute_btn.pressed.connect(func() -> void:
		AudioManager.toggle_channel_muted(channel_id)
		if not AudioManager.is_channel_muted(channel_id) and not preview_sfx.is_empty():
			AudioManager.play_sfx(preview_sfx, 0.06, -3.0)
	)
	top_row.add_child(mute_btn)

	var icon_rect := TextureRect.new()
	icon_rect.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon_rect.custom_minimum_size = Vector2(12, 12)
	icon_rect.offset_left = -6
	icon_rect.offset_top = -6
	icon_rect.offset_right = 6
	icon_rect.offset_bottom = 6
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mute_btn.add_child(icon_rect)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = AudioManager.get_channel_display_volume(channel_id)
	slider.value_changed.connect(func(v: float) -> void:
		AudioManager.set_channel_volume(channel_id, v)
	)
	if not preview_sfx.is_empty():
		slider.drag_ended.connect(func(_changed: bool) -> void:
			AudioManager.play_sfx(preview_sfx, 0.06, -3.0)
		)
	block.add_child(slider)

	var display_name := AudioManager.get_channel_label(channel_id)
	return func() -> void:
		# Muted channels show 0% on the bar/label; the stored volume
		# is kept in AudioManager and comes back on unmute.
		var vol := AudioManager.get_channel_display_volume(channel_id)
		var muted := AudioManager.is_channel_muted(channel_id)
		lbl.text = "%s: %d%%" % [display_name, int(round(vol * 100.0))]
		icon_rect.texture = get_speaker_icon(vol, muted)
		slider.set_value_no_signal(vol)


static func add_music_mode_section(parent_vbox: VBoxContainer, owner_panel: PanelContainer, width: float, on_refresh_extra: Callable = Callable()) -> Callable:
	var styles := _make_button_styles()

	var mode_hdr := Label.new()
	mode_hdr.text = "Modo da Música:"
	mode_hdr.add_theme_font_size_override("font_size", 7)
	mode_hdr.add_theme_color_override("font_color", Color(0.92, 0.88, 0.82, 1.0))
	parent_vbox.add_child(mode_hdr)

	var mode_btn := make_button("Ordem Padrão", func() -> void:
		AudioManager.cycle_music_mode()
	, width, 17.0, 8)
	parent_vbox.add_child(mode_btn)

	var select_box := make_panel(Color(0.14, 0.10, 0.13, 0.95), Color(0.60, 0.47, 0.44, 1.0))
	var select_sb := select_box.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	select_sb.set_border_width_all(1)
	select_sb.set_content_margin_all(4)
	select_box.add_theme_stylebox_override("panel", select_sb)
	parent_vbox.add_child(select_box)

	var select_scroll := ScrollContainer.new()
	select_scroll.custom_minimum_size = Vector2(width - 8.0, 76.0)
	select_scroll.follow_focus = true
	select_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	select_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	select_box.add_child(select_scroll)

	var select_list := VBoxContainer.new()
	select_list.add_theme_constant_override("separation", 2)
	select_scroll.add_child(select_list)

	var track_buttons: Array[Button] = []
	for i in range(AudioManager.get_track_count()):
		var track_btn := make_button(AudioManager.get_track_title(i), func() -> void:
			AudioManager.play_track(i)
		, width - 16.0, 14.0, 7)
		track_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		select_list.add_child(track_btn)
		track_buttons.append(track_btn)

	return func() -> void:
		mode_btn.text = AudioManager.get_music_mode_label()
		select_box.visible = (AudioManager.music_mode == AudioManager.MusicMode.SELECT)
		var current_idx := AudioManager.get_current_track_index()
		for i in range(track_buttons.size()):
			var btn := track_buttons[i]
			var is_playing := (i == current_idx)
			btn.text = ("♪ " + AudioManager.get_track_title(i)) if is_playing else AudioManager.get_track_title(i)
			btn.add_theme_stylebox_override("normal", styles["active"] if is_playing else styles["normal"])
		if owner_panel:
			owner_panel.reset_size()
		if on_refresh_extra.is_valid():
			on_refresh_extra.call()


static func create_sound_panel(on_back: Callable) -> PanelContainer:
	var panel := make_panel()
	var list_w := 194.0

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 6)
	panel.add_child(outer_vbox)

	var title := Label.new()
	title.text = "Música e Sons"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	outer_vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(212, 162)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer_vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.custom_minimum_size = Vector2(list_w, 0)
	list_vbox.add_theme_constant_override("separation", 5)
	scroll.add_child(list_vbox)

	var updaters: Array[Callable] = []

	# Music section + quick playback info/controls
	updaters.append(_add_channel_control(list_vbox, "music"))

	var now_lbl := Label.new()
	now_lbl.custom_minimum_size = Vector2(list_w, 0)
	now_lbl.clip_text = true
	now_lbl.add_theme_font_size_override("font_size", 7)
	now_lbl.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
	list_vbox.add_child(now_lbl)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl_row.add_theme_constant_override("separation", 3)
	list_vbox.add_child(ctrl_row)
	ctrl_row.add_child(make_button("|<", func() -> void: AudioManager.prev_music_track(), 30.0, 16.0, 7))
	ctrl_row.add_child(make_button("<<10", func() -> void: AudioManager.seek_music(-10.0), 36.0, 16.0, 7))
	var pause_btn := make_button("||", func() -> void: AudioManager.toggle_music_pause(), 30.0, 16.0, 7)
	ctrl_row.add_child(pause_btn)
	ctrl_row.add_child(make_button("10>>", func() -> void: AudioManager.seek_music(10.0), 36.0, 16.0, 7))
	ctrl_row.add_child(make_button(">|", func() -> void: AudioManager.skip_music_track(), 30.0, 16.0, 7))

	var refresh_mode := add_music_mode_section(list_vbox, null, list_w)
	updaters.append(refresh_mode)

	var sep := HSeparator.new()
	list_vbox.add_child(sep)

	var sfx_hdr := Label.new()
	sfx_hdr.text = "Efeitos e Ambiente:"
	sfx_hdr.add_theme_font_size_override("font_size", 8)
	sfx_hdr.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	list_vbox.add_child(sfx_hdr)

	var nature_channels := [
		["sfx", "inv_move"],
		["birds", "bird_1"],
		["wind", "wind_gust"],
		["grass", "grass_swish"],
		["leaves", "leaf_rustle"],
	]
	for ch in nature_channels:
		updaters.append(_add_channel_control(list_vbox, ch[0], ch[1]))

	var refresh := func() -> void:
		var state_str := "Pausada" if AudioManager.is_music_paused() else "Tocando"
		now_lbl.text = "%s: %s" % [state_str, AudioManager.get_current_track_name()]
		pause_btn.text = "▶" if AudioManager.is_music_paused() else "||"
		for fn in updaters:
			fn.call()

	AudioManager.settings_changed.connect(refresh)
	panel.tree_exiting.connect(func() -> void:
		if AudioManager.settings_changed.is_connected(refresh):
			AudioManager.settings_changed.disconnect(refresh)
	)
	refresh.call()

	var back_center := CenterContainer.new()
	outer_vbox.add_child(back_center)
	back_center.add_child(make_button("Voltar", on_back, 120.0, 18.0, 9))
	return panel


static func create_display_panel(on_back: Callable) -> PanelContainer:
	var panel := make_panel()
	panel.name = "DisplaySettingsPanel"
	var styles := _make_button_styles()
	var list_w := 212.0

	var outer_vbox := VBoxContainer.new()
	outer_vbox.add_theme_constant_override("separation", 6)
	panel.add_child(outer_vbox)

	var title := Label.new()
	title.text = "Vídeo e Tela"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	outer_vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(228, 162)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	outer_vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.custom_minimum_size = Vector2(list_w, 0)
	list_vbox.add_theme_constant_override("separation", 5)
	scroll.add_child(list_vbox)

	var mode_hdr := Label.new()
	mode_hdr.text = "Modo de Exibição:"
	mode_hdr.add_theme_font_size_override("font_size", 8)
	mode_hdr.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	list_vbox.add_child(mode_hdr)

	var mode_buttons: Dictionary = {}
	for opt in DisplayManager.MODE_OPTIONS:
		var mode_id := int(opt["id"])
		var btn := make_button(String(opt["label"]), func() -> void:
			DisplayManager.set_display_mode(mode_id)
		, list_w, 17.0, 8)
		list_vbox.add_child(btn)
		mode_buttons[mode_id] = btn

	var mode_desc_lbl := Label.new()
	mode_desc_lbl.custom_minimum_size = Vector2(list_w, 0)
	mode_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_desc_lbl.add_theme_font_size_override("font_size", 7)
	mode_desc_lbl.add_theme_color_override("font_color", Color(0.88, 0.84, 0.78, 0.95))
	list_vbox.add_child(mode_desc_lbl)

	list_vbox.add_child(HSeparator.new())

	var res_lbl := Label.new()
	res_lbl.add_theme_font_size_override("font_size", 8)
	res_lbl.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
	list_vbox.add_child(res_lbl)

	var presets_hint := Label.new()
	presets_hint.text = "Tamanhos de Janela:"
	presets_hint.add_theme_font_size_override("font_size", 7)
	presets_hint.add_theme_color_override("font_color", Color(0.92, 0.88, 0.82, 1.0))
	list_vbox.add_child(presets_hint)

	var preset_grid := GridContainer.new()
	preset_grid.columns = 2
	preset_grid.add_theme_constant_override("h_separation", 4)
	preset_grid.add_theme_constant_override("v_separation", 3)
	list_vbox.add_child(preset_grid)

	var preset_buttons: Array[Dictionary] = []
	for p in DisplayManager.PRESET_SIZES:
		var sz: Vector2i = p["size"]
		var lbl := String(p["label"])
		var p_btn := make_button(lbl, func() -> void:
			DisplayManager.set_window_size(sz, true)
		, 104.0, 16.0, 7)
		preset_grid.add_child(p_btn)
		preset_buttons.append({"size": sz, "button": p_btn})

	list_vbox.add_child(HSeparator.new())

	var custom_hdr := Label.new()
	custom_hdr.text = "Tamanho Personalizado:"
	custom_hdr.add_theme_font_size_override("font_size", 8)
	custom_hdr.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	list_vbox.add_child(custom_hdr)

	var w_val_lbl := _add_dimension_stepper(list_vbox, "Largura:", true)
	var h_val_lbl := _add_dimension_stepper(list_vbox, "Altura:", false)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 4)
	list_vbox.add_child(util_row)
	util_row.add_child(make_button("Ajustar à Tela", func() -> void: DisplayManager.fit_window_to_screen(), 104.0, 16.0, 7))
	util_row.add_child(make_button("Centralizar", func() -> void: DisplayManager.center_window(), 104.0, 16.0, 7))

	list_vbox.add_child(make_button("Restaurar Padrão (1280×720)", func() -> void:
		DisplayManager.reset_to_defaults(true)
	, list_w, 16.0, 7))

	var refresh := func() -> void:
		for opt in DisplayManager.MODE_OPTIONS:
			var mid := int(opt["id"])
			var btn: Button = mode_buttons[mid]
			var active := (DisplayManager.mode == mid)
			btn.text = ("✓ " + String(opt["label"])) if active else String(opt["label"])
			btn.add_theme_stylebox_override("normal", styles["active"] if active else styles["normal"])

		mode_desc_lbl.text = DisplayManager.get_mode_description()
		var cur_res: Vector2i = DisplayManager.get_current_resolution()
		res_lbl.text = "Resolução atual: %d × %d" % [cur_res.x, cur_res.y]
		w_val_lbl.text = str(DisplayManager.window_size.x)
		h_val_lbl.text = str(DisplayManager.window_size.y)

		for entry in preset_buttons:
			var p_btn: Button = entry["button"]
			var p_sz: Vector2i = entry["size"]
			var matches := (DisplayManager.mode == DisplayManager.DisplayMode.WINDOWED and DisplayManager.window_size == p_sz)
			p_btn.add_theme_stylebox_override("normal", styles["active"] if matches else styles["normal"])

	DisplayManager.settings_changed.connect(refresh)
	panel.tree_exiting.connect(func() -> void:
		if DisplayManager.settings_changed.is_connected(refresh):
			DisplayManager.settings_changed.disconnect(refresh)
	)
	refresh.call()

	var back_center := CenterContainer.new()
	outer_vbox.add_child(back_center)
	back_center.add_child(make_button("Voltar", on_back, 120.0, 18.0, 9))
	return panel


static func _add_dimension_stepper(parent: VBoxContainer, axis_label: String, is_width: bool) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	parent.add_child(row)

	var axis_lbl := Label.new()
	axis_lbl.text = axis_label
	axis_lbl.custom_minimum_size = Vector2(42, 0)
	axis_lbl.add_theme_font_size_override("font_size", 7)
	axis_lbl.add_theme_color_override("font_color", Color(0.94, 0.90, 0.85, 1.0))
	row.add_child(axis_lbl)

	var apply_delta := func(delta: int) -> void:
		DisplayManager.adjust_window_size(delta if is_width else 0, 0 if is_width else delta)

	row.add_child(make_button("-100", func() -> void: apply_delta.call(-100), 26.0, 15.0, 7))
	row.add_child(make_button("-10", func() -> void: apply_delta.call(-10), 24.0, 15.0, 7))

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(40, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 8)
	val_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82, 1.0))
	row.add_child(val_lbl)

	row.add_child(make_button("+10", func() -> void: apply_delta.call(10), 24.0, 15.0, 7))
	row.add_child(make_button("+100", func() -> void: apply_delta.call(100), 26.0, 15.0, 7))
	return val_lbl


static func create_controls_panel(on_back: Callable) -> PanelContainer:
	var panel := make_panel()
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(228, 0)
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Controles"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(228, 158)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.custom_minimum_size = Vector2(216, 0)
	list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(list_vbox)

	var entries := [
		["WASD / Setas", "Mover personagem"],
		["Ctrl (segurar)", "Correr (gasta stamina)"],
		["Espaço", "Pular / subir em pedras"],
		["C / Shift", "Agachar"],
		["X", "Sentar (recupera stamina)"],
		["Clique Esq. / F", "Usar ferramenta / ler carta"],
		["1 - 6 / Scroll", "Trocar slot da hotbar"],
		["Ctrl + Scroll", "Zoom da câmera"],
		["E / Tab", "Abrir / fechar inventário"],
		["Arrastar / Clicar", "Mover itens no inventário"],
		["N / F8", "Menu rápido de música"],
		["F11 / Alt+Enter", "Alternar tela cheia / janela"],
		["Esc", "Pausa / voltar"],
	]

	for pair in entries:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		list_vbox.add_child(row)

		var key_lbl := Label.new()
		key_lbl.text = pair[0]
		key_lbl.custom_minimum_size = Vector2(92, 0)
		key_lbl.add_theme_font_size_override("font_size", 8)
		key_lbl.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
		row.add_child(key_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = pair[1]
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_font_size_override("font_size", 8)
		desc_lbl.add_theme_color_override("font_color", Color(0.95, 0.93, 0.90, 1.0))
		row.add_child(desc_lbl)

	var back_center := CenterContainer.new()
	vbox.add_child(back_center)
	back_center.add_child(make_button("Voltar", on_back, 120.0, 18.0, 9))
	return panel


static func create_credits_panel(on_back: Callable) -> PanelContainer:
	var panel := make_panel()
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(216, 0)
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "Créditos"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(216, 148)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.custom_minimum_size = Vector2(204, 0)
	list_vbox.add_theme_constant_override("separation", 5)
	scroll.add_child(list_vbox)

	var credit_sections := [
		["Criação e Direção", "Arthur Furtado"],
		["Engine", "Godot Engine 4.8 (GL Compatibility)"],
		["Arte e Áudio", "Sprites em pixel art e trilhas/efeitos sintetizados criados para o projeto."],
		["IAs Contribuidoras", "Gemini (Google)\nNico / Muse (Meta)\nAntigravity (Google DeepMind)"],
	]

	for section in credit_sections:
		var sec_box := VBoxContainer.new()
		sec_box.add_theme_constant_override("separation", 1)
		list_vbox.add_child(sec_box)

		var hdr := Label.new()
		hdr.text = section[0]
		hdr.add_theme_font_size_override("font_size", 8)
		hdr.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
		sec_box.add_child(hdr)

		var body := Label.new()
		body.text = section[1]
		body.custom_minimum_size = Vector2(200, 0)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 7)
		body.add_theme_color_override("font_color", Color(0.95, 0.93, 0.90, 1.0))
		sec_box.add_child(body)

	var back_center := CenterContainer.new()
	vbox.add_child(back_center)
	back_center.add_child(make_button("Voltar", on_back, 120.0, 18.0, 9))
	return panel
