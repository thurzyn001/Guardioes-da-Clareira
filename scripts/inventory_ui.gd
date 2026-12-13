extends CanvasLayer
## Cozy HUD with bottom hotbar, E-toggled inventory panel, Primeiros Passos tracker, and Pause controller.

const SLOT_SIZE := Vector2(24, 24)
const INV_CONTENT_WIDTH := 162.0
const PauseCtrl := preload("res://scripts/pause_menu_controller.gd")
const ObjHud := preload("res://scripts/objective_hud.gd")

var _hotbar_buttons: Array[InventorySlotButton] = []
var _inv_buttons: Array[InventorySlotButton] = []
var _move_source_index: int = -1

var _hotbar_box: HBoxContainer
var _equipped_label: Label
var _inventory_panel: PanelContainer
var _pause_controller: PauseCtrl
var _objective_hud: ObjHud
var _dev_music_panel: DevMusicPanel
var _inv_grid: GridContainer
var _detail_name: Label
var _detail_desc: Label

var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat
var _style_move: StyleBoxFlat


func _ready() -> void:
	add_to_group("inventory_ui")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_styles()
	_build_ui()

	Inventory.inventory_changed.connect(_refresh_all)
	Inventory.selected_slot_changed.connect(_on_selected_changed)
	Inventory.inventory_toggled.connect(_on_inventory_toggled)

	_refresh_all()
	_on_inventory_toggled(Inventory.is_inventory_open)


func _exit_tree() -> void:
	if Inventory.inventory_changed.is_connected(_refresh_all):
		Inventory.inventory_changed.disconnect(_refresh_all)
	if Inventory.selected_slot_changed.is_connected(_on_selected_changed):
		Inventory.selected_slot_changed.disconnect(_on_selected_changed)
	if Inventory.inventory_toggled.is_connected(_on_inventory_toggled):
		Inventory.inventory_toggled.disconnect(_on_inventory_toggled)


func is_cursor_ui_open() -> bool:
	return Inventory.is_inventory_open or get_tree().paused or (_dev_music_panel != null and _dev_music_panel.visible)


