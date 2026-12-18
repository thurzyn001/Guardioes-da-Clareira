class_name PauseMenuController
extends CenterContainer
## Manages the compact in-game Pause menu along with the unified tabbed Options panel.

signal pause_toggled(is_paused: bool)

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const SettingsTabbedPanelScript := preload("res://scripts/settings_tabbed_panel.gd")
const MultiplayerPanelScript := preload("res://scripts/multiplayer_panel.gd")

var _pause_panel: PanelContainer
var _options_panel: SettingsTabbedPanel
var _room_panel: PanelContainer
var _room_button: Button
var _save_button: Button
var _menu_button: Button
var _is_open: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panels()
	hide_all()


func is_menu_open() -> bool:
	return _is_open or (get_tree() != null and get_tree().paused)


func _build_panels() -> void:
	_pause_panel = SettingsPanels.make_panel()
	_pause_panel.name = "PausePanel"
	add_child(_pause_panel)

	var pause_vbox := VBoxContainer.new()
	pause_vbox.custom_minimum_size = Vector2(146, 0)
	pause_vbox.add_theme_constant_override("separation", 4)
	_pause_panel.add_child(pause_vbox)

	var pause_title := Label.new()
	pause_title.text = "Pausa"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 11)
	pause_title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
	pause_vbox.add_child(pause_title)

	pause_vbox.add_child(SettingsPanels.make_button("Continuar", toggle_pause, 138.0, 18.0))
	_room_button = SettingsPanels.make_button("Sala", func() -> void: show_subpanel(_room_panel), 138.0, 18.0)
	_room_button.visible = false
	pause_vbox.add_child(_room_button)
	_save_button = SettingsPanels.make_button("Salvar Jogo", _on_save_pressed, 138.0, 18.0)
	pause_vbox.add_child(_save_button)
	pause_vbox.add_child(SettingsPanels.make_button("Opções", func() -> void: show_subpanel(_options_panel), 138.0, 18.0))
	_menu_button = SettingsPanels.make_button("Menu Principal", _go_to_main_menu, 138.0, 18.0)
	pause_vbox.add_child(_menu_button)
	pause_vbox.add_child(SettingsPanels.make_button("Sair do Jogo", _quit_game, 138.0, 18.0))

	_options_panel = SettingsTabbedPanelScript.new()
	_options_panel.back_requested.connect(func() -> void: show_subpanel(_pause_panel))
	add_child(_options_panel)

	_room_panel = MultiplayerPanelScript.create_in_game_room_panel(func() -> void: show_subpanel(_pause_panel))
	add_child(_room_panel)


func hide_all() -> void:
	_is_open = false
	_pause_panel.visible = false
	_options_panel.visible = false
	if _room_panel:
		_room_panel.visible = false
	if MultiplayerManager:
		MultiplayerManager.local_menu_open = false


func show_subpanel(target: PanelContainer) -> void:
	_pause_panel.visible = (target == _pause_panel)
	_options_panel.visible = (target == _options_panel)
	if _room_panel:
		_room_panel.visible = (target == _room_panel)
	if target == _options_panel:
		_options_panel.set_tab(_options_panel.get_active_tab(), true)
	else:
		SettingsPanels.focus_first_button(target)


func handle_cancel() -> bool:
	if _options_panel.visible or (_room_panel and _room_panel.visible):
		show_subpanel(_pause_panel)
		return true
	toggle_pause()
	return true


func toggle_pause() -> void:
	var mp_active := MultiplayerManager != null and MultiplayerManager.is_multiplayer_active()
	var next_open := not is_menu_open()
	_is_open = next_open

	if mp_active:
		# Never freeze SceneTree in multiplayer so ENet packets and remote players stay live
		get_tree().paused = false
		MultiplayerManager.local_menu_open = next_open
	else:
		get_tree().paused = next_open
		if MultiplayerManager:
			MultiplayerManager.local_menu_open = false

	if next_open:
		if _room_button:
			_room_button.visible = mp_active
		if _save_button:
			_save_button.visible = (not mp_active) or MultiplayerManager.is_host()
			_save_button.text = "Salvar Jogo"
		if _menu_button:
			if mp_active:
				_menu_button.text = "Encerrar Sala" if MultiplayerManager.is_host() else "Sair da Sala"
			else:
				_menu_button.text = "Menu Principal"
		_pause_panel.reset_size()
		show_subpanel(_pause_panel)
	else:
		hide_all()
	pause_toggled.emit(next_open)


func _on_save_pressed() -> void:
	if SaveManager == null or (MultiplayerManager and MultiplayerManager.is_client()):
		return
	var saved := SaveManager.save_current_game()
	if _save_button:
		_save_button.text = "Salvo!" if saved else "Erro ao salvar"
		if is_inside_tree() and get_tree() != null:
			var timer := get_tree().create_timer(1.4, true)
			timer.timeout.connect(func() -> void:
				if is_instance_valid(_save_button):
					_save_button.text = "Salvar Jogo"
			)


func _go_to_main_menu() -> void:
	var is_guest := MultiplayerManager != null and MultiplayerManager.is_client()
	if not is_guest and SaveManager and not SaveManager.active_save_id.is_empty():
		SaveManager.save_current_game()
		SaveManager.clear_pending_load()
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", false)
	hide_all()
	Inventory.toggle_inventory(0)
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _quit_game() -> void:
	var is_guest := MultiplayerManager != null and MultiplayerManager.is_client()
	if not is_guest and SaveManager and not SaveManager.active_save_id.is_empty():
		SaveManager.save_current_game()
	if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
		MultiplayerManager.leave_room("", false)
	hide_all()
	get_tree().paused = false
	get_tree().quit()
