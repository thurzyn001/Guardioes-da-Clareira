class_name PauseMenuController
extends CenterContainer
## Manages the compact in-game Pause menu along with the unified tabbed Options panel.

signal pause_toggled(is_paused: bool)

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const SettingsTabbedPanelScript := preload("res://scripts/settings_tabbed_panel.gd")

var _pause_panel: PanelContainer
var _options_panel: SettingsTabbedPanel
var _save_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panels()
	hide_all()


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
	_save_button = SettingsPanels.make_button("Salvar Jogo", _on_save_pressed, 138.0, 18.0)
	pause_vbox.add_child(_save_button)
	pause_vbox.add_child(SettingsPanels.make_button("Opções", func() -> void: show_subpanel(_options_panel), 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Menu Principal", _go_to_main_menu, 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Sair do Jogo", _quit_game, 138.0, 18.0))

	_options_panel = SettingsTabbedPanelScript.new()
	_options_panel.back_requested.connect(func() -> void: show_subpanel(_pause_panel))
	add_child(_options_panel)


func hide_all() -> void:
	_pause_panel.visible = false
	_options_panel.visible = false


func show_subpanel(target: PanelContainer) -> void:
	_pause_panel.visible = (target == _pause_panel)
	_options_panel.visible = (target == _options_panel)
	if target == _options_panel:
		_options_panel.set_tab(_options_panel.get_active_tab(), true)
	else:
		SettingsPanels.focus_first_button(target)


func handle_cancel() -> bool:
	if _options_panel.visible:
		show_subpanel(_pause_panel)
		return true
	toggle_pause()
	return true


func toggle_pause() -> void:
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	if next_paused:
		if _save_button:
			_save_button.text = "Salvar Jogo"
		show_subpanel(_pause_panel)
	else:
		hide_all()
	pause_toggled.emit(next_paused)


func _on_save_pressed() -> void:
	if SaveManager == null:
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
	if SaveManager and not SaveManager.active_save_id.is_empty():
		SaveManager.save_current_game()
		SaveManager.clear_pending_load()
	Inventory.toggle_inventory(0)
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _quit_game() -> void:
	if SaveManager and not SaveManager.active_save_id.is_empty():
		SaveManager.save_current_game()
	get_tree().paused = false
	get_tree().quit()
