class_name ChestModal
extends CanvasLayer
## Semi-transparent chest storage UI supporting drag-and-drop and click transfer with the player's inventory.

signal opened(chest: WorldChest)
signal closed

const SLOT_SIZE := Vector2(28, 28)

var _backdrop: ColorRect
var _panel: PanelContainer
var _chest_grid: GridContainer
var _inv_grid: GridContainer
var _feedback_lbl: Label
var _feedback_timer: float = 0.0
var _chest_buttons: Array[InventorySlotButton] = []
var _inv_buttons: Array[InventorySlotButton] = []
var _style_normal: StyleBoxFlat
var _style_hover: StyleBoxFlat

var _active_chest: WorldChest = null
var _is_open: bool = false


func _ready() -> void:
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("chest_modal")
	_create_styles()
	_build_ui()
	visible = false

	Inventory.inventory_changed.connect(_refresh)
	Inventory.equipment_changed.connect(_refresh)


func _exit_tree() -> void:
	if Inventory.inventory_changed.is_connected(_refresh):
		Inventory.inventory_changed.disconnect(_refresh)
	if Inventory.equipment_changed.is_connected(_refresh):
		Inventory.equipment_changed.disconnect(_refresh)
	if _active_chest and is_instance_valid(_active_chest) and _active_chest.chest_changed.is_connected(_refresh):
		_active_chest.chest_changed.disconnect(_refresh)


func is_open() -> bool:
	return _is_open


func get_active_chest() -> WorldChest:
	return _active_chest


func open_for_chest(chest: WorldChest) -> void:
	if chest == null or not is_instance_valid(chest):
		return
	if _is_open and _active_chest == chest:
		return
	if _is_open:
		close()

	_active_chest = chest
	_is_open = true
	visible = true
	_active_chest.set_lid_open(true)
	if not _active_chest.chest_changed.is_connected(_refresh):
		_active_chest.chest_changed.connect(_refresh)

	var player := get_tree().get_first_node_in_group("player")
	if player and "is_using_chest" in player:
		player.is_using_chest = true

	AudioManager.play_sfx("inv_open", 0.08, -3.0)
	_clear_feedback()
	_refresh()
	opened.emit(chest)


func _process(delta: float) -> void:
	if _feedback_timer > 0.0:
		_feedback_timer = maxf(0.0, _feedback_timer - delta)
		if _feedback_timer <= 0.0:
			_clear_feedback()


func _fit_panel() -> void:
	if _panel == null:
		return
	_panel.reset_size()
	call_deferred("_deferred_reset_panel_size")


func _deferred_reset_panel_size() -> void:
	if _panel != null and is_instance_valid(_panel):
		_panel.reset_size()


func get_panel_min_size() -> Vector2:
	return _panel.get_combined_minimum_size() if _panel else Vector2.ZERO


func _show_feedback(msg: String) -> void:
	if _feedback_lbl == null:
		return
	_feedback_lbl.text = msg
	_feedback_lbl.visible = not msg.is_empty()
	_feedback_timer = 1.8 if _feedback_lbl.visible else 0.0
	_fit_panel()


func _clear_feedback() -> void:
	_feedback_timer = 0.0
	if _feedback_lbl and _feedback_lbl.visible:
		_feedback_lbl.visible = false
		_feedback_lbl.text = ""
		_fit_panel()


func close_if_chest(chest: WorldChest) -> void:
	if _is_open and _active_chest == chest:
		close()


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	var closed_net_id := ""
	if _active_chest and is_instance_valid(_active_chest):
		closed_net_id = _active_chest.net_id
		if _active_chest.chest_changed.is_connected(_refresh):
			_active_chest.chest_changed.disconnect(_refresh)
		_active_chest.set_lid_open(false)
	_active_chest = null
	if MultiplayerManager and MultiplayerManager.is_in_game() and not closed_net_id.is_empty():
		MultiplayerManager.notify_chest_closed(closed_net_id)

	var tree := get_tree()
	if tree:
		var player := tree.get_first_node_in_group("player")
		if player and "is_using_chest" in player:
			player.is_using_chest = false

	AudioManager.play_sfx("inv_open", 0.10, -5.0)
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("inventory"):
		close()
		get_viewport().set_input_as_handled()


