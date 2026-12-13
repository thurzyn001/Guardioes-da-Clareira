class_name LoreSign
extends Node2D
## Wooden signboard that types out a lore note or warning inside an auto-scrolling dialogue box.

signal sign_read(sign_id: String)

const SIGN_TEX := preload("res://assets/sprites/lore_sign.png")

const POEM_TEXT := """\"Alem deste muro de pedra e de musgo,
os altos pinheiros escondem o breu.
Mil olhos amarelos vigiam no escuro
o menor descuido de quem se perdeu.

As luzes no muro seguram o que espreita,
mantendo a clareira em paz e seguranca.
Jamais entre ai sem levar uma luz —
quem vai no escuro nao volta a bonanca.\""""

const CHARS_PER_SECOND: float = 28.0

@export var sign_id: String = "north_gate"
@export var header_text: String = "Aqui diz:"
@export var lore_text: String = POEM_TEXT

var has_been_read: bool = false

var _prompt_label: Label
var _dialog_layer: CanvasLayer
var _dialog_panel: PanelContainer
var _header_lbl: Label
var _scroll: ScrollContainer
var _poem_lbl: Label
var _hint_btn: Button
var _is_open: bool = false
var _is_typing: bool = false
var _player_near: bool = false
var _char_float: float = 0.0
var _shown_chars: int = 0
var _blip_counter: int = 0
var _need_scroll_bottom: bool = false


func setup(p_id: String, p_header: String, p_text: String) -> void:
	sign_id = p_id
	header_text = p_header
	lore_text = p_text
	if _header_lbl:
		_header_lbl.text = header_text


func _ready() -> void:
	add_to_group("lore_signs")
	_build_sign_node()
	_build_dialog_ui()


func _build_sign_node() -> void:
	var sprite := Sprite2D.new()
	sprite.texture = SIGN_TEX
	sprite.position = Vector2(0.0, -7.0)
	add_child(sprite)

	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 5.0
	col.shape = shape
	body.add_child(col)
	add_child(body)

	_prompt_label = Label.new()
	_prompt_label.text = "[F / Clique] Ler"
	_prompt_label.position = Vector2(-28.0, -24.0)
	_prompt_label.custom_minimum_size = Vector2(56.0, 12.0)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_prompt_label.add_theme_font_size_override("font_size", 7)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 1.0))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.14, 0.96))
	_prompt_label.add_theme_constant_override("outline_size", 2)
	_prompt_label.visible = false
	_prompt_label.z_index = 25
	add_child(_prompt_label)


