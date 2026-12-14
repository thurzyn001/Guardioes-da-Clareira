class_name PauseMenuController
extends CenterContainer
## Manages the in-game Pause menu along with Sounds, Controls, and Credits subpanels.

signal pause_toggled(is_paused: bool)

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

var _pause_panel: PanelContainer
var _sound_panel: PanelContainer
var _display_panel: PanelContainer
var _controls_panel: PanelContainer
var _credits_panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panels()
	hide_all()


func _build_panels() -> void:
	_pause_panel = SettingsPanels.make_panel()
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
	pause_vbox.add_child(SettingsPanels.make_button("Música e Sons", func() -> void: show_subpanel(_sound_panel), 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Vídeo e Tela", func() -> void: show_subpanel(_display_panel), 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Controles", func() -> void: show_subpanel(_controls_panel), 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Créditos", func() -> void: show_subpanel(_credits_panel), 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Menu Principal", _go_to_main_menu, 138.0, 18.0))
	pause_vbox.add_child(SettingsPanels.make_button("Sair do Jogo", _quit_game, 138.0, 18.0))

	_sound_panel = SettingsPanels.create_sound_panel(func() -> void: show_subpanel(_pause_panel))
	add_child(_sound_panel)

	_display_panel = SettingsPanels.create_display_panel(func() -> void: show_subpanel(_pause_panel))
	add_child(_display_panel)

	_controls_panel = SettingsPanels.create_controls_panel(func() -> void: show_subpanel(_pause_panel))
	add_child(_controls_panel)

	_credits_panel = SettingsPanels.create_credits_panel(func() -> void: show_subpanel(_pause_panel))
	add_child(_credits_panel)


func hide_all() -> void:
	_pause_panel.visible = false
	_sound_panel.visible = false
	_display_panel.visible = false
	_controls_panel.visible = false
	_credits_panel.visible = false


func show_subpanel(target: PanelContainer) -> void:
	_pause_panel.visible = (target == _pause_panel)
	_sound_panel.visible = (target == _sound_panel)
	_display_panel.visible = (target == _display_panel)
	_controls_panel.visible = (target == _controls_panel)
	_credits_panel.visible = (target == _credits_panel)
	SettingsPanels.focus_first_button(target)


func handle_cancel() -> bool:
	if _sound_panel.visible or _display_panel.visible or _controls_panel.visible or _credits_panel.visible:
		show_subpanel(_pause_panel)
		return true
	toggle_pause()
	return true


func toggle_pause() -> void:
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	if next_paused:
		show_subpanel(_pause_panel)
	else:
		hide_all()
	pause_toggled.emit(next_paused)


func _go_to_main_menu() -> void:
	Inventory.toggle_inventory(0)
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _quit_game() -> void:
	get_tree().paused = false
	get_tree().quit()
