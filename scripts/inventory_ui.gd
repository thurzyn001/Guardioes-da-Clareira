extends CanvasLayer
## Cozy HUD with bottom hotbar, E-toggled inventory panel, Primeiros Passos tracker, and Pause controller.

const SLOT_SIZE := Vector2(28, 28)
const HOTBAR_SLOT_SIZE := Vector2(24, 24)
const CRAFTING_CONTENT_WIDTH := 330.0
const IMPORTANT_CONTENT_WIDTH := 264.0
const OBJECTIVES_CONTENT_WIDTH := 264.0
const IMPORTANT_EMPTY_SCROLL_HEIGHT := 30.0
const IMPORTANT_MAX_SCROLL_HEIGHT := 96.0
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")
const PauseCtrl := preload("res://scripts/pause_menu_controller.gd")
const ObjHud := preload("res://scripts/objective_hud.gd")
const ReaderModalScript := preload("res://scripts/lore_reader_modal.gd")
const LocatorHudScript := preload("res://scripts/lore_locator_hud.gd")
const IntroSeqScript := preload("res://scripts/intro_sequence.gd")
const ObjectivesTabScript := preload("res://scripts/inventory_objectives_tab.gd")
const CraftingTabScript := preload("res://scripts/inventory_crafting_tab.gd")
const CharacterTabScript := preload("res://scripts/inventory_character_tab.gd")
const ChestModalScript := preload("res://scripts/chest_ui.gd")
const DEFAULT_LETTER_ICON := preload("res://assets/sprites/lore_letter.png")

var _hotbar_buttons: Array[InventorySlotButton] = []
var _inv_buttons: Array[InventorySlotButton] = []
var _move_source_index: int = -1
var _selected_drop_slot: int = 0
var _active_tab: String = "backpack"
var _selected_important_id: String = ""
var _refreshing_objectives_tab: bool = false

var _hotbar_box: HBoxContainer
var _equipped_label: Label
var _inv_backdrop: ColorRect
var _inventory_panel: PanelContainer
var _inv_vbox: VBoxContainer
var _tab_backpack_btn: Button
var _tab_crafting_btn: Button
var _tab_important_btn: Button
var _tab_objectives_btn: Button
var _backpack_section: HBoxContainer
var _character_section: InventoryCharacterTab
var _crafting_section: InventoryCraftingTab
var _important_section: VBoxContainer
var _objectives_section: InventoryObjectivesTab
var _drop_bar: HBoxContainer
var _drop_slider: HSlider
var _drop_qty_lbl: Label
var _drop_btn: Button
var _imp_summary_lbl: Label
var _imp_scroll: ScrollContainer
var _imp_list: VBoxContainer
var _imp_empty_lbl: Label
var _imp_detail_box: PanelContainer
var _imp_detail_title: Label
var _imp_detail_sub: Label
var _imp_reread_btn: Button
var _pause_controller: PauseCtrl
var _objective_hud: ObjHud
var _dev_music_panel: DevMusicPanel
var _letter_reader: LoreReaderModal
var _lore_locator: LoreLocatorHud
var _intro_sequence: IntroSequence
var _chest_modal: ChestModal
var _inv_grid: GridContainer
var _detail_name: Label
var _detail_desc: Label

var _style_normal: StyleBoxFlat
var _style_selected: StyleBoxFlat
var _style_move: StyleBoxFlat
var _tab_active_style: StyleBoxFlat
var _tab_idle_style: StyleBoxFlat


func _ready() -> void:
	add_to_group("inventory_ui")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_create_styles()
	_build_ui()

	Inventory.inventory_changed.connect(_refresh_all)
	Inventory.selected_slot_changed.connect(_on_selected_changed)
	Inventory.inventory_toggled.connect(_on_inventory_toggled)
	Inventory.important_items_changed.connect(_refresh_important_items)
	Inventory.equipment_changed.connect(_refresh_all)
	Inventory.item_dropped.connect(_on_item_dropped)

	_refresh_all()
	_refresh_important_items()
	_refresh_objectives_tab()
	_on_inventory_toggled(Inventory.is_inventory_open)

	if _objective_hud:
		_objective_hud.add_to_group("objective_hud")
	if SaveManager:
		if SaveManager.has_pending_load():
			SaveManager.apply_pending_load.call_deferred(get_parent())
		elif not SaveManager.active_save_id.is_empty():
			SaveManager.save_current_game.call_deferred(get_parent())


