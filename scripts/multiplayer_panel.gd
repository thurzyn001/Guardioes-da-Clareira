class_name MultiplayerPanel
extends PanelContainer
## Compact tabbed Multiplayer panel (Criar Sala / Entrar / Lobby) with invite room code copy/paste
## and reusable in-game Room Status panel for the Pause menu. Fits cleanly inside 480x270.

signal back_requested

const SettingsPanelsScript := preload("res://scripts/settings_panels.gd")
const SaveSlotsPanelScript := preload("res://scripts/save_slots_panel.gd")

const CONTENT_WIDTH := 244.0

var _active_tab: String = "host"
var _selected_save_id: String = "" # Empty => create new save when starting hosted game

var _setup_view: VBoxContainer
var _lobby_view: VBoxContainer
var _tab_host_btn: Button
var _tab_join_btn: Button
var _name_input: LineEdit
var _host_section: VBoxContainer
var _join_section: VBoxContainer
var _world_name_input: LineEdit
var _saved_worlds_box: VBoxContainer
var _saved_worlds_scroll: ScrollContainer
var _code_input: LineEdit
var _status_lbl: Label

var _lobby_code_lbl: Label
var _lobby_copy_btn: Button
var _lobby_players_box: VBoxContainer
var _lobby_start_btn: Button
var _lobby_leave_btn: Button

var _tab_idle_style: StyleBoxFlat
var _tab_active_style: StyleBoxFlat
var _row_idle_style: StyleBoxFlat
var _row_active_style: StyleBoxFlat


func _ready() -> void:
	name = "MultiplayerPanel"
	_create_styles()
	_build_ui()
	_connect_signals()
	set_tab("host")
	refresh()


func _exit_tree() -> void:
	_disconnect_signals()


func _connect_signals() -> void:
	if MultiplayerManager == null:
		return
	if not MultiplayerManager.room_created.is_connected(_on_mp_state_changed):
		MultiplayerManager.room_created.connect(_on_mp_state_changed)
	if not MultiplayerManager.room_joined.is_connected(_on_mp_state_changed):
		MultiplayerManager.room_joined.connect(_on_mp_state_changed)
	if not MultiplayerManager.room_closed.is_connected(_on_mp_room_closed):
		MultiplayerManager.room_closed.connect(_on_mp_room_closed)
	if not MultiplayerManager.connection_failed.is_connected(_on_mp_connection_failed):
		MultiplayerManager.connection_failed.connect(_on_mp_connection_failed)
	if not MultiplayerManager.players_changed.is_connected(refresh):
		MultiplayerManager.players_changed.connect(refresh)


func _disconnect_signals() -> void:
	if MultiplayerManager == null:
		return
	if MultiplayerManager.room_created.is_connected(_on_mp_state_changed):
		MultiplayerManager.room_created.disconnect(_on_mp_state_changed)
	if MultiplayerManager.room_joined.is_connected(_on_mp_state_changed):
		MultiplayerManager.room_joined.disconnect(_on_mp_state_changed)
	if MultiplayerManager.room_closed.is_connected(_on_mp_room_closed):
		MultiplayerManager.room_closed.disconnect(_on_mp_room_closed)
	if MultiplayerManager.connection_failed.is_connected(_on_mp_connection_failed):
		MultiplayerManager.connection_failed.disconnect(_on_mp_connection_failed)
	if MultiplayerManager.players_changed.is_connected(refresh):
		MultiplayerManager.players_changed.disconnect(refresh)


func _create_styles() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.11, 0.15, 0.92)
	sb.border_color = Color(0.86, 0.72, 0.56, 0.96)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(7)
	add_theme_stylebox_override("panel", sb)

	_tab_idle_style = StyleBoxFlat.new()
	_tab_idle_style.bg_color = Color(0.24, 0.17, 0.21, 0.94)
	_tab_idle_style.border_color = Color(0.50, 0.37, 0.39, 1.0)
	_tab_idle_style.set_border_width_all(1)
	_tab_idle_style.set_corner_radius_all(3)

	_tab_active_style = _tab_idle_style.duplicate()
	_tab_active_style.bg_color = Color(0.38, 0.27, 0.23, 1.0)
	_tab_active_style.border_color = Color(1.0, 0.85, 0.45, 1.0)
	_tab_active_style.set_border_width_all(2)

	_row_idle_style = StyleBoxFlat.new()
	_row_idle_style.bg_color = Color(0.22, 0.16, 0.20, 0.90)
	_row_idle_style.border_color = Color(0.46, 0.34, 0.37, 0.95)
	_row_idle_style.set_border_width_all(1)
	_row_idle_style.set_corner_radius_all(3)

	_row_active_style = _row_idle_style.duplicate()
	_row_active_style.bg_color = Color(0.34, 0.25, 0.22, 0.96)
	_row_active_style.border_color = Color(1.0, 0.85, 0.45, 1.0)


