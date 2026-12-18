extends Control
## Main menu with animated meadow backdrop, contextual Continue/New Game save flow,
## unified tabbed Options panel, and Quit button.

const GAME_SCENE := "res://scenes/main.tscn"
const WORLD_TILESET := preload("res://resources/world_tileset.tres")
const TREE_TEX := preload("res://assets/sprites/tree.png")
const ROCK_TEX := preload("res://assets/sprites/rock.png")
const PLAYER_FRAMES := preload("res://resources/player_frames.tres")
const ICON_TEX := preload("res://assets/icon.png")
const SaveSlotsPanelScript := preload("res://scripts/save_slots_panel.gd")
const SettingsTabbedPanelScript := preload("res://scripts/settings_tabbed_panel.gd")
const MultiplayerPanelScript := preload("res://scripts/multiplayer_panel.gd")

var _main_card: PanelContainer
var _new_save_panel: PanelContainer
var _new_save_input: LineEdit
var _saves_panel: SaveSlotsPanel
var _options_panel: SettingsTabbedPanel
var _multiplayer_panel: MultiplayerPanel
var _continue_button: Button
var _new_game_button: Button
var _multiplayer_button: Button


func _ready() -> void:
	_build_backdrop()
	_build_menu_ui()
	if SaveManager and not SaveManager.saves_changed.is_connected(_refresh_save_buttons):
		SaveManager.saves_changed.connect(_refresh_save_buttons)
	if MultiplayerManager and not MultiplayerManager.game_started.is_connected(_on_multiplayer_game_started):
		MultiplayerManager.game_started.connect(_on_multiplayer_game_started)
	_refresh_save_buttons()
	if MultiplayerManager and not MultiplayerManager.last_disconnect_reason.is_empty():
		var reason := MultiplayerManager.last_disconnect_reason
		MultiplayerManager.last_disconnect_reason = ""
		_show_panel(_multiplayer_panel)
		_multiplayer_panel.show_status(reason, true)
	else:
		_show_panel(_main_card)


func _exit_tree() -> void:
	if SaveManager and SaveManager.saves_changed.is_connected(_refresh_save_buttons):
		SaveManager.saves_changed.disconnect(_refresh_save_buttons)
	if MultiplayerManager and MultiplayerManager.game_started.is_connected(_on_multiplayer_game_started):
		MultiplayerManager.game_started.disconnect(_on_multiplayer_game_started)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _main_card and not _main_card.visible:
		if _saves_panel and _saves_panel.visible and _saves_panel.has_active_inline_edit():
			_saves_panel.cancel_inline_edit()
			AudioManager.play_sfx("inv_move", 0.05, -4.0)
			get_viewport().set_input_as_handled()
			return
		if _multiplayer_panel and _multiplayer_panel.visible and MultiplayerManager and MultiplayerManager.is_multiplayer_active():
			MultiplayerManager.leave_room("", false)
		_show_panel(_main_card)
		AudioManager.play_sfx("inv_open", 0.05, -4.0)
		get_viewport().set_input_as_handled()


func _build_backdrop() -> void:
	var bg_layer := Node2D.new()
	add_child(bg_layer)

	var tilemap := TileMapLayer.new()
	tilemap.tile_set = WORLD_TILESET
	bg_layer.add_child(tilemap)

	for y in range(-2, 22):
		for x in range(-2, 34):
			var h := absi((x * 73856093) ^ (y * 19349663)) % 13
			var tile_x := 1 if h == 0 else (3 if h == 1 else (2 if h == 2 else 0))
			tilemap.set_cell(Vector2i(x, y), 0, Vector2i(tile_x, 0))

	for pos in [Vector2(66, 74), Vector2(414, 82), Vector2(88, 212), Vector2(394, 218)]:
		var tree := Sprite2D.new()
		tree.texture = TREE_TEX
		tree.position = pos
		bg_layer.add_child(tree)

	for pos in [Vector2(114, 152), Vector2(372, 158)]:
		var rock := Sprite2D.new()
		rock.texture = ROCK_TEX
		rock.position = pos
		bg_layer.add_child(rock)

	var hero := AnimatedSprite2D.new()
	hero.sprite_frames = PLAYER_FRAMES
	hero.animation = &"idle_down"
	hero.autoplay = "idle_down"
	hero.position = Vector2(124, 198)
	bg_layer.add_child(hero)