func _exit_tree() -> void:
	if Inventory.inventory_changed.is_connected(_refresh_all):
		Inventory.inventory_changed.disconnect(_refresh_all)
	if Inventory.selected_slot_changed.is_connected(_on_selected_changed):
		Inventory.selected_slot_changed.disconnect(_on_selected_changed)
	if Inventory.inventory_toggled.is_connected(_on_inventory_toggled):
		Inventory.inventory_toggled.disconnect(_on_inventory_toggled)
	if Inventory.important_items_changed.is_connected(_refresh_important_items):
		Inventory.important_items_changed.disconnect(_refresh_important_items)
	if Inventory.equipment_changed.is_connected(_refresh_all):
		Inventory.equipment_changed.disconnect(_refresh_all)
	if Inventory.item_dropped.is_connected(_on_item_dropped):
		Inventory.item_dropped.disconnect(_on_item_dropped)


func is_cursor_ui_open() -> bool:
	var reader_open := _letter_reader != null and _letter_reader.is_open()
	var intro_active := _intro_sequence != null and _intro_sequence.is_active()
	var chest_open := _chest_modal != null and _chest_modal.is_open()
	var boat_open := false
	var tree := get_tree()
	if tree:
		for bmodal in tree.get_nodes_in_group("broken_boat_modal"):
			if bmodal and bmodal.has_method("is_open") and bool(bmodal.call("is_open")):
				boat_open = true
				break
	return Inventory.is_inventory_open or get_tree().paused or reader_open or intro_active or chest_open or boat_open or (_dev_music_panel != null and _dev_music_panel.visible)


func get_active_tab() -> String:
	return _active_tab


func set_inventory_tab(tab_name: String) -> void:
	var normalized := "backpack"
	if tab_name in ["backpack", "crafting", "important", "objectives"]:
		normalized = tab_name
	_active_tab = normalized
	_move_source_index = -1
	if _backpack_section:
		_backpack_section.visible = (normalized == "backpack")
	if _crafting_section:
		_crafting_section.visible = (normalized == "crafting")
	if _important_section:
		_important_section.visible = (normalized == "important")
	if _objectives_section:
		_objectives_section.visible = (normalized == "objectives")
	_apply_tab_styles()
	if normalized == "important":
		_refresh_important_items()
	elif normalized == "objectives":
		_refresh_objectives_tab()
	elif normalized == "crafting" and _crafting_section:
		_crafting_section.refresh()
	else:
		if _character_section:
			_character_section.refresh()
		_update_detail_text(_selected_drop_slot)
		_refresh_all()
	_fit_inventory_panel()


func set_objectives_filter(mode: String) -> void:
	if _objectives_section:
		_objectives_section.set_filter_mode(mode, _objective_hud)


func get_objectives_filter() -> String:
	return _objectives_section.get_filter_mode() if _objectives_section else "all"


func open_important_items_tab() -> void:
	if not Inventory.is_inventory_open:
		Inventory.toggle_inventory(1)
	set_inventory_tab("important")


func get_inventory_panel_min_size() -> Vector2:
	if _inventory_panel:
		return _inventory_panel.get_combined_minimum_size()
	return Vector2.ZERO


func _fit_inventory_panel() -> void:
	if _inventory_panel == null:
		return
	_inventory_panel.reset_size()
	call_deferred("_deferred_reset_panel_size")


func _deferred_reset_panel_size() -> void:
	if _inventory_panel != null and is_instance_valid(_inventory_panel):
		_inventory_panel.reset_size()