func _build_ui() -> void:
	var outer := VBoxContainer.new()
	outer.custom_minimum_size = Vector2(CONTENT_WIDTH, 0.0)
	outer.add_theme_constant_override("separation", 5)
	add_child(outer)

	# --- Setup View (Criar Sala / Entrar) ---
	_setup_view = VBoxContainer.new()
	_setup_view.add_theme_constant_override("separation", 5)
	outer.add_child(_setup_view)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	_setup_view.add_child(tab_row)

	_tab_host_btn = _make_tab_btn("Criar Sala", "host")
	tab_row.add_child(_tab_host_btn)

	_tab_join_btn = _make_tab_btn("Entrar", "join")
	tab_row.add_child(_tab_join_btn)

	var close_btn := SettingsPanelsScript.make_button("X", _on_back_pressed, 18.0, 16.0, 8)
	tab_row.add_child(close_btn)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 5)
	_setup_view.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Nome:"
	name_lbl.custom_minimum_size = Vector2(36.0, 0.0)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 8)
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.91, 0.84, 1.0))
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = MultiplayerManager.local_player_name if MultiplayerManager else "Guardião"
	_name_input.placeholder_text = "Seu nome..."
	_name_input.max_length = MultiplayerManager.MAX_NAME_LENGTH if MultiplayerManager else 16
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0.0, 17.0)
	SaveSlotsPanelScript.style_line_edit(_name_input)
	name_row.add_child(_name_input)

	# Host Section
	_host_section = VBoxContainer.new()
	_host_section.add_theme_constant_override("separation", 5)
	_setup_view.add_child(_host_section)

	_world_name_input = LineEdit.new()
	_world_name_input.placeholder_text = "Nome do mundo (novo save)..."
	_world_name_input.max_length = SaveManager.MAX_NAME_LENGTH if SaveManager else 28
	_world_name_input.custom_minimum_size = Vector2(0.0, 17.0)
	SaveSlotsPanelScript.style_line_edit(_world_name_input)
	_world_name_input.text_changed.connect(func(_txt: String) -> void:
		if not _selected_save_id.is_empty():
			_selected_save_id = ""
			_refresh_saved_worlds()
	)
	_host_section.add_child(_world_name_input)

	_saved_worlds_scroll = ScrollContainer.new()
	_saved_worlds_scroll.custom_minimum_size = Vector2(CONTENT_WIDTH, 54.0)
	_saved_worlds_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_saved_worlds_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_host_section.add_child(_saved_worlds_scroll)

	_saved_worlds_box = VBoxContainer.new()
	_saved_worlds_box.custom_minimum_size = Vector2(CONTENT_WIDTH - 8.0, 0.0)
	_saved_worlds_box.add_theme_constant_override("separation", 3)
	_saved_worlds_scroll.add_child(_saved_worlds_box)

	var host_actions := HBoxContainer.new()
	host_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	host_actions.add_theme_constant_override("separation", 6)
	_host_section.add_child(host_actions)
	host_actions.add_child(SaveSlotsPanelScript.make_accent_button("Criar Sala", _on_host_pressed, 96.0, "play"))
	host_actions.add_child(SettingsPanelsScript.make_button("Voltar", _on_back_pressed, 82.0, 18.0, 8))

	# Join Section
	_join_section = VBoxContainer.new()
	_join_section.add_theme_constant_override("separation", 5)
	_join_section.visible = false
	_setup_view.add_child(_join_section)

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 4)
	_join_section.add_child(code_row)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "XXXX-XXXX-XXXXX"
	_code_input.max_length = 20
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_input.custom_minimum_size = Vector2(0.0, 18.0)
	SaveSlotsPanelScript.style_line_edit(_code_input)
	_code_input.text_submitted.connect(func(_txt: String) -> void: _on_join_pressed())
	code_row.add_child(_code_input)

	code_row.add_child(SettingsPanelsScript.make_button("Colar", _on_paste_code, 42.0, 18.0, 7))

	var join_actions := HBoxContainer.new()
	join_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	join_actions.add_theme_constant_override("separation", 6)
	_join_section.add_child(join_actions)
	join_actions.add_child(SaveSlotsPanelScript.make_accent_button("Entrar", _on_join_pressed, 96.0, "play"))
	join_actions.add_child(SettingsPanelsScript.make_button("Voltar", _on_back_pressed, 82.0, 18.0, 8))

	_status_lbl = Label.new()
	_status_lbl.custom_minimum_size = Vector2(CONTENT_WIDTH, 0.0)
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	_status_lbl.add_theme_font_size_override("font_size", 7)
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.80, 0.56, 1.0))
	_setup_view.add_child(_status_lbl)

	# --- Lobby View (Sala ativa antes de entrar na partida) ---
	_lobby_view = VBoxContainer.new()
	_lobby_view.add_theme_constant_override("separation", 5)
	_lobby_view.visible = false
	outer.add_child(_lobby_view)

	var lobby_hdr := HBoxContainer.new()
	lobby_hdr.add_theme_constant_override("separation", 4)
	_lobby_view.add_child(lobby_hdr)

	var lobby_title := Label.new()
	lobby_title.text = "Sala Multiplayer"
	lobby_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_title.add_theme_font_size_override("font_size", 10)
	lobby_title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
	lobby_hdr.add_child(lobby_title)

	lobby_hdr.add_child(SettingsPanelsScript.make_button("X", _on_leave_lobby_pressed, 18.0, 16.0, 8))

	var code_box := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.12, 0.08, 0.12, 0.92)
	csb.border_color = Color(0.76, 0.62, 0.44, 0.95)
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(4)
	csb.set_content_margin_all(5)
	code_box.add_theme_stylebox_override("panel", csb)
	_lobby_view.add_child(code_box)

	var code_inner := HBoxContainer.new()
	code_inner.add_theme_constant_override("separation", 5)
	code_box.add_child(code_inner)

	_lobby_code_lbl = Label.new()
	_lobby_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lobby_code_lbl.add_theme_font_size_override("font_size", 10)
	_lobby_code_lbl.add_theme_color_override("font_color", Color(1.0, 0.89, 0.48, 1.0))
	code_inner.add_child(_lobby_code_lbl)

	_lobby_copy_btn = SettingsPanelsScript.make_button("Copiar", _on_copy_lobby_code, 52.0, 16.0, 7)
	code_inner.add_child(_lobby_copy_btn)

	_lobby_players_box = VBoxContainer.new()
	_lobby_players_box.add_theme_constant_override("separation", 3)
	_lobby_view.add_child(_lobby_players_box)

	var lobby_actions := HBoxContainer.new()
	lobby_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	lobby_actions.add_theme_constant_override("separation", 6)
	_lobby_view.add_child(lobby_actions)

	_lobby_start_btn = SaveSlotsPanelScript.make_accent_button("Iniciar", _on_start_hosted_pressed, 92.0, "play")
	lobby_actions.add_child(_lobby_start_btn)

	_lobby_leave_btn = SaveSlotsPanelScript.make_accent_button("Fechar Sala", _on_leave_lobby_pressed, 92.0, "danger")
	lobby_actions.add_child(_lobby_leave_btn)


