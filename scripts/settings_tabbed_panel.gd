class_name SettingsTabbedPanel
extends PanelContainer
## Unified, inventory-style tabbed options panel combining Audio, Video & Screen,
## Controls, and Credits with content-adaptive sizing inside the 480x270 viewport.

signal back_requested

const SettingsPanelsScript := preload("res://scripts/settings_panels.gd")

var _active_tab: String = "audio"

var _tab_audio_btn: Button
var _tab_video_btn: Button
var _tab_controls_btn: Button
var _tab_credits_btn: Button
var _close_btn: Button

var _audio_section: Control
var _video_section: Control
var _controls_section: Control
var _credits_section: Control

var _tab_idle_style: StyleBoxFlat
var _tab_active_style: StyleBoxFlat


func _ready() -> void:
	name = "OptionsTabbedPanel"
	_create_styles()
	_build_ui()
	set_tab("audio", false)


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


func _make_tab_button(label_text: String, tab_id: String, min_w: float) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, 16.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 8)
	btn.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -4.0)
		set_tab(tab_id, false)
	)
	return btn


func _build_ui() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	# Horizontal inventory-style tab bar + close button
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 3)
	vbox.add_child(tab_row)

	_tab_audio_btn = _make_tab_button("Áudio", "audio", 48.0)
	tab_row.add_child(_tab_audio_btn)

	_tab_video_btn = _make_tab_button("Vídeo", "video", 48.0)
	tab_row.add_child(_tab_video_btn)

	_tab_controls_btn = _make_tab_button("Controles", "controls", 62.0)
	tab_row.add_child(_tab_controls_btn)

	_tab_credits_btn = _make_tab_button("Créditos", "credits", 56.0)
	tab_row.add_child(_tab_credits_btn)

	_close_btn = SettingsPanelsScript.make_button("X", func() -> void:
		back_requested.emit()
	, 18.0, 16.0, 8)
	tab_row.add_child(_close_btn)

	_audio_section = SettingsPanelsScript.build_sound_content(self, 250.0, 168.0)
	vbox.add_child(_audio_section)

	_video_section = SettingsPanelsScript.build_display_content(self, 250.0, 168.0)
	vbox.add_child(_video_section)

	_controls_section = SettingsPanelsScript.build_controls_content(250.0, 162.0)
	vbox.add_child(_controls_section)

	_credits_section = SettingsPanelsScript.build_credits_content(250.0, 122.0)
	vbox.add_child(_credits_section)


func get_active_tab() -> String:
	return _active_tab


func set_tab(tab_id: String, focus_tab_button: bool = false) -> void:
	var normalized := tab_id if tab_id in ["audio", "video", "controls", "credits"] else "audio"
	_active_tab = normalized

	if _audio_section:
		_audio_section.visible = (normalized == "audio")
	if _video_section:
		_video_section.visible = (normalized == "video")
	if _controls_section:
		_controls_section.visible = (normalized == "controls")
	if _credits_section:
		_credits_section.visible = (normalized == "credits")

	_apply_tab_styles()
	reset_size()
	reset_size.call_deferred()

	if focus_tab_button:
		focus_active_tab()


func focus_active_tab() -> void:
	var target: Button = _tab_audio_btn
	match _active_tab:
		"video":
			target = _tab_video_btn
		"controls":
			target = _tab_controls_btn
		"credits":
			target = _tab_credits_btn
	if target and is_instance_valid(target):
		target.grab_focus()


func _apply_tab_styles() -> void:
	var map := {
		"audio": _tab_audio_btn,
		"video": _tab_video_btn,
		"controls": _tab_controls_btn,
		"credits": _tab_credits_btn,
	}
	for k in map.keys():
		var btn := map[k] as Button
		if btn == null:
			continue
		var is_active := (_active_tab == String(k))
		var style := _tab_active_style if is_active else _tab_idle_style
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", _tab_active_style)
		btn.add_theme_stylebox_override("focus", _tab_active_style)
		btn.add_theme_stylebox_override("pressed", _tab_active_style)