func _unhandled_input(event: InputEvent) -> void:
	if _intro_sequence and _intro_sequence.is_active():
		return
	if _chest_modal and _chest_modal.is_open():
		return
	if _letter_reader and _letter_reader.is_open():
		return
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

	if event.is_action_pressed("swap_offhand"):
		var target_idx := _selected_drop_slot if (Inventory.is_inventory_open and _active_tab == "backpack") else Inventory.selected_hotbar_index
		if Inventory.swap_hotbar_slot_with_offhand(target_idx):
			AudioManager.play_sfx("inv_move", 0.06, -4.0)
			if Inventory.is_inventory_open:
				_update_detail_text(_selected_drop_slot)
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

	_tab_idle_style = StyleBoxFlat.new()
	_tab_idle_style.bg_color = Color(0.24, 0.17, 0.21, 0.92)
	_tab_idle_style.border_color = Color(0.50, 0.37, 0.39, 1.0)
	_tab_idle_style.set_border_width_all(1)
	_tab_idle_style.set_corner_radius_all(3)

	_tab_active_style = _tab_idle_style.duplicate()
	_tab_active_style.bg_color = Color(0.38, 0.27, 0.23, 1.0)
	_tab_active_style.border_color = Color(1.0, 0.85, 0.45, 1.0)
	_tab_active_style.set_border_width_all(2)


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

	# Centered Semi-Transparent Inventory Window (E)
	_inv_backdrop = ColorRect.new()
	_inv_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inv_backdrop.color = Color(0.07, 0.05, 0.09, 0.34)
	_inv_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_inv_backdrop.visible = false
	root.add_child(_inv_backdrop)

	var inv_center := CenterContainer.new()
	inv_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inv_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(inv_center)

	_inventory_panel = _make_panel(Color(0.16, 0.11, 0.15, 0.78), Color(0.86, 0.72, 0.56, 0.92))
	inv_center.add_child(_inventory_panel)

	_inv_vbox = VBoxContainer.new()
	_inv_vbox.add_theme_constant_override("separation", 5)
	_inventory_panel.add_child(_inv_vbox)

	# Tab Switcher Row + Close button (compact minimums so narrow tabs shrink cleanly)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 3)
	_inv_vbox.add_child(tab_row)

	_tab_backpack_btn = _make_tab_button("Mochila", set_inventory_tab.bind("backpack"), 50.0)
	_tab_backpack_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(_tab_backpack_btn)

	_tab_crafting_btn = _make_tab_button("Crafting", set_inventory_tab.bind("crafting"), 52.0)
	_tab_crafting_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(_tab_crafting_btn)

	_tab_important_btn = _make_tab_button("Importantes", set_inventory_tab.bind("important"), 68.0)
	_tab_important_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(_tab_important_btn)

	_tab_objectives_btn = _make_tab_button("Objetivos", set_inventory_tab.bind("objectives"), 56.0)
	_tab_objectives_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(_tab_objectives_btn)

	var close_inv_btn := SettingsPanels.make_button("X", func() -> void:
		Inventory.toggle_inventory(0)
	, 18.0, 16.0, 8)
	close_inv_btn.focus_mode = Control.FOCUS_NONE
	tab_row.add_child(close_inv_btn)

	# Section 1: Mochila + Você lado a lado (permite arrastar itens entre equipamentos e slots)
	_backpack_section = HBoxContainer.new()
	_backpack_section.add_theme_constant_override("separation", 8)
	_inv_vbox.add_child(_backpack_section)

	_character_section = CharacterTabScript.new()
	_character_section.setup(_on_rich_slot_drop)
	_character_section.layout_changed.connect(_fit_inventory_panel)
	_character_section.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_backpack_section.add_child(_character_section)

	_backpack_section.add_child(VSeparator.new())

	var right_inv_col := VBoxContainer.new()
	right_inv_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_inv_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_inv_col.add_theme_constant_override("separation", 5)
	_backpack_section.add_child(right_inv_col)

	var grid_center := CenterContainer.new()
	right_inv_col.add_child(grid_center)

	_inv_grid = GridContainer.new()
	_inv_grid.columns = Inventory.HOTBAR_SIZE
	_inv_grid.add_theme_constant_override("h_separation", 4)
	_inv_grid.add_theme_constant_override("v_separation", 4)
	grid_center.add_child(_inv_grid)

	for i in range(Inventory.TOTAL_SLOTS):
		var btn := _create_slot_button(i, false)
		_inv_grid.add_child(btn)
		_inv_buttons.append(btn)

	_detail_name = Label.new()
	_detail_name.custom_minimum_size = Vector2(188, 0)
	_detail_name.clip_text = true
	_detail_name.visible = false
	_detail_name.add_theme_font_size_override("font_size", 9)
	_detail_name.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55, 1.0))
	right_inv_col.add_child(_detail_name)

	_detail_desc = Label.new()
	_detail_desc.custom_minimum_size = Vector2(188, 0)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.visible = false
	_detail_desc.add_theme_font_size_override("font_size", 7)
	_detail_desc.add_theme_color_override("font_color", Color(0.92, 0.89, 0.86, 1.0))
	right_inv_col.add_child(_detail_desc)

	# Drop bar with quantity slider
	_drop_bar = HBoxContainer.new()
	_drop_bar.add_theme_constant_override("separation", 5)
	_drop_bar.visible = false
	right_inv_col.add_child(_drop_bar)

	_drop_slider = HSlider.new()
	_drop_slider.min_value = 1
	_drop_slider.max_value = 1
	_drop_slider.step = 1
	_drop_slider.value = 1
	_drop_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drop_slider.value_changed.connect(func(v: float) -> void:
		if _drop_qty_lbl:
			_drop_qty_lbl.text = str(int(round(v)))
	)
	_drop_bar.add_child(_drop_slider)

	_drop_qty_lbl = Label.new()
	_drop_qty_lbl.text = "1"
	_drop_qty_lbl.custom_minimum_size = Vector2(18, 0)
	_drop_qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drop_qty_lbl.add_theme_font_size_override("font_size", 8)
	_drop_qty_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 1.0))
	_drop_bar.add_child(_drop_qty_lbl)

	_drop_btn = SettingsPanels.make_button("Dropar", func() -> void:
		drop_selected_item()
	, 50.0, 16.0, 7)
	_drop_btn.focus_mode = Control.FOCUS_NONE
	_drop_bar.add_child(_drop_btn)

	# Section 2: Crafting (Lista de receitas e requisitos)
	_crafting_section = CraftingTabScript.new()
	_crafting_section.setup(CRAFTING_CONTENT_WIDTH)
	_crafting_section.layout_changed.connect(_fit_inventory_panel)
	_crafting_section.visible = false
	_inv_vbox.add_child(_crafting_section)

	# Section 3: Itens Importantes (Cartas, Chaves, Relíquias)
	_important_section = VBoxContainer.new()
	_important_section.add_theme_constant_override("separation", 4)
	_important_section.visible = false
	_inv_vbox.add_child(_important_section)

	_imp_summary_lbl = Label.new()
	_imp_summary_lbl.add_theme_font_size_override("font_size", 7)
	_imp_summary_lbl.add_theme_color_override("font_color", Color(0.88, 0.80, 0.68, 0.95))
	_important_section.add_child(_imp_summary_lbl)

	_imp_scroll = ScrollContainer.new()
	_imp_scroll.custom_minimum_size = Vector2(IMPORTANT_CONTENT_WIDTH, IMPORTANT_EMPTY_SCROLL_HEIGHT)
	_imp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_imp_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_important_section.add_child(_imp_scroll)

	_imp_list = VBoxContainer.new()
	_imp_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_imp_list.add_theme_constant_override("separation", 3)
	_imp_scroll.add_child(_imp_list)

	_imp_empty_lbl = Label.new()
	_imp_empty_lbl.text = "Nenhum item importante guardado ainda.\nLeia as cartas pela clareira para guardá-las aqui."
	_imp_empty_lbl.custom_minimum_size = Vector2(IMPORTANT_CONTENT_WIDTH - 14.0, 24.0)
	_imp_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_imp_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_imp_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_imp_empty_lbl.add_theme_font_size_override("font_size", 7)
	_imp_empty_lbl.add_theme_color_override("font_color", Color(0.80, 0.75, 0.70, 0.88))
	_imp_list.add_child(_imp_empty_lbl)

	_imp_detail_box = PanelContainer.new()
	var imp_sb := StyleBoxFlat.new()
	imp_sb.bg_color = Color(0.14, 0.10, 0.13, 0.88)
	imp_sb.border_color = Color(0.49, 0.36, 0.38, 0.95)
	imp_sb.set_border_width_all(1)
	imp_sb.set_corner_radius_all(3)
	imp_sb.set_content_margin_all(5)
	_imp_detail_box.add_theme_stylebox_override("panel", imp_sb)
	_imp_detail_box.visible = false
	_important_section.add_child(_imp_detail_box)

	var imp_detail_row := HBoxContainer.new()
	imp_detail_row.add_theme_constant_override("separation", 6)
	_imp_detail_box.add_child(imp_detail_row)

	var imp_detail_text := VBoxContainer.new()
	imp_detail_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imp_detail_text.add_theme_constant_override("separation", 1)
	imp_detail_row.add_child(imp_detail_text)

	_imp_detail_title = Label.new()
	_imp_detail_title.clip_text = true
	_imp_detail_title.add_theme_font_size_override("font_size", 8)
	_imp_detail_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55, 1.0))
	imp_detail_text.add_child(_imp_detail_title)

	_imp_detail_sub = Label.new()
	_imp_detail_sub.custom_minimum_size = Vector2(IMPORTANT_CONTENT_WIDTH - 76.0, 0)
	_imp_detail_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_imp_detail_sub.add_theme_font_size_override("font_size", 7)
	_imp_detail_sub.add_theme_color_override("font_color", Color(0.90, 0.86, 0.80, 0.95))
	imp_detail_text.add_child(_imp_detail_sub)

	_imp_reread_btn = SettingsPanels.make_button("Reler", _on_reread_pressed, 54.0, 18.0, 8)
	_imp_reread_btn.focus_mode = Control.FOCUS_NONE
	_imp_reread_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	imp_detail_row.add_child(_imp_reread_btn)

	# Section 4: Objetivos (Ativos / Concluídos / Todos)
	_objectives_section = ObjectivesTabScript.new()
	_objectives_section.setup(OBJECTIVES_CONTENT_WIDTH, _tab_active_style, _tab_idle_style)
	_objectives_section.layout_changed.connect(_fit_inventory_panel)
	_objectives_section.visible = false
	_inv_vbox.add_child(_objectives_section)

	_lore_locator = LocatorHudScript.new()
	add_child(_lore_locator)

	_letter_reader = ReaderModalScript.new()
	_letter_reader.active_entry_changed.connect(_on_reader_entry_changed)
	add_child(_letter_reader)

	_chest_modal = ChestModalScript.new()
	_chest_modal.opened.connect(func(_c: WorldChest) -> void: _sync_objective_hud_visibility())
	_chest_modal.closed.connect(_sync_objective_hud_visibility)
	add_child(_chest_modal)

	_objective_hud = ObjHud.new()
	_objective_hud.objectives_changed.connect(_on_objectives_hud_changed)
	root.add_child(_objective_hud)

	_intro_sequence = IntroSeqScript.new()
	_intro_sequence.intro_started.connect(_sync_objective_hud_visibility)
	_intro_sequence.intro_finished.connect(_sync_objective_hud_visibility)
	add_child(_intro_sequence)

	_pause_controller = PauseCtrl.new()
	_pause_controller.pause_toggled.connect(_on_pause_toggled)
	root.add_child(_pause_controller)

	var toast := NowPlayingToast.new()
	root.add_child(toast)

	_dev_music_panel = DevMusicPanel.new()
	root.add_child(_dev_music_panel)

	_apply_tab_styles()