func _make_tab_btn(label_text: String, tab_id: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(72.0, 16.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 8)
	btn.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -4.0)
		set_tab(tab_id)
	)
	return btn


func set_tab(tab_id: String) -> void:
	_active_tab = "join" if tab_id == "join" else "host"
	if _host_section:
		_host_section.visible = (_active_tab == "host")
	if _join_section:
		_join_section.visible = (_active_tab == "join")
	if _tab_host_btn:
		_tab_host_btn.add_theme_stylebox_override("normal", _tab_active_style if _active_tab == "host" else _tab_idle_style)
		_tab_host_btn.add_theme_stylebox_override("hover", _tab_active_style)
		_tab_host_btn.add_theme_stylebox_override("focus", _tab_active_style)
	if _tab_join_btn:
		_tab_join_btn.add_theme_stylebox_override("normal", _tab_active_style if _active_tab == "join" else _tab_idle_style)
		_tab_join_btn.add_theme_stylebox_override("hover", _tab_active_style)
		_tab_join_btn.add_theme_stylebox_override("focus", _tab_active_style)
	_fit_size()


func get_active_tab() -> String:
	return _active_tab


func get_selected_host_save_id() -> String:
	return _selected_save_id


func get_new_world_name() -> String:
	return _world_name_input.text if _world_name_input else ""