func _build_menu_ui() -> void:
	var ui_layer := CanvasLayer.new()
	add_child(ui_layer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ui_layer.add_child(center)

	_main_card = SettingsPanels.make_panel(Color(0.19, 0.13, 0.17, 0.94), Color(0.86, 0.71, 0.56, 1.0))
	_main_card.name = "MainMenuCard"
	center.add_child(_main_card)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(182, 0)
	vbox.add_theme_constant_override("separation", 4)
	_main_card.add_child(vbox)

	var icon_center := CenterContainer.new()
	vbox.add_child(icon_center)

	var icon_rect := TextureRect.new()
	icon_rect.texture = ICON_TEX
	icon_rect.custom_minimum_size = Vector2(32, 32)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_center.add_child(icon_rect)

	var title := Label.new()
	title.text = "Guardiões da Clareira"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.14, 0.09, 0.12, 1.0))
	title.add_theme_constant_override("outline_size", 2)
	vbox.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 2)
	vbox.add_child(spacer)

	_continue_button = SettingsPanels.make_button("Continuar", _on_continue_pressed, 148.0, 18.0)
	_continue_button.visible = false
	vbox.add_child(_continue_button)

	_new_game_button = SettingsPanels.make_button("Novo Jogo", _on_new_game_pressed, 148.0, 18.0)
	vbox.add_child(_new_game_button)

	_multiplayer_button = SettingsPanels.make_button("Multiplayer", func() -> void: _show_panel(_multiplayer_panel), 148.0, 18.0)
	vbox.add_child(_multiplayer_button)

	vbox.add_child(SettingsPanels.make_button("Opções", func() -> void: _show_panel(_options_panel), 148.0, 18.0))
	vbox.add_child(SettingsPanels.make_button("Sair", _on_quit_pressed, 148.0, 18.0))

	_build_new_save_panel(center)

	_saves_panel = SaveSlotsPanelScript.new()
	_saves_panel.save_selected.connect(_on_save_selected)
	_saves_panel.back_requested.connect(func() -> void: _show_panel(_main_card))
	center.add_child(_saves_panel)

	_multiplayer_panel = MultiplayerPanelScript.new()
	_multiplayer_panel.back_requested.connect(func() -> void: _show_panel(_main_card))
	center.add_child(_multiplayer_panel)

	_options_panel = SettingsTabbedPanelScript.new()
	_options_panel.back_requested.connect(func() -> void: _show_panel(_main_card))
	center.add_child(_options_panel)


func _build_new_save_panel(parent: Control) -> void:
	_new_save_panel = SettingsPanels.make_panel(Color(0.16, 0.11, 0.15, 0.92), Color(0.86, 0.72, 0.56, 0.96))
	_new_save_panel.name = "NewSavePanel"
	parent.add_child(_new_save_panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(216, 0)
	vbox.add_theme_constant_override("separation", 6)
	_new_save_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Novo Jogo"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
	header.add_child(title)

	header.add_child(SettingsPanels.make_button("X", func() -> void: _show_panel(_main_card), 18.0, 16.0, 8))

	_new_save_input = LineEdit.new()
	_new_save_input.placeholder_text = "Nome do save..."
	_new_save_input.max_length = SaveManager.MAX_NAME_LENGTH if SaveManager else 28
	_new_save_input.custom_minimum_size = Vector2(0.0, 18.0)
	SaveSlotsPanelScript.style_line_edit(_new_save_input)
	_new_save_input.text_submitted.connect(func(_text: String) -> void: _on_create_save_confirmed())
	vbox.add_child(_new_save_input)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 6)
	vbox.add_child(actions)

	actions.add_child(SaveSlotsPanelScript.make_accent_button("Criar", _on_create_save_confirmed, 84.0, "play"))
	actions.add_child(SettingsPanels.make_button("Voltar", func() -> void: _show_panel(_main_card), 84.0, 18.0, 8))


func _refresh_save_buttons() -> void:
	var has_saves := SaveManager != null and SaveManager.has_any_saves()
	if _continue_button:
		_continue_button.visible = has_saves
	if _main_card:
		_main_card.reset_size()


func _show_panel(target: PanelContainer) -> void:
	_main_card.visible = (target == _main_card)
	_new_save_panel.visible = (target == _new_save_panel)
	_saves_panel.visible = (target == _saves_panel)
	_multiplayer_panel.visible = (target == _multiplayer_panel)
	_options_panel.visible = (target == _options_panel)

	if target == _main_card:
		_refresh_save_buttons()
		if _continue_button and _continue_button.visible:
			_continue_button.grab_focus()
		elif _new_game_button:
			_new_game_button.grab_focus()
	elif target == _new_save_panel:
		if _new_save_input:
			_new_save_input.text = ""
			_new_save_input.grab_focus()
		_new_save_panel.reset_size()
	elif target == _saves_panel:
		_saves_panel.cancel_inline_edit()
		_saves_panel.refresh()
		_saves_panel.focus_primary_control()
	elif target == _multiplayer_panel:
		_multiplayer_panel.refresh()
		SettingsPanels.focus_first_button(_multiplayer_panel)
	elif target == _options_panel:
		_options_panel.set_tab(_options_panel.get_active_tab(), true)
	else:
		SettingsPanels.focus_first_button(target)


func _on_continue_pressed() -> void:
	_show_panel(_saves_panel)


func _on_new_game_pressed() -> void:
	_show_panel(_new_save_panel)


func _on_create_save_confirmed() -> void:
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", false)
	if SaveManager == null:
		return
	var raw_name := _new_save_input.text if _new_save_input else ""
	var meta := SaveManager.create_new_save(raw_name)
	if meta.is_empty():
		return
	Inventory.reset_to_default()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_save_selected(save_id: String) -> void:
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", false)
	if SaveManager == null or not SaveManager.prepare_load_save(save_id):
		return
	Inventory.reset_to_default()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_multiplayer_game_started() -> void:
	if MultiplayerManager == null:
		return
	if MultiplayerManager.is_host():
		if SaveManager:
			var sel_id := _multiplayer_panel.get_selected_host_save_id() if _multiplayer_panel else ""
			if not sel_id.is_empty() and SaveManager.prepare_load_save(sel_id):
				pass
			else:
				var world_name := _multiplayer_panel.get_new_world_name() if _multiplayer_panel else ""
				SaveManager.create_new_save(world_name)
	else:
		if SaveManager:
			SaveManager.clear_active_session()
	Inventory.reset_to_default()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", false)
	get_tree().quit()