func _on_pause_toggled(is_paused: bool) -> void:
	if is_paused:
		if _letter_reader and _letter_reader.is_open():
			_letter_reader.close()
		if _chest_modal and _chest_modal.is_open():
			_chest_modal.close()
		if _dev_music_panel and _dev_music_panel.visible:
			_dev_music_panel.close_panel()
	_sync_objective_hud_visibility()


func _sync_objective_hud_visibility() -> void:
	if _objective_hud:
		var intro_active := _intro_sequence != null and _intro_sequence.is_active()
		var chest_open := _chest_modal != null and _chest_modal.is_open()
		_objective_hud.set_externally_hidden(get_tree().paused or Inventory.is_inventory_open or intro_active or chest_open)


func _make_tab_button(label_text: String, callback: Callable, width: float) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(width, 16.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 8)
	btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 1.0))
	btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -4.0)
		callback.call()
	)
	return btn


func _apply_tab_styles() -> void:
	var tab_pairs := [
		[_tab_backpack_btn, "backpack"],
		[_tab_crafting_btn, "crafting"],
		[_tab_important_btn, "important"],
		[_tab_objectives_btn, "objectives"],
	]
	for pair in tab_pairs:
		var btn: Button = pair[0]
		var tab_id: String = pair[1]
		if btn:
			var s := _tab_active_style if _active_tab == tab_id else _tab_idle_style
			btn.add_theme_stylebox_override("normal", s)
			btn.add_theme_stylebox_override("hover", _tab_active_style)
			btn.add_theme_stylebox_override("pressed", _tab_active_style)


