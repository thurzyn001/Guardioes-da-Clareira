extends Node
## Autoload managing display modes (Resizable Window, Borderless Fullscreen, Exclusive Fullscreen),
## custom/preset window sizes, centering, shortcuts, and persistence in user://display_settings.cfg.

signal settings_changed

enum DisplayMode {
	WINDOWED,
	BORDERLESS_FULLSCREEN,
	EXCLUSIVE_FULLSCREEN,
}

const SETTINGS_PATH := "user://display_settings.cfg"
const MIN_WINDOW_WIDTH := 640
const MIN_WINDOW_HEIGHT := 360
const DEFAULT_WINDOW_SIZE := Vector2i(1280, 720)
const SAVE_DEBOUNCE_SEC := 0.25

const PRESET_SIZES := [
	{"size": Vector2i(640, 360), "label": "640×360"},
	{"size": Vector2i(854, 480), "label": "854×480"},
	{"size": Vector2i(960, 540), "label": "960×540 (2×)"},
	{"size": Vector2i(1280, 720), "label": "1280×720 (HD)"},
	{"size": Vector2i(1440, 810), "label": "1440×810 (3×)"},
	{"size": Vector2i(1600, 900), "label": "1600×900"},
	{"size": Vector2i(1920, 1080), "label": "1920×1080 (FHD)"},
]

const MODE_OPTIONS := [
	{"id": DisplayMode.WINDOWED, "label": "Janela (Redimensionável)"},
	{"id": DisplayMode.BORDERLESS_FULLSCREEN, "label": "Janela em Tela Cheia"},
	{"id": DisplayMode.EXCLUSIVE_FULLSCREEN, "label": "Tela Cheia"},
]

var mode: int = DisplayMode.WINDOWED
var window_size: Vector2i = DEFAULT_WINDOW_SIZE
var _last_fullscreen_mode: int = DisplayMode.BORDERLESS_FULLSCREEN
var _applying: bool = false
var _pending_save: bool = false
var _save_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_display_settings(false)

	var win := get_window()
	if win and not win.size_changed.is_connected(_on_os_window_resized):
		win.size_changed.connect(_on_os_window_resized)


func _process(delta: float) -> void:
	if _pending_save:
		_save_timer -= delta
		if _save_timer <= 0.0:
			_pending_save = false
			save_settings()


func _unhandled_input(event: InputEvent) -> void:
	var pressed_f11 := event.is_action_pressed("toggle_fullscreen")
	var pressed_alt_enter := false
	if event is InputEventKey:
		var kev := event as InputEventKey
		pressed_alt_enter = (
			kev.pressed
			and not kev.echo
			and kev.alt_pressed
			and (kev.keycode == KEY_ENTER or kev.keycode == KEY_KP_ENTER)
		)
	if pressed_f11 or pressed_alt_enter:
		toggle_fullscreen_shortcut()
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()


func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func get_mode_label(mode_id: int = mode) -> String:
	for opt in MODE_OPTIONS:
		if int(opt["id"]) == mode_id:
			return String(opt["label"])
	return "Janela (Redimensionável)"


func get_mode_description(mode_id: int = mode) -> String:
	match mode_id:
		DisplayMode.BORDERLESS_FULLSCREEN:
			return "Ocupa toda a tela sem bordas (Alt+Tab rápido)."
		DisplayMode.EXCLUSIVE_FULLSCREEN:
			return "Tela cheia exclusiva do monitor (F11 ou Alt+Enter alterna)."
		_:
			return "Arraste as bordas da janela ou escolha um tamanho abaixo."


func get_max_window_size() -> Vector2i:
	if is_headless():
		return Vector2i(3840, 2160)
	var scr := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(scr).size
	if usable.x >= MIN_WINDOW_WIDTH and usable.y >= MIN_WINDOW_HEIGHT:
		return usable
	var raw := DisplayServer.screen_get_size(scr)
	if raw.x >= MIN_WINDOW_WIDTH and raw.y >= MIN_WINDOW_HEIGHT:
		return raw
	return Vector2i(1920, 1080)


func clamp_window_size(sz: Vector2i) -> Vector2i:
	var max_sz := get_max_window_size()
	return Vector2i(
		clampi(sz.x, MIN_WINDOW_WIDTH, maxi(MIN_WINDOW_WIDTH, max_sz.x)),
		clampi(sz.y, MIN_WINDOW_HEIGHT, maxi(MIN_WINDOW_HEIGHT, max_sz.y))
	)


