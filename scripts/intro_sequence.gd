class_name IntroSequence
extends CanvasLayer
## Opening wake-up animation and inner monologue played when entering the clearing.

signal intro_started
signal intro_finished

const PLAYER_PORTRAIT := preload("res://assets/sprites/player.png")
const CHARS_PER_SECOND: float = 44.0
const MONOLOGUE_LINES: Array[String] = [
	"Hã... minha cabeça... Onde eu estou?",
	"Que clareira é essa? Não me lembro de como vim parar aqui... nem do que aconteceu.",
	"Acho melhor dar uma volta e explorar a clareira para descobrir alguma pista.",
]

enum Phase { IDLE, WAKE_ANIM, DIALOGUE, DONE }

var _phase: int = Phase.IDLE
var _active: bool = false
var _fade_rect: ColorRect
var _dialog_anchor: MarginContainer
var _dialog_panel: PanelContainer
var _body_lbl: Label
var _hint_lbl: Label

var _player: Node2D = null
var _anim_tween: Tween = null
var _line_index: int = 0
var _char_float: float = 0.0
var _shown_chars: int = 0
var _is_typing: bool = false
var _blip_counter: int = 0


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("intro_sequence")
	_build_ui()
	visible = false
	call_deferred("start_intro")


func is_active() -> bool:
	return _active


func get_phase() -> int:
	return _phase