func _on_objectives_hud_changed() -> void:
	if _refreshing_objectives_tab:
		return
	if _objective_hud == null:
		return
	if _tab_objectives_btn:
		_tab_objectives_btn.text = "Objetivos"
	if _objectives_section:
		_objectives_section.refresh_from(_objective_hud)


func _refresh_objectives_tab() -> void:
	if _objective_hud == null or _refreshing_objectives_tab:
		return
	_refreshing_objectives_tab = true
	_objective_hud.refresh()
	if _tab_objectives_btn:
		_tab_objectives_btn.text = "Objetivos"
	if _objectives_section:
		_objectives_section.refresh_from(_objective_hud)
	_refreshing_objectives_tab = false


func _refresh_important_items() -> void:
	var items := Inventory.get_important_items()
	var letter_count := Inventory.get_important_item_count("letter")
	if _tab_important_btn:
		_tab_important_btn.text = "Importantes"
	if _imp_summary_lbl:
		_imp_summary_lbl.text = "Cartas e Itens-Chave  •  %d cartas guardadas" % letter_count

	if _imp_list == null:
		return

	for child in _imp_list.get_children():
		if child != _imp_empty_lbl:
			_imp_list.remove_child(child)
			child.queue_free()

	_imp_empty_lbl.visible = items.is_empty()
	if items.is_empty():
		_selected_important_id = ""
		if _imp_scroll:
			_imp_scroll.custom_minimum_size = Vector2(IMPORTANT_CONTENT_WIDTH, IMPORTANT_EMPTY_SCROLL_HEIGHT)
		if _imp_detail_box:
			_imp_detail_box.visible = false
		_update_important_detail(null)
		_fit_inventory_panel()
		return

	var has_selected := false
	for item in items:
		if String(item.get("id", "")) == _selected_important_id:
			has_selected = true
			break
	if not has_selected:
		_selected_important_id = String(items[0].get("id", ""))

	for item in items:
		var row_btn := _create_important_row(item)
		_imp_list.add_child(row_btn)

	if _imp_scroll:
		var desired_h := clampf(float(items.size()) * 23.0 + 4.0, 26.0, IMPORTANT_MAX_SCROLL_HEIGHT)
		_imp_scroll.custom_minimum_size = Vector2(IMPORTANT_CONTENT_WIDTH, desired_h)
	if _imp_detail_box:
		_imp_detail_box.visible = true
	_update_important_detail(Inventory.get_important_item(_selected_important_id))
	_fit_inventory_panel()