func _create_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.24, 0.17, 0.21, 0.90)
	_style_normal.border_color = Color(0.50, 0.37, 0.39, 1.0)
	_style_normal.set_border_width_all(1)
	_style_normal.set_corner_radius_all(3)

	_style_hover = _style_normal.duplicate()
	_style_hover.bg_color = Color(0.36, 0.25, 0.28, 0.96)
	_style_hover.border_color = Color(1.0, 0.85, 0.45, 1.0)
	_style_hover.set_border_width_all(2)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.06, 0.04, 0.08, 0.34)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_gui_input)
	root.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.11, 0.15, 0.80)
	sb.border_color = Color(0.86, 0.72, 0.56, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(204, 0)
	vbox.add_theme_constant_override("separation", 5)
	_panel.add_child(vbox)

	var hdr_row := HBoxContainer.new()
	vbox.add_child(hdr_row)

	var title := Label.new()
	title.text = "Baú"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.66, 1.0))
	hdr_row.add_child(title)

	var close_btn := SettingsPanels.make_button("X", close, 18.0, 16.0, 8)
	close_btn.focus_mode = Control.FOCUS_NONE
	hdr_row.add_child(close_btn)

	var chest_center := CenterContainer.new()
	vbox.add_child(chest_center)

	_chest_grid = GridContainer.new()
	_chest_grid.columns = 6
	_chest_grid.add_theme_constant_override("h_separation", 4)
	_chest_grid.add_theme_constant_override("v_separation", 4)
	chest_center.add_child(_chest_grid)

	for i in range(WorldChest.CHEST_SLOTS):
		var btn := _create_slot_btn("chest", i)
		_chest_grid.add_child(btn)
		_chest_buttons.append(btn)

	vbox.add_child(HSeparator.new())

	var inv_lbl := Label.new()
	inv_lbl.text = "Mochila"
	inv_lbl.add_theme_font_size_override("font_size", 8)
	inv_lbl.add_theme_color_override("font_color", Color(0.95, 0.90, 0.82, 0.95))
	vbox.add_child(inv_lbl)

	var inv_center := CenterContainer.new()
	vbox.add_child(inv_center)

	_inv_grid = GridContainer.new()
	_inv_grid.columns = Inventory.HOTBAR_SIZE
	_inv_grid.add_theme_constant_override("h_separation", 4)
	_inv_grid.add_theme_constant_override("v_separation", 4)
	inv_center.add_child(_inv_grid)

	for i in range(Inventory.TOTAL_SLOTS):
		var btn := _create_slot_btn("inventory", i)
		_inv_grid.add_child(btn)
		_inv_buttons.append(btn)

	_feedback_lbl = Label.new()
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.visible = false
	_feedback_lbl.add_theme_font_size_override("font_size", 7)
	_feedback_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.56, 1.0))
	vbox.add_child(_feedback_lbl)


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		close()
		get_viewport().set_input_as_handled()