func _unhandled_input(event: InputEvent) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player and player.get("is_reading_sign"):
		return
	if event.is_action_pressed("ui_cancel"):
		if Inventory.is_inventory_open:
			if _move_source_index != -1:
				_move_source_index = -1
				_refresh_all()
			else:
				Inventory.toggle_inventory(0)
				AudioManager.play_sfx("inv_open", 0.05, -4.0)
		elif _dev_music_panel.visible and not get_tree().paused:
			_dev_music_panel.close_panel()
			AudioManager.play_sfx("inv_open", 0.05, -4.0)
		else:
			_pause_controller.handle_cancel()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("music_panel"):
		if get_tree().paused or Inventory.is_inventory_open:
			return
		_dev_music_panel.toggle_panel()
		AudioManager.play_sfx("inv_open", 0.05, -4.0)
		get_viewport().set_input_as_handled()
		return

	if get_tree().paused:
		return

	if event.is_action_pressed("inventory"):
		Inventory.toggle_inventory()
		AudioManager.play_sfx("inv_open", 0.05, -3.0)
		get_viewport().set_input_as_handled()
		return

	for i in range(Inventory.HOTBAR_SIZE):
		if event.is_action_pressed("hotbar_%d" % (i + 1)):
			Inventory.select_hotbar_slot(i)
			AudioManager.play_sfx("inv_move", 0.06, -6.0)
			get_viewport().set_input_as_handled()
			return

	if not Inventory.is_inventory_open and event is InputEventMouseButton and event.pressed and not event.ctrl_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			Inventory.cycle_hotbar_slot(-1)
			AudioManager.play_sfx("inv_move", 0.06, -7.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			Inventory.cycle_hotbar_slot(1)
			AudioManager.play_sfx("inv_move", 0.06, -7.0)
			get_viewport().set_input_as_handled()


func _create_styles() -> void:
	_style_normal = StyleBoxFlat.new()
	_style_normal.bg_color = Color(0.24, 0.17, 0.21, 0.92)
	_style_normal.border_color = Color(0.49, 0.36, 0.38, 1.0)
	_style_normal.set_border_width_all(1)
	_style_normal.set_corner_radius_all(3)

	_style_selected = _style_normal.duplicate()
	_style_selected.bg_color = Color(0.36, 0.25, 0.28, 0.98)
	_style_selected.border_color = Color(1.0, 0.85, 0.45, 1.0)
	_style_selected.set_border_width_all(2)

	_style_move = _style_normal.duplicate()
	_style_move.bg_color = Color(0.32, 0.42, 0.48, 0.98)
	_style_move.border_color = Color(0.62, 0.92, 0.96, 1.0)
	_style_move.set_border_width_all(2)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)

	# Bottom Hotbar Container
	var bottom_anchor := VBoxContainer.new()
	bottom_anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_anchor.offset_top = -46
	bottom_anchor.offset_bottom = -6
	bottom_anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_anchor.add_theme_constant_override("separation", 2)
	root.add_child(bottom_anchor)

	_equipped_label = Label.new()
	_equipped_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_equipped_label.add_theme_font_size_override("font_size", 8)
	_equipped_label.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88, 1.0))
	_equipped_label.add_theme_color_override("font_outline_color", Color(0.22, 0.14, 0.18, 0.95))
	_equipped_label.add_theme_constant_override("outline_size", 1)
	bottom_anchor.add_child(_equipped_label)

	var hotbar_center := CenterContainer.new()
	hotbar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_anchor.add_child(hotbar_center)

	var hotbar_panel := _make_panel(Color(0.18, 0.12, 0.16, 0.88), Color(0.55, 0.41, 0.42, 1.0))
	hotbar_center.add_child(hotbar_panel)

	_hotbar_box = HBoxContainer.new()
	_hotbar_box.add_theme_constant_override("separation", 3)
	hotbar_panel.add_child(_hotbar_box)

	for i in range(Inventory.HOTBAR_SIZE):
		var btn := _create_slot_button(i, true)
		_hotbar_box.add_child(btn)
		_hotbar_buttons.append(btn)

	# Centered Inventory Window (E)
	var inv_center := CenterContainer.new()
	inv_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inv_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(inv_center)

	_inventory_panel = _make_panel(Color(0.19, 0.13, 0.17, 0.96), Color(0.84, 0.69, 0.56, 1.0))
	inv_center.add_child(_inventory_panel)

	var inv_vbox := VBoxContainer.new()
	inv_vbox.custom_minimum_size = Vector2(INV_CONTENT_WIDTH, 0)
	inv_vbox.add_theme_constant_override("separation", 5)
	_inventory_panel.add_child(inv_vbox)

	var title := Label.new()
	title.text = "Inventario  (E para fechar)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(1.0, 0.93, 0.78, 1.0))
	inv_vbox.add_child(title)

	_inv_grid = GridContainer.new()
	_inv_grid.columns = Inventory.HOTBAR_SIZE
	_inv_grid.add_theme_constant_override("h_separation", 3)
	_inv_grid.add_theme_constant_override("v_separation", 3)
	inv_vbox.add_child(_inv_grid)

	for i in range(Inventory.TOTAL_SLOTS):
		var btn := _create_slot_button(i, false)
		_inv_grid.add_child(btn)
		_inv_buttons.append(btn)

	_detail_name = Label.new()
	_detail_name.custom_minimum_size = Vector2(INV_CONTENT_WIDTH, 11)
	_detail_name.clip_text = true
	_detail_name.add_theme_font_size_override("font_size", 9)
	_detail_name.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55, 1.0))
	inv_vbox.add_child(_detail_name)

	_detail_desc = Label.new()
	_detail_desc.custom_minimum_size = Vector2(INV_CONTENT_WIDTH, 22)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.add_theme_font_size_override("font_size", 7)
	_detail_desc.add_theme_color_override("font_color", Color(0.92, 0.89, 0.86, 1.0))
	inv_vbox.add_child(_detail_desc)

	_objective_hud = ObjHud.new()
	root.add_child(_objective_hud)

	_pause_controller = PauseCtrl.new()
	_pause_controller.pause_toggled.connect(_on_pause_toggled)
	root.add_child(_pause_controller)

	var toast := NowPlayingToast.new()
	root.add_child(toast)

	_dev_music_panel = DevMusicPanel.new()
	root.add_child(_dev_music_panel)


func _on_pause_toggled(is_paused: bool) -> void:
	if is_paused and _dev_music_panel and _dev_music_panel.visible:
		_dev_music_panel.close_panel()
	if _objective_hud:
		_objective_hud.set_externally_hidden(is_paused or Inventory.is_inventory_open)