func _create_important_row(entry: Dictionary) -> Button:
	var entry_id := String(entry.get("id", ""))
	var is_sel := entry_id == _selected_important_id
	var is_readable := bool(entry.get("readable", false))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0.0, 20.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	var sb := _style_selected if is_sel else _style_normal
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", _style_selected)
	btn.add_theme_stylebox_override("pressed", _style_selected)
	btn.pressed.connect(_on_important_row_pressed.bind(entry_id))

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 4
	hbox.offset_right = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 5)
	btn.add_child(hbox)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(14, 14)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_path := String(entry.get("icon_path", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	else:
		var item_data := Inventory.get_item_data(String(entry.get("item_id", "")))
		icon.texture = item_data.icon if item_data and item_data.icon else DEFAULT_LETTER_ICON
	hbox.add_child(icon)

	var title_lbl := Label.new()
	title_lbl.text = String(entry.get("title", "Item"))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.clip_text = true
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 8)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 1.0))
	hbox.add_child(title_lbl)

	var tag_lbl := Label.new()
	tag_lbl.text = "Ler >" if is_readable else "Chave"
	tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag_lbl.add_theme_font_size_override("font_size", 7)
	tag_lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.87, 0.48, 1.0) if is_readable else Color(0.75, 0.84, 0.92, 0.95)
	)
	hbox.add_child(tag_lbl)

	return btn


func _on_important_row_pressed(entry_id: String) -> void:
	var already_selected := _selected_important_id == entry_id
	_selected_important_id = entry_id
	AudioManager.play_sfx("inv_move", 0.05, -4.0)
	_refresh_important_items()
	if already_selected:
		var entry := Inventory.get_important_item(entry_id)
		if bool(entry.get("readable", false)):
			reread_important_item(entry_id)


func _on_reread_pressed() -> void:
	if not _selected_important_id.is_empty():
		reread_important_item(_selected_important_id)


func reread_important_item(entry_id: String) -> void:
	if _letter_reader == null:
		return
	var all_items := Inventory.get_important_items()
	var readable_entries: Array[Dictionary] = []
	var target_idx := 0
	for item in all_items:
		if bool(item.get("readable", false)):
			if String(item.get("id", "")) == entry_id:
				target_idx = readable_entries.size()
			readable_entries.append(item)
	if readable_entries.is_empty():
		return
	_selected_important_id = entry_id
	_letter_reader.open_collection(readable_entries, target_idx, true)


