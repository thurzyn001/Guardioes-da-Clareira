extends Control
## Main menu with animated meadow backdrop, Start, Sounds, Controls, Credits, and Quit buttons.

const GAME_SCENE := "res://scenes/main.tscn"
const WORLD_TILESET := preload("res://resources/world_tileset.tres")
const TREE_TEX := preload("res://assets/sprites/tree.png")
const ROCK_TEX := preload("res://assets/sprites/rock.png")
const PLAYER_FRAMES := preload("res://resources/player_frames.tres")
const ICON_TEX := preload("res://assets/icon.png")

var _main_card: PanelContainer
var _sound_panel: PanelContainer
var _display_panel: PanelContainer
var _controls_panel: PanelContainer
var _credits_panel: PanelContainer
var _start_button: Button


func _ready() -> void:
	_build_backdrop()
	_build_menu_ui()
	_show_panel(_main_card)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _main_card and not _main_card.visible:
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
	center.add_child(_main_card)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(176, 0)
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
	title.text = "ProjetoSemNome"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.14, 0.09, 0.12, 1.0))
	title.add_theme_constant_override("outline_size", 2)
	vbox.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 2)
	vbox.add_child(spacer)

	_start_button = SettingsPanels.make_button("Iniciar", _on_start_pressed, 148.0, 18.0)
	vbox.add_child(_start_button)
	vbox.add_child(SettingsPanels.make_button("Música e Sons", func() -> void: _show_panel(_sound_panel), 148.0, 18.0))
	vbox.add_child(SettingsPanels.make_button("Vídeo e Tela", func() -> void: _show_panel(_display_panel), 148.0, 18.0))
	vbox.add_child(SettingsPanels.make_button("Controles", func() -> void: _show_panel(_controls_panel), 148.0, 18.0))
	vbox.add_child(SettingsPanels.make_button("Créditos", func() -> void: _show_panel(_credits_panel), 148.0, 18.0))
	vbox.add_child(SettingsPanels.make_button("Sair", _on_quit_pressed, 148.0, 18.0))

	_sound_panel = SettingsPanels.create_sound_panel(func() -> void: _show_panel(_main_card))
	center.add_child(_sound_panel)

	_display_panel = SettingsPanels.create_display_panel(func() -> void: _show_panel(_main_card))
	center.add_child(_display_panel)

	_controls_panel = SettingsPanels.create_controls_panel(func() -> void: _show_panel(_main_card))
	center.add_child(_controls_panel)

	_credits_panel = SettingsPanels.create_credits_panel(func() -> void: _show_panel(_main_card))
	center.add_child(_credits_panel)


func _show_panel(target: PanelContainer) -> void:
	_main_card.visible = (target == _main_card)
	_sound_panel.visible = (target == _sound_panel)
	_display_panel.visible = (target == _display_panel)
	_controls_panel.visible = (target == _controls_panel)
	_credits_panel.visible = (target == _credits_panel)
	if target == _main_card and _start_button:
		_start_button.grab_focus()
	else:
		SettingsPanels.focus_first_button(target)


func _on_start_pressed() -> void:
	Inventory.reset_to_default()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()