func _create_slot_btn(kind: String, idx: int) -> InventorySlotButton:
	var btn := InventorySlotButton.new()
	btn.slot_kind = kind
	btn.slot_index = idx
	btn.custom_minimum_size = SLOT_SIZE
	btn.focus_mode = Control.FOCUS_NONE
	btn.can_drag_callable = func() -> bool: return _is_open
	btn.get_drag_item_callable = func() -> String:
		if kind == "chest":
			return String(_active_chest.get_slot(idx).get("item_id", "")) if _active_chest else ""
		return String(Inventory.get_slot(idx).get("item_id", ""))
	btn.on_rich_drop_callback = _on_rich_drop
	btn.pressed.connect(_on_slot_clicked.bind(kind, idx))

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon.custom_minimum_size = Vector2(18, 18)
	icon.offset_left = -9
	icon.offset_top = -9
	icon.offset_right = 9
	icon.offset_bottom = 9
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(icon)

	var count_lbl := Label.new()
	count_lbl.name = "Count"
	count_lbl.position = Vector2(3, 15)
	count_lbl.size = Vector2(22, 10)
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_lbl.add_theme_font_size_override("font_size", 7)
	count_lbl.add_theme_color_override("font_color", Color.WHITE)
	count_lbl.add_theme_color_override("font_outline_color", Color(0.14, 0.08, 0.12, 0.98))
	count_lbl.add_theme_constant_override("outline_size", 1)
	count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(count_lbl)

	btn.add_theme_stylebox_override("normal", _style_normal)
	btn.add_theme_stylebox_override("hover", _style_hover)
	btn.add_theme_stylebox_override("pressed", _style_hover)
	return btn


func _on_slot_clicked(kind: String, idx: int) -> void:
	if not _is_open or _active_chest == null:
		return
	var source_slot := _active_chest.get_slot(idx) if kind == "chest" else Inventory.get_slot(idx)
	if source_slot.is_empty():
		return
	var moved := false
	if kind == "chest":
		moved = _active_chest.quick_transfer_to_inventory(idx)
	else:
		moved = _active_chest.quick_transfer_from_inventory(idx)
	if moved:
		_clear_feedback()
		AudioManager.play_sfx("inv_move", 0.05, -4.0)
	else:
		AudioManager.play_sfx("clink_immune", 0.08, -7.0)
		_show_feedback("Inventário cheio!" if kind == "chest" else "Baú cheio!")
	_refresh()


func _on_rich_drop(src: Dictionary, dst: Dictionary) -> void:
	if not _is_open or _active_chest == null:
		return
	var src_kind := String(src.get("source_kind", ""))
	var dst_kind := String(dst.get("target_kind", ""))
	var from_idx := int(src.get("from_index", -1))
	var to_idx := int(dst.get("to_index", -1))

	if src_kind == "chest" and dst_kind == "chest":
		_active_chest.move_or_swap_internal(from_idx, to_idx)
	elif src_kind == "inventory" and dst_kind == "chest":
		_active_chest.transfer_from_inventory(from_idx, to_idx)
	elif src_kind == "chest" and dst_kind == "inventory":
		_active_chest.transfer_to_inventory(from_idx, to_idx)
	elif src_kind == "inventory" and dst_kind == "inventory":
		Inventory.move_or_swap_slot(from_idx, to_idx)
	AudioManager.play_sfx("inv_move", 0.05, -4.0)
	_refresh()


func _refresh() -> void:
	if not _is_open or _active_chest == null or not is_instance_valid(_active_chest):
		return
	for i in range(WorldChest.CHEST_SLOTS):
		_apply_slot_visual(_chest_buttons[i], _active_chest.get_slot(i))

	var active_limit := Inventory.get_active_slot_count()
	for i in range(Inventory.TOTAL_SLOTS):
		var btn := _inv_buttons[i]
		btn.visible = (i < active_limit)
		if btn.visible:
			_apply_slot_visual(btn, Inventory.get_slot(i))
	_fit_panel()


func _apply_slot_visual(btn: InventorySlotButton, slot: Dictionary) -> void:
	var icon: TextureRect = btn.get_node("Icon")
	var count_lbl: Label = btn.get_node("Count")
	if slot.is_empty():
		icon.texture = null
		count_lbl.text = ""
	else:
		var data := Inventory.get_item_data(String(slot.get("item_id", "")))
		icon.texture = data.icon if data else null
		var cnt := int(slot.get("count", 0))
		count_lbl.text = str(cnt) if cnt > 1 else ""
