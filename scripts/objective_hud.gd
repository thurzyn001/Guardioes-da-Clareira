class_name ObjectiveHud
extends PanelContainer
## Compact top-left "Primeiros Passos" checklist guiding initial clearing exploration and gathering.

const GOAL_WOOD: int = 6
const GOAL_STONE: int = 6

var _step_gate_lbl: Label
var _step_gather_lbl: Label
var _step_lore_lbl: Label
var _complete_lbl: Label

var _externally_hidden: bool = false
var _dismissed: bool = false
var _fade_started: bool = false
var _bound_signs: Array[LoreSign] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_build_visuals()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 6)

	Inventory.inventory_changed.connect(refresh)
	_bind_signs()
	_bind_signs.call_deferred()
	refresh()


func _exit_tree() -> void:
	if Inventory.inventory_changed.is_connected(refresh):
		Inventory.inventory_changed.disconnect(refresh)
	for s in _bound_signs:
		if is_instance_valid(s) and s.sign_read.is_connected(_on_sign_read):
			s.sign_read.disconnect(_on_sign_read)
	_bound_signs.clear()


func set_externally_hidden(hidden: bool) -> void:
	_externally_hidden = hidden
	if _dismissed:
		visible = false
		return
	visible = not _externally_hidden


func _bind_signs() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("lore_signs"):
		var sign_node := node as LoreSign
		if sign_node and not _bound_signs.has(sign_node):
			_bound_signs.append(sign_node)
			if not sign_node.sign_read.is_connected(_on_sign_read):
				sign_node.sign_read.connect(_on_sign_read)
	refresh()


func _on_sign_read(_sign_id: String) -> void:
	refresh()


func _build_visuals() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.19, 0.13, 0.17, 0.88)
	sb.border_color = Color(0.84, 0.69, 0.56, 0.95)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(5)
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.custom_minimum_size = Vector2(158, 0)
	vbox.add_theme_constant_override("separation", 2)
	add_child(vbox)

	var hdr := Label.new()
	hdr.text = "Primeiros Passos"
	hdr.add_theme_font_size_override("font_size", 7)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
	vbox.add_child(hdr)

	_step_gate_lbl = _make_row_label()
	vbox.add_child(_step_gate_lbl)

	_step_gather_lbl = _make_row_label()
	vbox.add_child(_step_gather_lbl)

	_step_lore_lbl = _make_row_label()
	vbox.add_child(_step_lore_lbl)

	_complete_lbl = Label.new()
	_complete_lbl.text = "Clareira explorada! Guarde recursos para o norte."
	_complete_lbl.custom_minimum_size = Vector2(156, 0)
	_complete_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_complete_lbl.visible = false
	_complete_lbl.add_theme_font_size_override("font_size", 6)
	_complete_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52, 1.0))
	vbox.add_child(_complete_lbl)


func _make_row_label() -> Label:
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 6)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.86, 1.0))
	return lbl


func refresh() -> void:
	var gate_read := false
	var total_signs := 0
	var read_signs := 0

	var tree := get_tree()
	if tree:
		for node in tree.get_nodes_in_group("lore_signs"):
			var sign_node := node as LoreSign
			if sign_node and is_instance_valid(sign_node):
				total_signs += 1
				if sign_node.has_been_read:
					read_signs += 1
					if sign_node.sign_id == "north_gate":
						gate_read = true

	var wood_cnt := Inventory.get_item_count("wood")
	var stone_cnt := Inventory.get_item_count("stone")
	var gathered_done := wood_cnt >= GOAL_WOOD and stone_cnt >= GOAL_STONE
	var signs_target := maxi(1, total_signs)
	var lore_done := total_signs > 0 and read_signs >= signs_target

	_apply_step_label(_step_gate_lbl, gate_read, "Ler a placa do portao ao norte")
	_apply_step_label(
		_step_gather_lbl,
		gathered_done,
		"Coletar Madeira (%d/%d) e Pedra (%d/%d)" % [mini(wood_cnt, GOAL_WOOD), GOAL_WOOD, mini(stone_cnt, GOAL_STONE), GOAL_STONE]
	)
	_apply_step_label(
		_step_lore_lbl,
		lore_done,
		"Descobrir relatos da clareira (%d/%d)" % [read_signs, signs_target]
	)

	var all_done := gate_read and gathered_done and lore_done
	_complete_lbl.visible = all_done
	reset_size()

	if all_done and not _fade_started and is_inside_tree():
		_fade_started = true
		var tw := create_tween()
		tw.tween_interval(5.0)
		tw.tween_property(self, "modulate:a", 0.0, 0.65)
		tw.tween_callback(func() -> void:
			_dismissed = true
			visible = false
		)


func _apply_step_label(lbl: Label, done: bool, text_body: String) -> void:
	lbl.text = "%s %s" % ["[x]" if done else "[ ]", text_body]
	lbl.add_theme_color_override(
		"font_color",
		Color(0.58, 0.90, 0.56, 1.0) if done else Color(0.95, 0.92, 0.86, 1.0)
	)