func show_status(msg: String, is_error: bool = false) -> void:
	if _status_lbl == null:
		return
	_status_lbl.text = msg
	_status_lbl.visible = not msg.is_empty()
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.56, 1.0) if is_error else Color(0.95, 0.90, 0.72, 1.0))
	_fit_size()


func refresh() -> void:
	if MultiplayerManager == null:
		return
	var in_lobby := MultiplayerManager.is_multiplayer_active() and MultiplayerManager.state == MultiplayerManager.SessionState.LOBBY
	if _setup_view:
		_setup_view.visible = not in_lobby
	if _lobby_view:
		_lobby_view.visible = in_lobby

	if in_lobby:
		_lobby_code_lbl.text = MultiplayerManager.get_room_code()
		_lobby_copy_btn.text = "Copiar"
		_lobby_start_btn.visible = MultiplayerManager.is_host()
		_lobby_leave_btn.text = "Fechar Sala" if MultiplayerManager.is_host() else "Sair da Sala"
		_populate_player_list(_lobby_players_box, MultiplayerManager.is_host())
	else:
		_refresh_saved_worlds()
		if MultiplayerManager.state == MultiplayerManager.SessionState.CONNECTING:
			show_status("Conectando...", false)
	_fit_size()


func _refresh_saved_worlds() -> void:
	if _saved_worlds_box == null or _saved_worlds_scroll == null:
		return
	for child in _saved_worlds_box.get_children():
		child.queue_free()

	var saves: Array[Dictionary] = SaveManager.list_saves() if SaveManager else []
	_saved_worlds_scroll.visible = not saves.is_empty()
	if saves.is_empty():
		_selected_save_id = ""
		return

	var valid_sel := false
	for meta in saves:
		if String(meta.get("id", "")) == _selected_save_id:
			valid_sel = true
			break
	if not valid_sel:
		_selected_save_id = ""

	var new_btn := _make_world_pick_button("Novo Mundo", "", _selected_save_id.is_empty())
	_saved_worlds_box.add_child(new_btn)

	for meta in saves:
		var sid := String(meta.get("id", ""))
		var label_txt := "%s (%s)" % [String(meta.get("name", "Save")), String(meta.get("created_display", ""))]
		_saved_worlds_box.add_child(_make_world_pick_button(label_txt, sid, sid == _selected_save_id))

	var row_h := mini(3, saves.size() + 1) * 19.0
	_saved_worlds_scroll.custom_minimum_size = Vector2(CONTENT_WIDTH, clampf(row_h, 22.0, 58.0))


func _make_world_pick_button(text_str: String, save_id: String, selected: bool) -> Button:
	var btn := Button.new()
	btn.text = text_str
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.clip_text = true
	btn.custom_minimum_size = Vector2(CONTENT_WIDTH - 12.0, 16.0)
	btn.add_theme_font_size_override("font_size", 7)
	btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86, 1.0))
	var sb := _row_active_style if selected else _row_idle_style
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", _row_active_style)
	btn.add_theme_stylebox_override("focus", _row_active_style)
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -4.0)
		_selected_save_id = save_id
		if _world_name_input:
			_world_name_input.visible = save_id.is_empty()
		_refresh_saved_worlds()
		_fit_size()
	)
	return btn


func _on_host_pressed() -> void:
	show_status("", false)
	var pname := _name_input.text if _name_input else "Host"
	var res := MultiplayerManager.host_room(pname)
	if not bool(res.get("ok", false)):
		show_status(String(res.get("error", "Falha ao criar sala.")), true)
	else:
		refresh()


func _on_join_pressed() -> void:
	var raw_code := _code_input.text if _code_input else ""
	var pname := _name_input.text if _name_input else "Guardião"
	show_status("Conectando...", false)
	var res := MultiplayerManager.join_room(raw_code, pname)
	if not bool(res.get("ok", false)):
		show_status(String(res.get("error", "Código inválido.")), true)


func _on_paste_code() -> void:
	var clip := DisplayServer.clipboard_get().strip_edges()
	if _code_input and not clip.is_empty():
		_code_input.text = clip.substr(0, 20)