func get_current_resolution() -> Vector2i:
	if mode == DisplayMode.WINDOWED:
		return window_size
	if not is_headless():
		var win_sz := DisplayServer.window_get_size()
		if win_sz.x > 0 and win_sz.y > 0:
			return win_sz
		var scr := DisplayServer.window_get_current_screen()
		var scr_sz := DisplayServer.screen_get_size(scr)
		if scr_sz.x > 0 and scr_sz.y > 0:
			return scr_sz
	return window_size


func set_display_mode(new_mode: int) -> void:
	var clamped_mode := clampi(new_mode, DisplayMode.WINDOWED, DisplayMode.EXCLUSIVE_FULLSCREEN)
	if clamped_mode != DisplayMode.WINDOWED:
		_last_fullscreen_mode = clamped_mode
	mode = clamped_mode
	apply_display_settings(true)


func set_window_size(new_size: Vector2i, switch_to_windowed: bool = true) -> void:
	window_size = clamp_window_size(new_size)
	if switch_to_windowed:
		mode = DisplayMode.WINDOWED
	apply_display_settings(true)


func adjust_window_size(delta_x: int, delta_y: int) -> void:
	set_window_size(Vector2i(window_size.x + delta_x, window_size.y + delta_y), true)


func fit_window_to_screen() -> void:
	var target := get_max_window_size()
	set_window_size(target, true)


func center_window() -> void:
	if is_headless() or mode != DisplayMode.WINDOWED:
		return
	var scr := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(scr)
	if usable.size == Vector2i.ZERO:
		usable = Rect2i(DisplayServer.screen_get_position(scr), DisplayServer.screen_get_size(scr))
	var actual_sz := window_size if window_size != Vector2i.ZERO else DisplayServer.window_get_size()
	var offset := Vector2i(
		maxi(0, (usable.size.x - actual_sz.x) / 2),
		maxi(0, (usable.size.y - actual_sz.y) / 2)
	)
	DisplayServer.window_set_position(usable.position + offset)


func toggle_fullscreen_shortcut() -> void:
	if mode == DisplayMode.WINDOWED:
		set_display_mode(_last_fullscreen_mode)
	else:
		set_display_mode(DisplayMode.WINDOWED)


func apply_display_settings(save_now: bool = true) -> void:
	_applying = true
	window_size = clamp_window_size(window_size)

	if not is_headless():
		DisplayServer.window_set_min_size(Vector2i(MIN_WINDOW_WIDTH, MIN_WINDOW_HEIGHT))
		match mode:
			DisplayMode.BORDERLESS_FULLSCREEN:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayMode.EXCLUSIVE_FULLSCREEN:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			_:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
				DisplayServer.window_set_size(window_size)
				center_window()

	_applying = false
	if save_now:
		_pending_save = false
		save_settings()
	settings_changed.emit()


func reset_to_defaults(save_now: bool = false) -> void:
	mode = DisplayMode.WINDOWED
	window_size = clamp_window_size(DEFAULT_WINDOW_SIZE)
	_last_fullscreen_mode = DisplayMode.BORDERLESS_FULLSCREEN
	apply_display_settings(save_now)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", mode)
	cfg.set_value("display", "width", window_size.x)
	cfg.set_value("display", "height", window_size.y)
	cfg.set_value("display", "last_fullscreen_mode", _last_fullscreen_mode)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	mode = clampi(int(cfg.get_value("display", "mode", DisplayMode.WINDOWED)), DisplayMode.WINDOWED, DisplayMode.EXCLUSIVE_FULLSCREEN)
	var saved_w := int(cfg.get_value("display", "width", DEFAULT_WINDOW_SIZE.x))
	var saved_h := int(cfg.get_value("display", "height", DEFAULT_WINDOW_SIZE.y))
	window_size = clamp_window_size(Vector2i(saved_w, saved_h))
	var saved_fs := int(cfg.get_value("display", "last_fullscreen_mode", DisplayMode.BORDERLESS_FULLSCREEN))
	_last_fullscreen_mode = saved_fs if saved_fs != DisplayMode.WINDOWED else DisplayMode.BORDERLESS_FULLSCREEN


func _on_os_window_resized() -> void:
	if _applying or is_headless():
		return
	if mode != DisplayMode.WINDOWED:
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var actual := clamp_window_size(DisplayServer.window_get_size())
	if actual != window_size:
		window_size = actual
		_pending_save = true
		_save_timer = SAVE_DEBOUNCE_SEC
		settings_changed.emit()