func get_current_line_index() -> int:
	return _line_index


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.05, 0.04, 0.08, 1.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade_rect)

	_dialog_anchor = MarginContainer.new()
	_dialog_anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_dialog_anchor.offset_top = -76
	_dialog_anchor.offset_bottom = -10
	_dialog_anchor.add_theme_constant_override("margin_left", 58)
	_dialog_anchor.add_theme_constant_override("margin_right", 58)
	_dialog_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog_anchor.visible = false
	root.add_child(_dialog_anchor)

	_dialog_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.11, 0.16, 0.95)
	sb.border_color = Color(0.88, 0.74, 0.56, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(7)
	_dialog_panel.add_theme_stylebox_override("panel", sb)
	_dialog_anchor.add_child(_dialog_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_dialog_panel.add_child(hbox)

	var portrait_frame := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.24, 0.17, 0.22, 1.0)
	psb.border_color = Color(0.68, 0.54, 0.44, 1.0)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(4)
	psb.set_content_margin_all(4)
	portrait_frame.add_theme_stylebox_override("panel", psb)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(portrait_frame)

	var portrait := TextureRect.new()
	portrait.texture = PLAYER_PORTRAIT
	portrait.custom_minimum_size = Vector2(26, 26)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_frame.add_child(portrait)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	hbox.add_child(text_col)

	var speaker_lbl := Label.new()
	speaker_lbl.text = "Você"
	speaker_lbl.add_theme_font_size_override("font_size", 8)
	speaker_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52, 1.0))
	text_col.add_child(speaker_lbl)

	_body_lbl = Label.new()
	_body_lbl.custom_minimum_size = Vector2(260, 24)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_size_override("font_size", 8)
	_body_lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.89, 1.0))
	text_col.add_child(_body_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.text = "[Espaço / Clique] Continuar  •  [Esc] Pular"
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_lbl.add_theme_font_size_override("font_size", 6)
	_hint_lbl.add_theme_color_override("font_color", Color(0.84, 0.77, 0.68, 0.90))
	text_col.add_child(_hint_lbl)


func start_intro() -> void:
	if _phase != Phase.IDLE:
		return
	var tree := get_tree()
	if tree == null:
		return
	_player = tree.get_first_node_in_group("player") as Node2D
	if _player == null or not is_instance_valid(_player):
		_phase = Phase.DONE
		_active = false
		intro_finished.emit()
		return

	var skip_for_mp := MultiplayerManager != null and MultiplayerManager.is_client()
	if skip_for_mp or (SaveManager and SaveManager.should_skip_intro()):
		_phase = Phase.DONE
		_active = false
		visible = false
		_dialog_anchor.visible = false
		_fade_rect.visible = false
		if "is_in_cutscene" in _player:
			_player.is_in_cutscene = false
		intro_finished.emit()
		return

	_active = true
	_phase = Phase.WAKE_ANIM
	visible = true
	_fade_rect.visible = true
	_fade_rect.modulate.a = 1.0
	_dialog_anchor.visible = false

	if "is_in_cutscene" in _player:
		_player.is_in_cutscene = true

	var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
	if anim_sprite:
		anim_sprite.flip_h = false
		anim_sprite.play("sleep_fall_down")
		anim_sprite.pause()
		anim_sprite.frame = 3

	var fx: Variant = _player.get("_fx")
	var cam := _player.get("camera") as Camera2D
	if fx != null:
		fx.target_zoom = 1.32
	if cam:
		cam.zoom = Vector2(1.32, 1.32)

	intro_started.emit()
	_play_wake_choreography()


func _play_wake_choreography() -> void:
	if _anim_tween:
		_anim_tween.kill()
	_anim_tween = create_tween()

	# 1. Gentle fade in from dark while lying on the grass
	_anim_tween.tween_property(_fade_rect, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_anim_tween.tween_interval(0.25)

	# 2. Stir & sit up groggily on the grass
	_anim_tween.tween_callback(func() -> void:
		if not _active or not is_instance_valid(_player):
			return
		var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
		if anim_sprite:
			anim_sprite.play("sit_down")
		AudioManager.play_sfx("grass_swish", 0.14, -10.0)
	)
	_anim_tween.tween_interval(0.65)

	# 3. Stand up and dust off grass/dirt while camera eases back to normal zoom
	_anim_tween.tween_callback(func() -> void:
		if not _active or not is_instance_valid(_player):
			return
		var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
		if anim_sprite:
			anim_sprite.play("dust_off_down")
		var dirt := _player.get("dirt_particles") as CPUParticles2D
		if dirt:
			dirt.restart()
			dirt.emitting = true
		var fx: Variant = _player.get("_fx")
		if fx != null:
			fx.target_zoom = 1.0
		AudioManager.play_sfx("dust_off", 0.10, -4.0)
	)
	_anim_tween.tween_interval(0.85)

	# 4. Look left, look right, then face forward confused
	_anim_tween.tween_callback(func() -> void:
		if not _active or not is_instance_valid(_player):
			return
		var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
		if anim_sprite:
			anim_sprite.flip_h = true
			anim_sprite.play("idle_side")
	)
	_anim_tween.tween_interval(0.32)
	_anim_tween.tween_callback(func() -> void:
		if not _active or not is_instance_valid(_player):
			return
		var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
		if anim_sprite:
			anim_sprite.flip_h = false
			anim_sprite.play("idle_side")
	)
	_anim_tween.tween_interval(0.32)
	_anim_tween.tween_callback(func() -> void:
		if not _active or not is_instance_valid(_player):
			return
		var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
		if anim_sprite:
			anim_sprite.flip_h = false
			anim_sprite.play("idle_down")
		_begin_dialogue()
	)


func _begin_dialogue() -> void:
	if not _active:
		return
	_phase = Phase.DIALOGUE
	_fade_rect.visible = false
	_dialog_anchor.visible = true
	_line_index = 0
	_start_line(0)


func _start_line(idx: int) -> void:
	if idx < 0 or idx >= MONOLOGUE_LINES.size():
		finish_intro()
		return
	_line_index = idx
	_char_float = 0.0
	_shown_chars = 0
	_blip_counter = 0
	_is_typing = true
	_body_lbl.text = ""
	_hint_lbl.text = "[Espaço / Clique] Completar  •  [Esc] Pular"


func advance_dialogue() -> void:
	if not _active:
		return
	if _phase == Phase.WAKE_ANIM:
		# Jump straight to standing + dialogue if the player taps during wake-up animation
		if _anim_tween:
			_anim_tween.kill()
		_fade_rect.modulate.a = 0.0
		_fade_rect.visible = false
		if is_instance_valid(_player):
			var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
			if anim_sprite:
				anim_sprite.flip_h = false
				anim_sprite.play("idle_down")
			var fx: Variant = _player.get("_fx")
			if fx != null:
				fx.target_zoom = 1.0
		_begin_dialogue()
		return

	if _phase != Phase.DIALOGUE:
		return

	if _is_typing:
		_is_typing = false
		_shown_chars = MONOLOGUE_LINES[_line_index].length()
		_body_lbl.text = MONOLOGUE_LINES[_line_index]
		_hint_lbl.text = "[Espaço / Clique] %s  •  [Esc] Pular" % ("Começar" if _line_index >= MONOLOGUE_LINES.size() - 1 else "Continuar")
		return

	if _line_index + 1 < MONOLOGUE_LINES.size():
		AudioManager.play_sfx("inv_move", 0.06, -8.0)
		_start_line(_line_index + 1)
	else:
		finish_intro()


func skip() -> void:
	finish_intro()


func finish_intro() -> void:
	if _phase == Phase.DONE and not _active:
		return
	if _anim_tween:
		_anim_tween.kill()
		_anim_tween = null
	_active = false
	_phase = Phase.DONE
	_is_typing = false
	visible = false
	_dialog_anchor.visible = false
	_fade_rect.visible = false

	if _player and is_instance_valid(_player):
		if "is_in_cutscene" in _player:
			_player.is_in_cutscene = false
		var anim_sprite := _player.get("anim_sprite") as AnimatedSprite2D
		if anim_sprite:
			anim_sprite.flip_h = false
			anim_sprite.play("idle_down")
		var fx: Variant = _player.get("_fx")
		if fx != null:
			fx.target_zoom = 1.0

	intro_finished.emit()
	if SaveManager and not SaveManager.active_save_id.is_empty():
		SaveManager.mark_intro_completed()
		SaveManager.save_current_game.call_deferred()


func _process(delta: float) -> void:
	if not _active or _phase != Phase.DIALOGUE or not _is_typing:
		return
	var full_line := MONOLOGUE_LINES[_line_index]
	_char_float += delta * CHARS_PER_SECOND
	var target := mini(full_line.length(), int(floorf(_char_float)))
	if target > _shown_chars:
		for i in range(_shown_chars, target):
			var ch := full_line.substr(i, 1)
			if ch != " " and ch != "\n" and ch != "." and ch != ",":
				_blip_counter += 1
				if _blip_counter % 3 == 1:
					AudioManager.play_sfx("speech_blip", 0.14, -12.0)
		_shown_chars = target
		_body_lbl.text = full_line.substr(0, _shown_chars)

	if _shown_chars >= full_line.length():
		_is_typing = false
		_hint_lbl.text = "[Espaço / Clique] %s  •  [Esc] Pular" % ("Começar" if _line_index >= MONOLOGUE_LINES.size() - 1 else "Continuar")


func _unhandled_input(event: InputEvent) -> void:
	if not _active or get_tree().paused:
		return
	if event.is_action_pressed("ui_cancel"):
		skip()
		get_viewport().set_input_as_handled()
		return
	var clicked := event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if clicked or event.is_action_pressed("ui_accept") or event.is_action_pressed("jump") or event.is_action_pressed("interact"):
		advance_dialogue()
		get_viewport().set_input_as_handled()