func _on_reader_entry_changed(entry_id: String) -> void:
	if Inventory.has_important_item(entry_id):
		_selected_important_id = entry_id
		if _active_tab == "important":
			_refresh_important_items()


func _update_important_detail(entry: Variant) -> void:
	if not (entry is Dictionary) or (entry as Dictionary).is_empty():
		_imp_detail_title.text = "Nenhum item selecionado"
		_imp_detail_sub.text = "Cartas e relíquias encontradas aparecem aqui."
		_imp_reread_btn.visible = false
		return

	var d := entry as Dictionary
	_imp_detail_title.text = String(d.get("title", "Item Importante"))
	var sub := String(d.get("subtitle", ""))
	if sub.is_empty():
		sub = String(d.get("body", ""))
	_imp_detail_sub.text = sub
	var can_read := bool(d.get("readable", false))
	_imp_reread_btn.visible = can_read
	_imp_reread_btn.text = "Reler" if String(d.get("category", "")) == "letter" else "Ler"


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
	btn.slot_kind = "inventory"
	btn.on_drop_callback = _on_slot_dropped
	btn.on_rich_drop_callback = _on_rich_slot_drop
	btn.custom_minimum_size = HOTBAR_SLOT_SIZE if is_hotbar else SLOT_SIZE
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
	select_drop_slot(to_index)
	_refresh_all()


func _on_rich_slot_drop(src: Dictionary, dst: Dictionary) -> void:
	var src_kind := String(src.get("source_kind", "inventory"))
	var dst_kind := String(dst.get("target_kind", "inventory"))
	_move_source_index = -1

	if src_kind == "inventory" and dst_kind == "inventory":
		var from_idx := int(src.get("from_index", -1))
		var to_idx := int(dst.get("to_index", -1))
		Inventory.move_or_swap_slot(from_idx, to_idx)
		AudioManager.play_sfx("inv_move")
		select_drop_slot(to_idx)
	elif src_kind == "inventory" and dst_kind == "equipment":
		var from_idx := int(src.get("from_index", -1))
		var to_key := String(dst.get("to_key", ""))
		var res := Inventory.equip_from_inventory_slot(from_idx, to_key)
		if bool(res.get("ok", false)):
			if _character_section:
				_character_section.clear_feedback()
			AudioManager.play_sfx("inv_open", 0.06, -3.0)
		else:
			if _character_section:
				_character_section.show_feedback(String(res.get("reason", "")), true)
			AudioManager.play_sfx("clink_immune", 0.08, -5.0)
	elif src_kind == "equipment" and dst_kind == "inventory":
		var from_key := String(src.get("from_key", ""))
		var to_idx := int(dst.get("to_index", -1))
		var res := Inventory.unequip_to_inventory_slot(from_key, to_idx)
		if bool(res.get("ok", false)):
			if _character_section:
				_character_section.clear_feedback()
			AudioManager.play_sfx("inv_open", 0.06, -3.0)
			select_drop_slot(to_idx)
		else:
			if _character_section:
				_character_section.show_feedback(String(res.get("reason", "")), true)
			AudioManager.play_sfx("clink_immune", 0.08, -5.0)
	_refresh_all()


func select_drop_slot(slot_index: int) -> void:
	_selected_drop_slot = clampi(slot_index, 0, maxi(0, Inventory.get_active_slot_count() - 1))
	_update_detail_text(_selected_drop_slot)
	_sync_drop_bar()


func drop_selected_item(qty_override: int = -1) -> Dictionary:
	var slot := Inventory.get_slot(_selected_drop_slot)
	if slot.is_empty():
		return {"ok": false, "item_id": "", "amount": 0}
	var qty := qty_override if qty_override > 0 else int(round(_drop_slider.value))
	var res := Inventory.drop_from_slot(_selected_drop_slot, qty)
	if bool(res.get("ok", false)):
		AudioManager.play_sfx("inv_move", 0.10, -2.0)
	_move_source_index = -1
	_refresh_all()
	return res


func _on_item_dropped(item_id: String, amount: int) -> void:
	var tree := get_tree()
	if tree == null or amount <= 0:
		return
	var player := tree.get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		return
	var container := player.get_parent().get_node_or_null("WorldObjects") as Node2D
	if container == null:
		container = player.get_parent() as Node2D
	if container == null:
		return

	var pickup := PICKUP_SCENE.instantiate()
	pickup.global_position = player.global_position + Vector2(randf_range(-3.0, 3.0), 4.0)
	var toss_dir := Vector2(randf_range(-0.45, 0.45), 1.0).normalized()
	pickup.setup(item_id, amount, toss_dir, 1.15)
	container.call_deferred("add_child", pickup)


