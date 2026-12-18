class_name ObjectiveToast
extends PanelContainer
## Compact top-center notification banner announcing newly discovered objectives
## ("Enviado para Objetivos") and objective completions without cluttering the HUD.

const IN_SECONDS := 0.22
const HOLD_SECONDS := 3.1
const OUT_SECONDS := 0.34
const MAX_WIDTH := 236.0
const TOP_MARGIN := 6.0

enum State { HIDDEN, FADE_IN, HOLD, FADE_OUT }

var _icon_rect: TextureRect
var _subtitle_lbl: Label
var _title_lbl: Label
var _bar_bg: ColorRect
var _bar_fill: ColorRect
var _panel_style: StyleBoxFlat

var _scroll_icon: Texture2D
var _check_icon: Texture2D

var _state: State = State.HIDDEN
var _timer: float = 0.0
var _blocked: bool = false
var _queue: Array[Dictionary] = []
var _current: Dictionary = {}


func _ready() -> void:
	add_to_group("objective_toast")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_scroll_icon = _build_scroll_icon()
	_check_icon = _build_check_icon()
	_build_visuals()
	modulate.a = 0.0
	visible = false
	_recenter_top()


func _process(delta: float) -> void:
	if _blocked:
		return
	if _state == State.HIDDEN:
		if not _queue.is_empty():
			_start_next()
		return
	advance_timer(delta)


func set_blocked(blocked: bool) -> void:
	if _blocked == blocked:
		return
	_blocked = blocked
	if _blocked:
		visible = false
	else:
		if _state != State.HIDDEN:
			visible = true
			_recenter_top()
		elif not _queue.is_empty():
			_start_next()


func enqueue_notification(kind: String, title: String, subtitle: String = "") -> void:
	var clean_title := title.strip_edges()
	if clean_title.is_empty():
		return
	var clean_sub := subtitle.strip_edges()
	if clean_sub.is_empty():
		clean_sub = "Objetivo concluído" if kind != "new" else "Enviado para Objetivos"

	# Avoid exact back-to-back duplicates
	if _state != State.HIDDEN and String(_current.get("kind", "")) == kind and String(_current.get("title", "")) == clean_title:
		return
	for item in _queue:
		if String(item.get("kind", "")) == kind and String(item.get("title", "")) == clean_title:
			return

	_queue.append({
		"kind": kind,
		"title": clean_title,
		"subtitle": clean_sub,
	})
	if not _blocked and _state == State.HIDDEN:
		_start_next()


func clear_queue() -> void:
	_queue.clear()
	_current.clear()
	_state = State.HIDDEN
	_timer = 0.0
	modulate.a = 0.0
	visible = false


func is_showing() -> bool:
	return _state != State.HIDDEN


func get_active_notification() -> Dictionary:
	return _current.duplicate(true)


func get_queue_size() -> int:
	return _queue.size()


func advance_timer(seconds: float) -> void:
	if _state == State.HIDDEN or seconds <= 0.0:
		return
	_timer += seconds
	var full_bar_w := maxf(1.0, _bar_bg.size.x)

	match _state:
		State.FADE_IN:
			var t := clampf(_timer / IN_SECONDS, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 3.0)
			modulate.a = ease_t
			_recenter_top((1.0 - ease_t) * -8.0)
			_bar_fill.size.x = full_bar_w
			if t >= 1.0:
				_state = State.HOLD
				_timer = 0.0

		State.HOLD:
			var t := clampf(_timer / HOLD_SECONDS, 0.0, 1.0)
			modulate.a = 1.0
			_recenter_top(0.0)
			_bar_fill.size.x = full_bar_w * (1.0 - t)
			if t >= 1.0:
				_state = State.FADE_OUT
				_timer = 0.0

		State.FADE_OUT:
			var t := clampf(_timer / OUT_SECONDS, 0.0, 1.0)
			modulate.a = 1.0 - t
			_recenter_top(-t * 6.0)
			_bar_fill.size.x = 0.0
			if t >= 1.0:
				_state = State.HIDDEN
				_timer = 0.0
				_current.clear()
				modulate.a = 0.0
				visible = false
				if not _blocked and not _queue.is_empty():
					_start_next()


