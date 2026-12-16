class_name BrokenBoatModal
extends CanvasLayer
## Compact modal for inspecting the broken rowboat at the Mini Pier, showing heavy
## repair requirements including future uncraftable [WIP] maritime components.

signal closed

const SettingsPanelsScript := preload("res://scripts/settings_panels.gd")
const BOAT_TEX := preload("res://assets/sprites/pier_boat.png")

const REQUIREMENTS := [
	{"item_id": "wood", "label": "Madeira", "qty": 30, "wip": false},
	{"item_id": "sap", "label": "Seiva (calafetar casco)", "qty": 12, "wip": false},
	{"item_id": "", "label": "Corda Náutica", "qty": 6, "wip": true},
	{"item_id": "", "label": "Vela de Tecido", "qty": 1, "wip": true},
	{"item_id": "", "label": "Pregos de Ferro", "qty": 20, "wip": true},
]

var _is_open: bool = false
var _panel: PanelContainer
var _icon_rect: TextureRect
var _title_lbl: Label
var _desc_lbl: Label
var _req_box: VBoxContainer
var _status_lbl: Label

var _modal_title: String = "Barco Quebrado"
var _modal_desc: String = "O casco está furado e o mastro partido. Vai exigir bastante material e peças especiais para voltar a navegar."
var _modal_icon: Texture2D = BOAT_TEX
var _requirements: Array = REQUIREMENTS.duplicate(true)


func configure(p_title: String, p_desc: String, p_icon: Texture2D, p_reqs: Array) -> void:
	_modal_title = p_title
	_modal_desc = p_desc
	_modal_icon = p_icon if p_icon != null else BOAT_TEX
	_requirements = p_reqs.duplicate(true)
	if _title_lbl:
		_title_lbl.text = _modal_title
	if _desc_lbl:
		_desc_lbl.text = _modal_desc
	if _icon_rect:
		_icon_rect.texture = _modal_icon


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("broken_boat_modal")
	_build_ui()
	visible = false


func is_open() -> bool:
	return _is_open


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.06, 0.05, 0.09, 0.42)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_modal()
	)
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_panel = SettingsPanelsScript.make_panel(Color(0.16, 0.11, 0.15, 0.94), Color(0.86, 0.72, 0.56, 0.96))
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(236, 0)
	vbox.add_theme_constant_override("separation", 5)
	_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr)

	_icon_rect = TextureRect.new()
	_icon_rect.texture = _modal_icon
	_icon_rect.custom_minimum_size = Vector2(28, 18)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hdr.add_child(_icon_rect)

	_title_lbl = Label.new()
	_title_lbl.text = _modal_title
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 10)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.93, 0.76, 1.0))
	hdr.add_child(_title_lbl)

	hdr.add_child(SettingsPanelsScript.make_button("X", close_modal, 18.0, 16.0, 8))

	_desc_lbl = Label.new()
	_desc_lbl.text = _modal_desc
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.custom_minimum_size = Vector2(230, 0)
	_desc_lbl.add_theme_font_size_override("font_size", 7)
	_desc_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.82, 0.95))
	vbox.add_child(_desc_lbl)

	_req_box = VBoxContainer.new()
	_req_box.add_theme_constant_override("separation", 2)
	vbox.add_child(_req_box)

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	_status_lbl.add_theme_font_size_override("font_size", 7)
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.74, 0.50, 1.0))
	vbox.add_child(_status_lbl)

	var footer := CenterContainer.new()
	vbox.add_child(footer)
	footer.add_child(SettingsPanelsScript.make_button("Consertar [WIP]", _on_repair_pressed, 126.0, 18.0, 8))


func open_modal() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	if _status_lbl:
		_status_lbl.visible = false
		_status_lbl.text = ""
	_refresh_requirements()

	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = true
	AudioManager.play_sfx("inv_open", 0.06, -4.0)


func close_modal() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = false
	AudioManager.play_sfx("inv_move", 0.06, -5.0)
	closed.emit()


func _refresh_requirements() -> void:
	if _req_box == null:
		return
	for c in _req_box.get_children():
		_req_box.remove_child(c)
		c.queue_free()

	for req in _requirements:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_req_box.add_child(row)

		var is_wip := bool(req["wip"])
		var have := 0 if is_wip else Inventory.get_item_count(String(req["item_id"]))
		var need := int(req["qty"])

		var name_lbl := Label.new()
		name_lbl.text = ("• %s [WIP]" % String(req["label"])) if is_wip else ("• %s" % String(req["label"]))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 7)
		name_lbl.add_theme_color_override("font_color", Color(0.84, 0.72, 0.56, 0.92) if is_wip else Color(0.96, 0.94, 0.88, 1.0))
		row.add_child(name_lbl)

		var qty_lbl := Label.new()
		qty_lbl.text = "%d/%d" % [mini(have, need), need]
		qty_lbl.add_theme_font_size_override("font_size", 7)
		var enough := (not is_wip) and have >= need
		qty_lbl.add_theme_color_override(
			"font_color",
			Color(0.56, 0.92, 0.58, 1.0) if enough else Color(0.95, 0.62, 0.56, 1.0)
		)
		row.add_child(qty_lbl)

	if _panel:
		_panel.reset_size()


func _on_repair_pressed() -> void:
	AudioManager.play_sfx("clink_immune", 0.08, -4.0)
	if _status_lbl:
		_status_lbl.text = "Ainda faltam peças que não podem ser fabricadas agora (WIP)."
		_status_lbl.visible = true
	if _panel:
		_panel.reset_size()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("ui_cancel"):
		close_modal()
		get_viewport().set_input_as_handled()