func _sync_drop_bar() -> void:
	if _drop_bar == null or _drop_slider == null or _drop_qty_lbl == null:
		return
	var slot := Inventory.get_slot(_selected_drop_slot)
	if slot.is_empty():
		_drop_bar.visible = false
		return
	var count := maxi(1, int(slot.get("count", 1)))
	_drop_bar.visible = true
	_drop_slider.min_value = 1
	_drop_slider.max_value = count
	_drop_slider.editable = count > 1
	var clamped_val := clampi(int(round(_drop_slider.value)), 1, count)
	_drop_slider.set_value_no_signal(clamped_val)
	_drop_qty_lbl.text = str(clamped_val)


func _on_slot_pressed(slot_index: int, is_hotbar: bool) -> void:
	if is_hotbar and not Inventory.is_inventory_open:
		Inventory.select_hotbar_slot(slot_index)
		AudioManager.play_sfx("inv_move", 0.06, -6.0)
		return

	if _move_source_index == -1:
		if not Inventory.get_slot(slot_index).is_empty():
			_move_source_index = slot_index
			AudioManager.play_sfx("inv_move", 0.05, -4.0)
			select_drop_slot(slot_index)
	else:
		var target := slot_index
		if target == _move_source_index:
			_move_source_index = -1
			select_drop_slot(target)
		else:
			Inventory.move_or_swap_slot(_move_source_index, target)
			AudioManager.play_sfx("inv_move")
			_move_source_index = -1
			select_drop_slot(target)

	if is_hotbar:
		Inventory.select_hotbar_slot(slot_index)
	_refresh_all()


func _on_slot_hovered(slot_index: int) -> void:
	_update_detail_text(slot_index)


func _on_selected_changed(slot_index: int) -> void:
	if not Inventory.is_inventory_open:
		_selected_drop_slot = slot_index
	_refresh_all()


func _on_inventory_toggled(is_open: bool) -> void:
	_move_source_index = -1
	if _inv_backdrop:
		_inv_backdrop.visible = is_open
	_inventory_panel.visible = is_open
	if is_open:
		if _dev_music_panel and _dev_music_panel.visible:
			_dev_music_panel.close_panel()
		if _character_section:
			_character_section.clear_feedback()
		select_drop_slot(Inventory.selected_hotbar_index)
		if _active_tab == "important":
			_refresh_important_items()
		elif _active_tab == "objectives":
			_refresh_objectives_tab()
		elif _active_tab == "crafting" and _crafting_section:
			_crafting_section.refresh()
	else:
		if _letter_reader and _letter_reader.is_open():
			_letter_reader.close()
	_sync_objective_hud_visibility()
	_refresh_all()
	_fit_inventory_panel()


func _refresh_all() -> void:
	for i in range(Inventory.HOTBAR_SIZE):
		_update_slot_button(_hotbar_buttons[i], i, i == Inventory.selected_hotbar_index, i == _move_source_index)

	var active_limit := Inventory.get_active_slot_count()
	for i in range(Inventory.TOTAL_SLOTS):
		var slot_btn := _inv_buttons[i]
		slot_btn.visible = (i < active_limit)
		if slot_btn.visible:
			_update_slot_button(slot_btn, i, i == _selected_drop_slot, i == _move_source_index)

	var equipped := Inventory.get_equipped_item()
	_equipped_label.text = equipped.display_name if equipped else "Mão livre"

	_sync_drop_bar()
	if _character_section:
		_character_section.refresh()
	if _crafting_section:
		_crafting_section.refresh()
	_fit_inventory_panel()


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
		_detail_name.visible = true
		_detail_desc.visible = true
		_fit_inventory_panel()
		return

	var slot := Inventory.get_slot(slot_index)
	if slot.is_empty():
		_detail_name.text = ""
		_detail_desc.text = ""
		_detail_name.visible = false
		_detail_desc.visible = false
		_fit_inventory_panel()
		return
	var data := Inventory.get_item_data(slot.get("item_id", ""))
	if data:
		_detail_name.text = data.display_name
		_detail_desc.text = data.description
		_detail_name.visible = not _detail_name.text.is_empty()
		_detail_desc.visible = not _detail_desc.text.is_empty()
		_fit_inventory_panel()