func _on_copy_lobby_code() -> void:
	var code := MultiplayerManager.get_room_code()
	if not code.is_empty():
		DisplayServer.clipboard_set(code)
		_lobby_copy_btn.text = "Copiado!"


func _on_start_hosted_pressed() -> void:
	if MultiplayerManager and MultiplayerManager.is_host():
		MultiplayerManager.start_hosted_game()


func _on_leave_lobby_pressed() -> void:
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", true)
	refresh()


func _on_back_pressed() -> void:
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", false)
	show_status("", false)
	back_requested.emit()


func _on_mp_state_changed(_arg: Variant = null) -> void:
	show_status("", false)
	refresh()


func _on_mp_room_closed(reason: String) -> void:
	refresh()
	if not reason.is_empty():
		show_status(reason, true)


func _on_mp_connection_failed(reason: String) -> void:
	refresh()
	show_status(reason, true)


func _fit_size() -> void:
	reset_size()
	call_deferred("reset_size")


static func _populate_player_list(container: VBoxContainer, can_kick: bool) -> void:
	if container == null:
		return
	for child in container.get_children():
		child.queue_free()

	var plist: Array[Dictionary] = MultiplayerManager.get_player_list() if MultiplayerManager else []
	for p in plist:
		var pid := int(p.get("peer_id", 0))
		var slot := int(p.get("slot", 0))
		var is_h := bool(p.get("is_host", false))
		var pname := String(p.get("name", "Jogador"))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		container.add_child(row)

		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(6.0, 6.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = MultiplayerManager.get_player_color(slot)
		row.add_child(dot)

		var lbl := Label.new()
		lbl.text = "%s%s" % [pname, " (Host)" if is_h else ""]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.89, 1.0))
		row.add_child(lbl)

		if can_kick and not is_h:
			var kick_btn := SettingsPanelsScript.make_button("Expulsar", func() -> void:
				MultiplayerManager.kick_peer(pid)
			, 50.0, 14.0, 7)
			row.add_child(kick_btn)


static func create_in_game_room_panel(on_back: Callable) -> PanelContainer:
	var panel := SettingsPanelsScript.make_panel(Color(0.16, 0.11, 0.15, 0.94), Color(0.86, 0.72, 0.56, 0.96))
	panel.name = "InGameRoomPanel"

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(226.0, 0.0)
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "Sala"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
	hdr.add_child(title)

	hdr.add_child(SettingsPanelsScript.make_button("X", on_back, 18.0, 16.0, 8))

	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 4)
	vbox.add_child(code_row)

	var code_lbl := Label.new()
	code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	code_lbl.add_theme_font_size_override("font_size", 9)
	code_lbl.add_theme_color_override("font_color", Color(1.0, 0.89, 0.48, 1.0))
	code_row.add_child(code_lbl)

	var copy_btn := SettingsPanelsScript.make_button("Copiar", func() -> void: pass, 54.0, 16.0, 7)
	copy_btn.pressed.connect(func() -> void:
		var c := MultiplayerManager.get_room_code() if MultiplayerManager else ""
		if not c.is_empty():
			DisplayServer.clipboard_set(c)
			copy_btn.text = "Copiado!"
	)
	code_row.add_child(copy_btn)

	var players_box := VBoxContainer.new()
	players_box.add_theme_constant_override("separation", 3)
	vbox.add_child(players_box)

	var refresh_fn := func() -> void:
		if MultiplayerManager == null or not is_instance_valid(panel):
			return
		code_lbl.text = MultiplayerManager.get_room_code()
		copy_btn.text = "Copiar"
		_populate_player_list(players_box, MultiplayerManager.is_host())
		panel.reset_size()

	if MultiplayerManager:
		MultiplayerManager.players_changed.connect(refresh_fn)
		panel.tree_exiting.connect(func() -> void:
			if MultiplayerManager and MultiplayerManager.players_changed.is_connected(refresh_fn):
				MultiplayerManager.players_changed.disconnect(refresh_fn)
		)
	panel.visibility_changed.connect(func() -> void:
		if panel.visible:
			refresh_fn.call()
	)
	refresh_fn.call()

	var back_center := CenterContainer.new()
	vbox.add_child(back_center)
	back_center.add_child(SettingsPanelsScript.make_button("Voltar", on_back, 96.0, 18.0, 8))
	return panel