func _start_next() -> void:
	if _queue.is_empty():
		return
	_current = _queue.pop_front() as Dictionary
	var kind := String(_current.get("kind", "new"))
	var is_done := (kind == "completed" or kind == "all_completed")

	_subtitle_lbl.text = String(_current.get("subtitle", "Enviado para Objetivos"))
	_title_lbl.text = String(_current.get("title", ""))
	_icon_rect.texture = _check_icon if is_done else _scroll_icon

	if is_done:
		_panel_style.border_color = Color(0.50, 0.84, 0.54, 0.96)
		_subtitle_lbl.add_theme_color_override("font_color", Color(0.66, 0.96, 0.66, 1.0))
		_bar_fill.color = Color(0.56, 0.88, 0.58, 0.95)
	else:
		_panel_style.border_color = Color(0.95, 0.79, 0.44, 0.96)
		_subtitle_lbl.add_theme_color_override("font_color", Color(1.0, 0.87, 0.48, 1.0))
		_bar_fill.color = Color(0.98, 0.82, 0.44, 0.95)

	reset_size()
	_state = State.FADE_IN
	_timer = 0.0
	modulate.a = 0.0
	visible = not _blocked
	_recenter_top(-8.0)


func _recenter_top(y_slide: float = 0.0) -> void:
	var min_sz := get_combined_minimum_size()
	var w := minf(MAX_WIDTH, maxf(138.0, min_sz.x))
	var h := maxf(24.0, min_sz.y)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = -w * 0.5
	offset_right = w * 0.5
	offset_top = TOP_MARGIN + y_slide
	offset_bottom = TOP_MARGIN + y_slide + h


func _build_visuals() -> void:
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.17, 0.12, 0.16, 0.92)
	_panel_style.border_color = Color(0.95, 0.79, 0.44, 0.96)
	_panel_style.set_border_width_all(1)
	_panel_style.set_corner_radius_all(4)
	_panel_style.set_content_margin_all(5)
	add_theme_stylebox_override("panel", _panel_style)

	var outer := VBoxContainer.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_theme_constant_override("separation", 3)
	add_child(outer)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	outer.add_child(row)

	_icon_rect = TextureRect.new()
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.custom_minimum_size = Vector2(11.0, 11.0)
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_icon_rect)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override("separation", 0)
	row.add_child(text_col)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_lbl.add_theme_font_size_override("font_size", 6)
	_subtitle_lbl.add_theme_color_override("font_color", Color(1.0, 0.87, 0.48, 1.0))
	text_col.add_child(_subtitle_lbl)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_size_override("font_size", 7)
	_title_lbl.add_theme_color_override("font_color", Color(0.99, 0.96, 0.90, 1.0))
	text_col.add_child(_title_lbl)

	_bar_bg = ColorRect.new()
	_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_bg.custom_minimum_size = Vector2(0.0, 1.5)
	_bar_bg.color = Color(0.32, 0.24, 0.28, 0.72)
	outer.add_child(_bar_bg)

	_bar_fill = ColorRect.new()
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_fill.anchor_top = 0.0
	_bar_fill.anchor_bottom = 1.0
	_bar_fill.color = Color(0.98, 0.82, 0.44, 0.95)
	_bar_bg.add_child(_bar_fill)


static func _build_scroll_icon() -> Texture2D:
	var img := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color(0.24, 0.16, 0.18, 1.0)
	var paper := Color(0.99, 0.92, 0.74, 1.0)
	var gold := Color(0.98, 0.80, 0.36, 1.0)
	var ink := Color(0.45, 0.32, 0.28, 1.0)
	for y in range(1, 9):
		for x in range(2, 8):
			img.set_pixel(x, y, paper)
	for x in range(1, 9):
		img.set_pixel(x, 1, gold)
		img.set_pixel(x, 8, gold)
	for y in range(1, 9):
		img.set_pixel(1, y, outline)
		img.set_pixel(8, y, outline)
	for x in range(3, 7):
		img.set_pixel(x, 3, ink)
		img.set_pixel(x, 5, ink)
	img.set_pixel(3, 6, ink)
	img.set_pixel(4, 6, ink)
	return ImageTexture.create_from_image(img)


static func _build_check_icon() -> Texture2D:
	var img := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bg := Color(0.24, 0.46, 0.28, 1.0)
	var rim := Color(0.56, 0.90, 0.56, 1.0)
	var chk := Color(0.96, 1.0, 0.92, 1.0)
	for y in range(1, 9):
		for x in range(1, 9):
			var edge := (x == 1 or x == 8 or y == 1 or y == 8)
			img.set_pixel(x, y, rim if edge else bg)
	for pt in [Vector2i(2, 5), Vector2i(3, 6), Vector2i(4, 7), Vector2i(5, 6), Vector2i(6, 5), Vector2i(7, 4), Vector2i(7, 3)]:
		img.set_pixel(pt.x, pt.y, chk)
	return ImageTexture.create_from_image(img)