func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func _create_slot_button(slot_index: int, is_hotbar: bool) -> InventorySlotButton:
	var btn := InventorySlotButton.new()
	btn.slot_index = slot_index
	btn.on_drop_callback = _on_slot_dropped
	btn.custom_minimum_size = SLOT_SIZE
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_on_slot_pressed.bind(slot_index, is_hotbar))
	btn.mouse_entered.connect(_on_slot_hovered.bind(slot_index))

	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.offset_left = -8
	icon.offset_top = -8
	icon.offset_right = 8
	icon.offset_bottom = 8
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(icon)

	var count_lbl := Label.new()
	count_lbl.name = "Count"
	count_lbl.position = Vector2(2, 13)
	count_lbl.size = Vector2(20, 10)
	count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_lbl.add_theme_font_size_override("font_size", 7)
	count_lbl.add_theme_color_override("font_color", Color.WHITE)
	count_lbl.add_theme_color_override("font_outline_color", Color(0.15, 0.1, 0.12, 1.0))
	count_lbl.add_theme_constant_override("outline_size", 1)
	btn.add_child(count_lbl)

	if is_hotbar:
		var key_lbl := Label.new()
		key_lbl.text = str(slot_index + 1)
		key_lbl.position = Vector2(2, 1)
		key_lbl.add_theme_font_size_override("font_size", 6)
		key_lbl.add_theme_color_override("font_color", Color(0.85, 0.8, 0.75, 0.8))
		btn.add_child(key_lbl)

	return btn


func _on_slot_dropped(from_index: int, to_index: int) -> void:
	_move_source_index = -1
	Inventory.move_or_swap_slot(from_index, to_index)
	AudioManager.play_sfx("inv_move")
	_update_detail_text(to_index)
	_refresh_all()


func _on_slot_pressed(slot_index: int, is_hotbar: bool) -> void:
	if is_hotbar and not Inventory.is_inventory_open:
		Inventory.select_hotbar_slot(slot_index)
		AudioManager.play_sfx("inv_move", 0.06, -6.0)
		return

	if _move_source_index == -1:
		if not Inventory.get_slot(slot_index).is_empty():
			_move_source_index = slot_index
			AudioManager.play_sfx("inv_move", 0.05, -4.0)
			_update_detail_text(slot_index)
	else:
		var target := slot_index
		Inventory.move_or_swap_slot(_move_source_index, target)
		AudioManager.play_sfx("inv_move")
		_move_source_index = -1
		_update_detail_text(target)

	if is_hotbar:
		Inventory.select_hotbar_slot(slot_index)
	_refresh_all()


func _on_slot_hovered(slot_index: int) -> void:
	_update_detail_text(slot_index)


func _on_selected_changed(_slot_index: int) -> void:
	_refresh_all()


func _on_inventory_toggled(is_open: bool) -> void:
	_move_source_index = -1
	_inventory_panel.visible = is_open
	if is_open:
		if _dev_music_panel and _dev_music_panel.visible:
			_dev_music_panel.close_panel()
		_update_detail_text(Inventory.selected_hotbar_index)
	if _objective_hud:
		_objective_hud.set_externally_hidden(is_open or get_tree().paused)
	_refresh_all()


func _refresh_all() -> void:
	for i in range(Inventory.HOTBAR_SIZE):
		_update_slot_button(_hotbar_buttons[i], i, i == Inventory.selected_hotbar_index, i == _move_source_index)

	for i in range(Inventory.TOTAL_SLOTS):
		_update_slot_button(_inv_buttons[i], i, i == Inventory.selected_hotbar_index, i == _move_source_index)

	var equipped := Inventory.get_equipped_item()
	_equipped_label.text = equipped.display_name if equipped else "Mao livre"


func _update_slot_button(btn: InventorySlotButton, slot_index: int, is_selected: bool, is_move_source: bool) -> void:
	var slot := Inventory.get_slot(slot_index)
	var icon: TextureRect = btn.get_node("Icon")
	var count_lbl: Label = btn.get_node("Count")

	if slot.is_empty():
		icon.texture = null
		count_lbl.text = ""
	else:
		var data := Inventory.get_item_data(slot.get("item_id", ""))
		icon.texture = data.icon if data else null
		var cnt: int = slot.get("count", 0)
		count_lbl.text = str(cnt) if cnt > 1 else ""

	var style := _style_move if is_move_source else (_style_selected if is_selected else _style_normal)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)


func _update_detail_text(slot_index: int) -> void:
	if _move_source_index != -1:
		var moving_slot := Inventory.get_slot(_move_source_index)
		var moving_data := Inventory.get_item_data(moving_slot.get("item_id", ""))
		_detail_name.text = "Movendo: %s" % (moving_data.display_name if moving_data else "")
		_detail_desc.text = "Clique no slot de destino (ou arraste) para soltar."
		return

	var slot := Inventory.get_slot(slot_index)
	if slot.is_empty():
		_detail_name.text = "Slot vazio"
		_detail_desc.text = "Arraste ou clique em um item para mover."
		return
	var data := Inventory.get_item_data(slot.get("item_id", ""))
	if data:
		_detail_name.text = data.display_name
		_detail_desc.text = data.description
