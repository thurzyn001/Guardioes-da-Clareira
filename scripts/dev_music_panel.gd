class_name DevMusicPanel
extends PanelContainer
## Right-side in-game exclusive Music panel (N / F8) with playback arrows, mode selector, and 5-track list.

const PANEL_WIDTH := 142.0

var _track_label: Label
var _time_label: Label
var _bar_bg: ColorRect
var _bar_fill: ColorRect
var _pause_btn: Button
var _refresh_mode: Callable
var _on_close_callback: Callable


func _ready() -> void:
	_build_visuals()
	_anchor_right()
	visible = false

	AudioManager.settings_changed.connect(_refresh)
	AudioManager.track_started.connect(_on_track_started)
	_refresh()


func _exit_tree() -> void:
	if AudioManager.settings_changed.is_connected(_refresh):
		AudioManager.settings_changed.disconnect(_refresh)
	if AudioManager.track_started.is_connected(_on_track_started):
		AudioManager.track_started.disconnect(_on_track_started)


func set_close_callback(cb: Callable) -> void:
	_on_close_callback = cb


func toggle_panel() -> void:
	visible = not visible
	if visible:
		_refresh()


func open_panel() -> void:
	visible = true
	_refresh()


func close_panel() -> void:
	visible = false
	if _on_close_callback.is_valid():
		_on_close_callback.call()


func _process(_delta: float) -> void:
	if not visible:
		return
	var pos := AudioManager.get_music_position()
	var total := AudioManager.get_music_length()
	_time_label.text = "%s / %s" % [_fmt_time(pos), _fmt_time(total)]
	var ratio := clampf(pos / total, 0.0, 1.0) if total > 0.0 else 0.0
	_bar_fill.size.x = maxf(1.0, _bar_bg.size.x) * ratio


func _build_visuals() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.19, 0.13, 0.17, 0.95)
	sb.border_color = Color(0.84, 0.69, 0.56, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(7)
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	var hdr_row := HBoxContainer.new()
	vbox.add_child(hdr_row)

	var hdr := Label.new()
	hdr.text = "Música"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_font_size_override("font_size", 10)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.48, 1.0))
	hdr_row.add_child(hdr)

	var close_btn := SettingsPanels.make_button("X", close_panel, 16.0, 15.0, 7)
	close_btn.focus_mode = Control.FOCUS_NONE
	hdr_row.add_child(close_btn)

	_track_label = Label.new()
	_track_label.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_track_label.clip_text = true
	_track_label.add_theme_font_size_override("font_size", 8)
	_track_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.90, 1.0))
	vbox.add_child(_track_label)

	_bar_bg = ColorRect.new()
	_bar_bg.custom_minimum_size = Vector2(PANEL_WIDTH, 3)
	_bar_bg.color = Color(0.32, 0.23, 0.26, 1.0)
	vbox.add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.position = Vector2.ZERO
	_bar_fill.size = Vector2(0, 3)
	_bar_fill.color = Color(1.0, 0.85, 0.45, 1.0)
	_bar_bg.add_child(_bar_fill)

	_time_label = Label.new()
	_time_label.text = "0:00 / 1:00"
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label.add_theme_font_size_override("font_size", 6)
	_time_label.add_theme_color_override("font_color", Color(0.90, 0.87, 0.82, 1.0))
	vbox.add_child(_time_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 3)
	vbox.add_child(btn_row)

	btn_row.add_child(_make_ctrl_btn("|<", func() -> void: AudioManager.prev_music_track(), 24))
	btn_row.add_child(_make_ctrl_btn("<<10", func() -> void: AudioManager.seek_music(-10.0), 28))
	_pause_btn = _make_ctrl_btn("||", func() -> void: AudioManager.toggle_music_pause(), 24)
	btn_row.add_child(_pause_btn)
	btn_row.add_child(_make_ctrl_btn("10>>", func() -> void: AudioManager.seek_music(10.0), 28))
	btn_row.add_child(_make_ctrl_btn(">|", func() -> void: AudioManager.skip_music_track(), 24))

	_refresh_mode = SettingsPanels.add_music_mode_section(vbox, self, PANEL_WIDTH, _anchor_right)


func _make_ctrl_btn(symbol: String, callback: Callable, w: float) -> Button:
	var btn := SettingsPanels.make_button(symbol, callback, w, 18.0, 7)
	btn.focus_mode = Control.FOCUS_NONE
	return btn


func _on_track_started(_idx: int, _title: String) -> void:
	_refresh()


func _refresh() -> void:
	_track_label.text = AudioManager.get_current_track_name()
	_pause_btn.text = "▶" if AudioManager.is_music_paused() else "||"
	if _refresh_mode.is_valid():
		_refresh_mode.call()
	else:
		_anchor_right()


func _anchor_right() -> void:
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
	offset_top += 2.0


func _fmt_time(sec: float) -> String:
	var total_sec := maxi(0, int(floorf(sec)))
	return "%d:%02d" % [total_sec / 60, total_sec % 60]