func _build_dialog_ui() -> void:
	_dialog_layer = CanvasLayer.new()
	_dialog_layer.layer = 18
	_dialog_layer.visible = false
	add_child(_dialog_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_dialog_layer.add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.05, 0.04, 0.07, 0.38)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _is_typing:
				_finish_typing()
			else:
				close_poem()
	)
	root.add_child(backdrop)

	var anchor := Control.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.offset_top = -124
	anchor.offset_bottom = -12
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(anchor)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(center)

	_dialog_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.13, 0.15, 0.96)
	style.border_color = Color(0.76, 0.58, 0.42, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.content_margin_left = 10
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_dialog_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_dialog_panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(240, 0)
	vbox.add_theme_constant_override("separation", 4)
	_dialog_panel.add_child(vbox)

	_header_lbl = Label.new()
	_header_lbl.text = header_text
	_header_lbl.add_theme_font_size_override("font_size", 10)
	_header_lbl.add_theme_color_override("font_color", Color(1.0, 0.87, 0.52, 1.0))
	vbox.add_child(_header_lbl)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(236, 54)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(_scroll)

	_poem_lbl = Label.new()
	_poem_lbl.custom_minimum_size = Vector2(224, 0)
	_poem_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_poem_lbl.text = ""
	_poem_lbl.add_theme_font_size_override("font_size", 8)
	_poem_lbl.add_theme_color_override("font_color", Color(0.96, 0.93, 0.87, 1.0))
	_scroll.add_child(_poem_lbl)

	var hint_row := HBoxContainer.new()
	hint_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(hint_row)

	_hint_btn = SettingsPanels.make_button("Pular [F]", _on_action_btn, 84.0, 15.0, 7)
	_hint_btn.focus_mode = Control.FOCUS_NONE
	hint_row.add_child(_hint_btn)


func _on_action_btn() -> void:
	if _is_typing:
		_finish_typing()
	else:
		close_poem()


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if not player or not is_instance_valid(player):
		_player_near = false
		_prompt_label.visible = false
	else:
		var dist := player.global_position.distance_to(global_position)
		var reading_other := bool(player.get("is_reading_sign")) and not _is_open
		_player_near = dist <= 36.0 and not Inventory.is_inventory_open and not get_tree().paused and not reading_other
		_prompt_label.visible = _player_near and not _is_open

	if _is_open and _is_typing:
		_char_float += delta * CHARS_PER_SECOND
		var target_chars := mini(lore_text.length(), int(floorf(_char_float)))
		if target_chars > _shown_chars:
			var newly_added := lore_text.substr(_shown_chars, target_chars - _shown_chars)
			_shown_chars = target_chars
			_poem_lbl.text = lore_text.substr(0, _shown_chars)
			_need_scroll_bottom = true
			for idx in range(newly_added.length()):
				var ch := newly_added[idx]
				if ch != " " and ch != "\n" and ch != "\"":
					_blip_counter += 1
					if _blip_counter % 2 == 1:
						AudioManager.play_sfx("speech_blip", 0.16, -9.0)
			if _shown_chars >= lore_text.length():
				_finish_typing()

	if _need_scroll_bottom:
		_need_scroll_bottom = false
		_scroll_to_bottom.call_deferred()


func _scroll_to_bottom() -> void:
	if _scroll and _scroll.get_v_scroll_bar():
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _unhandled_input(event: InputEvent) -> void:
	if Inventory.is_inventory_open or get_tree().paused:
		return

	if _is_open:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("inventory"):
			close_poem()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("interact") or event.is_action_pressed("jump"):
			if _is_typing:
				_finish_typing()
			else:
				close_poem()
			get_viewport().set_input_as_handled()
		return

	if not _player_near:
		return

	var player := get_tree().get_first_node_in_group("player")
	if player and bool(player.get("is_reading_sign")):
		return

	var clicked_sign := false
	if event is InputEventMouseButton and ev_is_left_click(event):
		var mouse_world := get_global_mouse_position()
		if mouse_world.distance_to(global_position + Vector2(0.0, -6.0)) <= 16.0:
			clicked_sign = true

	if clicked_sign or event.is_action_pressed("interact"):
		open_poem()
		get_viewport().set_input_as_handled()


func ev_is_left_click(event: InputEventMouseButton) -> bool:
	return event.pressed and event.button_index == MOUSE_BUTTON_LEFT


func open_poem() -> void:
	if _is_open:
		return
	_is_open = true
	_is_typing = true
	_char_float = 0.0
	_shown_chars = 0
	_blip_counter = 0
	_header_lbl.text = header_text
	_poem_lbl.text = ""
	_scroll.scroll_vertical = 0
	_hint_btn.text = "Pular [F]"
	_dialog_layer.visible = true
	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = true
	has_been_read = true
	sign_read.emit(sign_id)
	AudioManager.play_sfx("inv_open", 0.08, -5.0)


func _finish_typing() -> void:
	_is_typing = false
	_shown_chars = lore_text.length()
	_poem_lbl.text = lore_text
	_hint_btn.text = "Fechar [F / Esc]"
	_scroll_to_bottom.call_deferred()


func close_poem() -> void:
	if not _is_open:
		return
	_is_open = false
	_is_typing = false
	_dialog_layer.visible = false
	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = false
	AudioManager.play_sfx("inv_open", 0.10, -7.0)
