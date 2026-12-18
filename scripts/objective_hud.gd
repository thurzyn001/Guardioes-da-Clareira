class_name ObjectiveHud
extends PanelContainer
## Dynamic objective manager & compact top-left pinned tracker.
## Newly discovered objectives announce at the top of the screen ("Enviado para Objetivos")
## instead of cluttering the HUD; only pinned objectives stay visible on screen.

signal objectives_changed
signal objective_notified(kind: String, title: String, subtitle: String)

const WorldLayoutScript := preload("res://scripts/world_layout.gd")
const GOAL_GRASS: int = 2
const GOAL_SAP: int = 1
const GOAL_STICK: int = 2
const LETTER_SPOT_RADIUS: float = 135.0
const BACKPACK_SPOT_RADIUS: float = 135.0
const GATE_POS := WorldLayoutScript.GATE_POS
const GATE_SPOT_RADIUS: float = 175.0
const GATE_SPOT_Y: float = -285.0
const GATE_EXPLORE_RADIUS: float = 76.0
const POLL_INTERVAL: float = 0.12
const COMPLETE_HIDE_DELAY: float = 3.0

const SORT_MODES := [
	{"id": "default", "label": "Padrão"},
	{"id": "alpha_asc", "label": "A-Z"},
	{"id": "alpha_desc", "label": "Z-A"},
	{"id": "recent", "label": "Recentes"},
	{"id": "status", "label": "Status"},
]

var _collapse_btn: Button
var _rows_box: VBoxContainer
var _row_widgets: Dictionary = {} # obj_id -> {"root": VBoxContainer, "title": Label, "detail": Label}
var _complete_lbl: Label

var _chevron_down_tex: Texture2D
var _chevron_right_tex: Texture2D

var _discovered_ids: Array[String] = ["explore_clearing"]
var _done_map: Dictionary = {}
var _sticky_done: Dictionary = {}
var _pinned_map: Dictionary = {}
var _expanded_map: Dictionary = {}
var _title_map: Dictionary = {}
var _text_map: Dictionary = {}
var _steps_map: Dictionary = {}
var _progress_map: Dictionary = {}
var _complete_timers: Dictionary = {}

var _hud_collapsed: bool = false
var _sort_mode: String = "default"
var _gate_explored: bool = false
var _poll_timer: float = 0.0
var _best_grass: int = 0
var _best_sap: int = 0
var _best_stick: int = 0
var _last_inventory_sig: String = ""

var _externally_hidden: bool = false
var _initial_announced: bool = false
var _all_done_announced: bool = false
var _all_done_now: bool = false
var _suppress_notifications: bool = false
var _bound_signs: Array[LoreSign] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_chevron_down_tex = _build_chevron_icon(true)
	_chevron_right_tex = _build_chevron_icon(false)
	_build_visuals()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 6)

	Inventory.inventory_changed.connect(refresh)
	Inventory.important_items_changed.connect(refresh)
	Inventory.equipment_changed.connect(refresh)
	Inventory.inventory_reset.connect(_on_inventory_reset)

	_suppress_notifications = true
	_bind_signs()
	_bind_signs.call_deferred()
	refresh()
	_suppress_notifications = false


func _exit_tree() -> void:
	if Inventory.inventory_changed.is_connected(refresh):
		Inventory.inventory_changed.disconnect(refresh)
	if Inventory.important_items_changed.is_connected(refresh):
		Inventory.important_items_changed.disconnect(refresh)
	if Inventory.equipment_changed.is_connected(refresh):
		Inventory.equipment_changed.disconnect(refresh)
	if Inventory.inventory_reset.is_connected(_on_inventory_reset):
		Inventory.inventory_reset.disconnect(_on_inventory_reset)
	for s in _bound_signs:
		if is_instance_valid(s) and s.sign_read.is_connected(_on_sign_read):
			s.sign_read.disconnect(_on_sign_read)
	_bound_signs.clear()


func _on_inventory_reset() -> void:
	_sticky_done.clear()
	_best_grass = 0
	_best_sap = 0
	_best_stick = 0
	_last_inventory_sig = ""
	_all_done_announced = false
	refresh()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_poll_timer += delta
	if _poll_timer >= POLL_INTERVAL:
		_poll_timer = 0.0
		poll_discoveries()
	if not _complete_timers.is_empty():
		advance_hud_dismiss_timers(delta)


func announce_initial_objective() -> void:
	if _initial_announced:
		return
	_initial_announced = true
	if _discovered_ids.has("explore_clearing") and not is_objective_done("explore_clearing"):
		objective_notified.emit("new", _get_objective_title("explore_clearing"), "Enviado para Objetivos")


func advance_hud_dismiss_timers(seconds: float) -> void:
	if seconds <= 0.0 or _complete_timers.is_empty():
		return
	var expired: Array[String] = []
	for obj_id in _complete_timers.keys():
		var left := float(_complete_timers[obj_id]) - seconds
		if left <= 0.0:
			expired.append(String(obj_id))
		else:
			_complete_timers[obj_id] = left
	if expired.is_empty():
		return
	for obj_id in expired:
		_complete_timers.erase(obj_id)
		_auto_unpin_completed(obj_id)
	_sync_hud_rows()
	_sync_panel_visibility()
	reset_size()
	objectives_changed.emit()


func _auto_unpin_completed(obj_id: String) -> void:
	if not bool(_pinned_map.get(obj_id, false)):
		return
	_pinned_map[obj_id] = false


func _has_any_visible_hud_content() -> bool:
	for obj_id in _discovered_ids:
		if bool(_pinned_map.get(obj_id, false)):
			return true
	return false


func _sync_panel_visibility() -> void:
	if _externally_hidden:
		visible = false
		return
	visible = _has_any_visible_hud_content()


func set_externally_hidden(hidden: bool) -> void:
	_externally_hidden = hidden
	_sync_panel_visibility()


func has_objective(obj_id: String) -> bool:
	return _discovered_ids.has(obj_id)


func is_objective_done(obj_id: String) -> bool:
	return bool(_done_map.get(obj_id, false))


func is_objective_pinned(obj_id: String) -> bool:
	return _discovered_ids.has(obj_id) and bool(_pinned_map.get(obj_id, false))


func set_objective_pinned(obj_id: String, pinned: bool) -> void:
	if not _discovered_ids.has(obj_id):
		return
	var prev := bool(_pinned_map.get(obj_id, false))
	if prev == pinned:
		return
	_pinned_map[obj_id] = pinned
	if pinned:
		# Manual pin cancels any pending auto-unpin timer (even for completed quests)
		_complete_timers.erase(obj_id)
	else:
		_complete_timers.erase(obj_id)
	_sync_hud_rows()
	_sync_panel_visibility()
	reset_size()
	objectives_changed.emit()


func toggle_objective_pinned(obj_id: String) -> bool:
	var next_state := not is_objective_pinned(obj_id)
	set_objective_pinned(obj_id, next_state)
	return next_state


func get_pinned_objective_ids() -> Array[String]:
	var result: Array[String] = []
	for obj_id in _discovered_ids:
		if bool(_pinned_map.get(obj_id, false)):
			result.append(obj_id)
	return result


func is_objective_expanded(obj_id: String) -> bool:
	return bool(_expanded_map.get(obj_id, false))


func set_objective_expanded(obj_id: String, expanded: bool) -> void:
	if not _discovered_ids.has(obj_id):
		return
	if bool(_expanded_map.get(obj_id, false)) == expanded:
		return
	_expanded_map[obj_id] = expanded
	_sync_hud_rows()
	reset_size()
	objectives_changed.emit()


func toggle_objective_expanded(obj_id: String) -> bool:
	var next_state := not is_objective_expanded(obj_id)
	set_objective_expanded(obj_id, next_state)
	return next_state


func is_hud_collapsed() -> bool:
	return _hud_collapsed


func set_hud_collapsed(collapsed: bool) -> void:
	if _hud_collapsed == collapsed:
		return
	_hud_collapsed = collapsed
	_sync_hud_collapse_ui()
	reset_size()


func toggle_hud_collapsed() -> bool:
	set_hud_collapsed(not _hud_collapsed)
	return _hud_collapsed


func get_sort_mode() -> String:
	return _sort_mode


func set_sort_mode(mode: String) -> void:
	var valid := false
	for opt in SORT_MODES:
		if String(opt["id"]) == mode:
			valid = true
			break
	var normalized := mode if valid else "default"
	if _sort_mode == normalized:
		return
	_sort_mode = normalized
	objectives_changed.emit()


func is_row_visible_in_hud(obj_id: String) -> bool:
	if not is_objective_pinned(obj_id):
		return false
	if _hud_collapsed:
		return false
	if not _row_widgets.has(obj_id):
		return false
	var root_box := (_row_widgets[obj_id] as Dictionary).get("root") as Control
	return root_box != null and root_box.visible


func get_visible_objective_ids() -> Array[String]:
	if _hud_collapsed:
		return []
	return get_pinned_objective_ids()


func get_objectives(filter_mode: String = "all", sort_mode: String = "") -> Array[Dictionary]:
	var active_sort := sort_mode if not sort_mode.is_empty() else _sort_mode
	var result: Array[Dictionary] = []
	for idx in range(_discovered_ids.size()):
		var obj_id := _discovered_ids[idx]
		var done := bool(_done_map.get(obj_id, false))
		var pinned := bool(_pinned_map.get(obj_id, false))
		if filter_mode == "active" and done:
			continue
		if filter_mode == "completed" and not done:
			continue
		if filter_mode == "pinned" and not pinned:
			continue
		var steps_copy: Array[Dictionary] = []
		var raw_steps: Variant = _steps_map.get(obj_id, [])
		if raw_steps is Array:
			for st in (raw_steps as Array):
				if st is Dictionary:
					steps_copy.append((st as Dictionary).duplicate(true))
		result.append({
			"id": obj_id,
			"title": String(_title_map.get(obj_id, _get_objective_title(obj_id))),
			"text": String(_text_map.get(obj_id, _get_objective_title(obj_id))),
			"detail": _get_objective_detail(obj_id),
			"steps": steps_copy,
			"progress_ratio": float(_progress_map.get(obj_id, -1.0)),
			"done": done,
			"pinned": pinned,
			"expanded": bool(_expanded_map.get(obj_id, false)),
			"order": idx,
		})

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _compare_objectives(a, b, active_sort)
	)
	return result


func get_objective_counts() -> Dictionary:
	var active_cnt := 0
	var completed_cnt := 0
	var pinned_cnt := 0
	for obj_id in _discovered_ids:
		if bool(_done_map.get(obj_id, false)):
			completed_cnt += 1
		else:
			active_cnt += 1
		if bool(_pinned_map.get(obj_id, false)):
			pinned_cnt += 1
	return {
		"active": active_cnt,
		"completed": completed_cnt,
		"pinned": pinned_cnt,
		"all": _discovered_ids.size(),
	}


static func _normalize_sort_key(raw: String) -> String:
	var s := raw.to_lower()
	const ACCENT_MAP := {
		"á": "a", "à": "a", "â": "a", "ã": "a", "ä": "a",
		"é": "e", "è": "e", "ê": "e", "ë": "e",
		"í": "i", "ì": "i", "î": "i", "ï": "i",
		"ó": "o", "ò": "o", "ô": "o", "õ": "o", "ö": "o",
		"ú": "u", "ù": "u", "û": "u", "ü": "u",
		"ç": "c",
	}
	for ch in ACCENT_MAP.keys():
		if s.contains(ch):
			s = s.replace(ch, ACCENT_MAP[ch])
	return s


static func _compare_objectives(a: Dictionary, b: Dictionary, sort_mode: String) -> bool:
	var key_a := _normalize_sort_key(String(a.get("title", "")))
	var key_b := _normalize_sort_key(String(b.get("title", "")))
	var order_a := int(a.get("order", 0))
	var order_b := int(b.get("order", 0))
	var done_a := bool(a.get("done", false))
	var done_b := bool(b.get("done", false))
	var pin_a := bool(a.get("pinned", false))
	var pin_b := bool(b.get("pinned", false))

	match sort_mode:
		"alpha_asc":
			if key_a != key_b:
				return key_a < key_b
			return order_a < order_b
		"alpha_desc":
			if key_a != key_b:
				return key_a > key_b
			return order_a < order_b
		"recent":
			if order_a != order_b:
				return order_a > order_b
			return key_a < key_b
		"status":
			if done_a != done_b:
				return not done_a
			if key_a != key_b:
				return key_a < key_b
			return order_a < order_b
		_:
			# "default" (Padrão): Pinned first -> Active -> Completed -> Discovery order
			if pin_a != pin_b:
				return pin_a
			if done_a != done_b:
				return not done_a
			return order_a < order_b


func _get_objective_title(obj_id: String) -> String:
	match obj_id:
		"explore_clearing":
			return "Explorar a clareira"
		"find_info":
			return "Encontrar informações"
		"explore_gate":
			return "Explorar o portão ao norte"
		"check_backpack":
			return "Ver o que há na mochila"
		"gather_torch_materials":
			return "Itens para tocha"
	return obj_id


func _get_objective_detail(obj_id: String) -> String:
	match obj_id:
		"explore_clearing":
			return "Caminhe pela clareira para descobrir pistas sobre onde você está."
		"find_info":
			return "Leia as cartas deixadas pelos vigias para entender o que aconteceu."
		"explore_gate":
			return "Aproxime-se do portão de pedra ao norte da clareira."
		"check_backpack":
			return "Examine a mochila deixada ao lado da Carta do Último Vigia."
		"gather_torch_materials":
			return "Corte grama com a espada, colha seiva de árvores e junte ou refine gravetos."
	return ""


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


func _on_sign_read(sign_id: String) -> void:
	_unlock_objective("find_info", true)
	if sign_id == "north_gate":
		_unlock_objective("explore_gate", true)
		_gate_explored = true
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
	vbox.custom_minimum_size = Vector2(168, 0)
	vbox.add_theme_constant_override("separation", 2)
	add_child(vbox)

	var hdr_row := HBoxContainer.new()
	hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_row.add_theme_constant_override("separation", 4)
	vbox.add_child(hdr_row)

	var hdr := Label.new()
	hdr.text = "Objetivos"
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_font_size_override("font_size", 7)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
	hdr_row.add_child(hdr)

	_collapse_btn = Button.new()
	_collapse_btn.custom_minimum_size = Vector2(14.0, 12.0)
	_collapse_btn.focus_mode = Control.FOCUS_NONE
	_collapse_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_collapse_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_collapse_btn.expand_icon = false
	_collapse_btn.tooltip_text = "Recolher / expandir objetivos fixados"
	var c_idle := StyleBoxFlat.new()
	c_idle.bg_color = Color(0.27, 0.19, 0.23, 0.86)
	c_idle.border_color = Color(0.58, 0.44, 0.42, 0.92)
	c_idle.set_border_width_all(1)
	c_idle.set_corner_radius_all(2)
	var c_hover := c_idle.duplicate() as StyleBoxFlat
	c_hover.bg_color = Color(0.38, 0.27, 0.25, 0.96)
	c_hover.border_color = Color(1.0, 0.85, 0.45, 1.0)
	_collapse_btn.add_theme_stylebox_override("normal", c_idle)
	_collapse_btn.add_theme_stylebox_override("hover", c_hover)
	_collapse_btn.add_theme_stylebox_override("pressed", c_hover)
	_collapse_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx("inv_move", 0.05, -6.0)
		toggle_hud_collapsed()
	)
	hdr_row.add_child(_collapse_btn)

	_rows_box = VBoxContainer.new()
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_box.add_theme_constant_override("separation", 3)
	vbox.add_child(_rows_box)

	_complete_lbl = Label.new()
	_complete_lbl.text = "Tudo pronto! Agora você tem itens para fazer uma luz."
	_complete_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_complete_lbl.custom_minimum_size = Vector2(166, 0)
	_complete_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_complete_lbl.visible = false
	_complete_lbl.add_theme_font_size_override("font_size", 6)
	_complete_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52, 1.0))
	vbox.add_child(_complete_lbl)

	_sync_hud_collapse_ui()


func _sync_hud_collapse_ui() -> void:
	if _rows_box:
		_rows_box.visible = not _hud_collapsed
	if _complete_lbl:
		_complete_lbl.visible = _all_done_now and _has_any_visible_hud_content() and not _hud_collapsed
	if _collapse_btn:
		_collapse_btn.icon = _chevron_right_tex if _hud_collapsed else _chevron_down_tex


func _ensure_row_widget(obj_id: String) -> Dictionary:
	if _row_widgets.has(obj_id):
		return _row_widgets[obj_id] as Dictionary
	var row_box := VBoxContainer.new()
	row_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.add_theme_constant_override("separation", 1)
	_rows_box.add_child(row_box)

	var title_lbl := Label.new()
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.custom_minimum_size = Vector2(166, 0)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.add_theme_font_size_override("font_size", 6)
	title_lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.86, 1.0))
	row_box.add_child(title_lbl)

	var detail_lbl := Label.new()
	detail_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_lbl.custom_minimum_size = Vector2(162, 0)
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_lbl.visible = false
	detail_lbl.add_theme_font_size_override("font_size", 5)
	detail_lbl.add_theme_color_override("font_color", Color(0.84, 0.79, 0.74, 0.90))
	row_box.add_child(detail_lbl)

	var widget := {
		"root": row_box,
		"title": title_lbl,
		"detail": detail_lbl,
	}
	_row_widgets[obj_id] = widget
	return widget


func _sync_hud_rows() -> void:
	if _rows_box == null:
		return
	for obj_id in _discovered_ids:
		var widget := _ensure_row_widget(obj_id)
		var root_box := widget["root"] as VBoxContainer
		var title_lbl := widget["title"] as Label
		var detail_lbl := widget["detail"] as Label
		var is_pinned := bool(_pinned_map.get(obj_id, false))
		var is_done := bool(_done_map.get(obj_id, false))
		var is_expanded := bool(_expanded_map.get(obj_id, false))
		root_box.visible = is_pinned
		if not is_pinned:
			continue
		_apply_step_label(title_lbl, is_done, String(_text_map.get(obj_id, _get_objective_title(obj_id))))
		var det := _get_objective_detail(obj_id)
		detail_lbl.text = "  " + det if not det.is_empty() else ""
		detail_lbl.visible = is_expanded and not det.is_empty()
	_sync_hud_collapse_ui()


func _unlock_objective(obj_id: String, animate_hint: bool = false) -> bool:
	if _discovered_ids.has(obj_id):
		return false
	_discovered_ids.append(obj_id)
	if not _suppress_notifications:
		if animate_hint and not _externally_hidden and is_inside_tree():
			AudioManager.play_sfx("inv_move", 0.14, -14.0)
		objective_notified.emit("new", _get_objective_title(obj_id), "Enviado para Objetivos")
	return true


func poll_discoveries() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var player := tree.get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		return
	if player.get("is_in_cutscene") == true:
		return

	var changed := false
	var p_pos := player.global_position

	# Spot nearby letters -> unlock "Encontrar informações"
	if not _discovered_ids.has("find_info"):
		for node in tree.get_nodes_in_group("lore_signs"):
			var sign_node := node as Node2D
			if sign_node and is_instance_valid(sign_node) and not sign_node.is_queued_for_deletion():
				if p_pos.distance_to(sign_node.global_position) <= LETTER_SPOT_RADIUS:
					changed = _unlock_objective("find_info", true) or changed
					break

	# Spot nearby backpack -> unlock "Ver o que há na mochila"
	if not _discovered_ids.has("check_backpack"):
		for node in tree.get_nodes_in_group("starter_backpacks"):
			var bp := node as Node2D
			if bp and is_instance_valid(bp) and not bp.is_queued_for_deletion():
				if p_pos.distance_to(bp.global_position) <= BACKPACK_SPOT_RADIUS:
					changed = _unlock_objective("check_backpack", true) or changed
					break

	# Approach northern wall/gate -> unlock & later complete "Explorar o portão ao norte"
	if p_pos.distance_to(GATE_POS) <= GATE_SPOT_RADIUS or p_pos.y <= GATE_SPOT_Y:
		changed = _unlock_objective("explore_gate", true) or changed

	if not _gate_explored:
		if p_pos.distance_to(Vector2(0.0, -440.0)) <= GATE_EXPLORE_RADIUS or (absf(p_pos.x) <= 56.0 and p_pos.y <= -410.0):
			_gate_explored = true
			changed = _unlock_objective("explore_gate", true) or changed
			changed = true

	# Also catch any inventory/chest/equipment item progress changes even if a signal was bypassed
	var cur_sig := _compute_inventory_signature()
	if cur_sig != _last_inventory_sig:
		changed = true

	if changed:
		refresh()


func _count_owned_item(item_id: String) -> int:
	# Count every slot in Inventory (including off_hand/equipment) plus placed WorldChests
	var total := 0
	for i in range(Inventory.slots.size()):
		var slot := Inventory.slots[i]
		if slot is Dictionary and String(slot.get("item_id", "")) == item_id:
			total += int(slot.get("count", 0))
	for eq_slot in Inventory.EQUIPMENT_SLOTS:
		if Inventory.get_equipment_item_id(eq_slot) == item_id:
			total += Inventory.get_equipment_item_count(eq_slot)
	var tree := get_tree()
	if tree:
		for node in tree.get_nodes_in_group("world_chests"):
			if is_instance_valid(node) and "slots" in node:
				var chest_slots: Array = node.get("slots")
				for cslot in chest_slots:
					if cslot is Dictionary and String(cslot.get("item_id", "")) == item_id:
						total += int(cslot.get("count", 0))
	return total


func _compute_inventory_signature() -> String:
	return "%d:%d:%d:%d:%d" % [
		_count_owned_item("grass"),
		_count_owned_item("sap"),
		_count_owned_item("stick"),
		1 if Inventory.has_starter_tools() else 0,
		Inventory.get_important_item_count("letter"),
	]


func refresh() -> void:
	var collected_letters := Inventory.get_important_items("letter")
	var collected_ids: Dictionary = {}
	for item in collected_letters:
		var meta: Variant = item.get("meta", {})
		if meta is Dictionary and meta.has("sign_id"):
			collected_ids[String(meta["sign_id"])] = true

	var read_signs := collected_letters.size()
	var uncollected_world_signs := 0

	var tree := get_tree()
	if tree:
		for node in tree.get_nodes_in_group("lore_signs"):
			var sign_node := node as LoreSign
			if sign_node and is_instance_valid(sign_node) and not sign_node.is_queued_for_deletion():
				var sid := sign_node.sign_id
				if collected_ids.has(sid):
					continue
				if sign_node.has_been_read:
					read_signs += 1
				else:
					uncollected_world_signs += 1

	var total_signs := read_signs + uncollected_world_signs
	var signs_target := maxi(1, total_signs)
	var tools_obtained := Inventory.has_starter_tools() or bool(_sticky_done.get("check_backpack", false))
	var grass_now := _count_owned_item("grass")
	var sap_now := _count_owned_item("sap")
	var stick_now := _count_owned_item("stick")
	_best_grass = maxi(_best_grass, grass_now)
	_best_sap = maxi(_best_sap, sap_now)
	_best_stick = maxi(_best_stick, stick_now)
	var grass_cnt := _best_grass
	var sap_cnt := _best_sap
	var stick_cnt := _best_stick
	_last_inventory_sig = _compute_inventory_signature()

	# Auto-unlock objectives implied by current inventory/letter progress
	if read_signs >= 1:
		_unlock_objective("find_info", true)
	if Inventory.has_important_letter("north_gate"):
		_unlock_objective("explore_gate", true)
		_gate_explored = true
	if tools_obtained:
		_sticky_done["check_backpack"] = true
		_unlock_objective("check_backpack", true)
		# Discovering tools unlocks gathering materials for a simple torch whether or not any letter was read
		_unlock_objective("gather_torch_materials", true)
	if grass_cnt >= GOAL_GRASS and sap_cnt >= GOAL_SAP and stick_cnt >= GOAL_STICK:
		_sticky_done["gather_torch_materials"] = true
	if total_signs > 0 and read_signs >= signs_target:
		_sticky_done["find_info"] = true
	if _gate_explored or Inventory.has_important_letter("north_gate"):
		_sticky_done["explore_gate"] = true

	var next_done := {
		"explore_clearing": _discovered_ids.size() > 1,
		"find_info": bool(_sticky_done.get("find_info", false)) or (total_signs > 0 and read_signs >= signs_target),
		"explore_gate": bool(_sticky_done.get("explore_gate", false)) or _gate_explored or Inventory.has_important_letter("north_gate"),
		"check_backpack": tools_obtained,
		"gather_torch_materials": bool(_sticky_done.get("gather_torch_materials", false)) or (grass_cnt >= GOAL_GRASS and sap_cnt >= GOAL_SAP and stick_cnt >= GOAL_STICK),
	}

	var g_clamped := mini(grass_cnt, GOAL_GRASS)
	var s_clamped := mini(sap_cnt, GOAL_SAP)
	var st_clamped := mini(stick_cnt, GOAL_STICK)
	var r_clamped := mini(read_signs, signs_target)

	_title_map["explore_clearing"] = _get_objective_title("explore_clearing")
	_title_map["find_info"] = _get_objective_title("find_info")
	_title_map["explore_gate"] = _get_objective_title("explore_gate")
	_title_map["check_backpack"] = _get_objective_title("check_backpack")
	_title_map["gather_torch_materials"] = _get_objective_title("gather_torch_materials")

	_text_map["explore_clearing"] = "Explorar a clareira"
	_text_map["find_info"] = "Encontrar informações (%d/%d cartas)" % [r_clamped, signs_target]
	_text_map["explore_gate"] = "Explorar o portão ao norte"
	_text_map["check_backpack"] = "Ver o que há na mochila"
	_text_map["gather_torch_materials"] = "Itens para tocha (Grama %d/%d, Seiva %d/%d, Grav %d/%d)" % [
		g_clamped, GOAL_GRASS, s_clamped, GOAL_SAP, st_clamped, GOAL_STICK
	]

	_steps_map["explore_clearing"] = []
	_steps_map["explore_gate"] = []
	_steps_map["check_backpack"] = []
	_steps_map["find_info"] = [
		{"label": "Cartas lidas", "current": r_clamped, "target": signs_target, "done": r_clamped >= signs_target},
	]
	_steps_map["gather_torch_materials"] = [
		{"label": "Grama", "current": g_clamped, "target": GOAL_GRASS, "done": g_clamped >= GOAL_GRASS},
		{"label": "Seiva", "current": s_clamped, "target": GOAL_SAP, "done": s_clamped >= GOAL_SAP},
		{"label": "Gravetos", "current": st_clamped, "target": GOAL_STICK, "done": st_clamped >= GOAL_STICK},
	]

	_progress_map["explore_clearing"] = -1.0
	_progress_map["explore_gate"] = -1.0
	_progress_map["check_backpack"] = -1.0
	_progress_map["find_info"] = clampf(float(r_clamped) / float(signs_target), 0.0, 1.0)
	_progress_map["gather_torch_materials"] = clampf(
		float(g_clamped + s_clamped + st_clamped) / float(GOAL_GRASS + GOAL_SAP + GOAL_STICK),
		0.0,
		1.0
	)

	var newly_completed: Array[String] = []
	for obj_id in _discovered_ids:
		var was_done := bool(_done_map.get(obj_id, false))
		var is_done := bool(next_done.get(obj_id, false))
		_done_map[obj_id] = is_done

		if is_done:
			if not was_done:
				newly_completed.append(obj_id)
				if bool(_pinned_map.get(obj_id, false)) and not _complete_timers.has(obj_id):
					_complete_timers[obj_id] = COMPLETE_HIDE_DELAY
		else:
			_complete_timers.erase(obj_id)

	var all_done := (
		bool(_done_map.get("explore_clearing", false))
		and _discovered_ids.has("find_info") and bool(_done_map.get("find_info", false))
		and _discovered_ids.has("explore_gate") and bool(_done_map.get("explore_gate", false))
		and _discovered_ids.has("check_backpack") and bool(_done_map.get("check_backpack", false))
		and _discovered_ids.has("gather_torch_materials") and bool(_done_map.get("gather_torch_materials", false))
	)
	_all_done_now = all_done
	_complete_lbl.visible = _all_done_now and _has_any_visible_hud_content() and not _hud_collapsed

	if not _suppress_notifications:
		for completed_id in newly_completed:
			objective_notified.emit("completed", _get_objective_title(completed_id), "Objetivo concluído")
		if all_done and not _all_done_announced:
			_all_done_announced = true
			objective_notified.emit("all_completed", "Tudo pronto! Agora você tem itens para fazer uma luz.", "Objetivos concluídos")

	_sync_hud_rows()
	_sync_panel_visibility()
	reset_size()
	objectives_changed.emit()


func _apply_step_label(lbl: Label, done: bool, text_body: String) -> void:
	lbl.text = "%s %s" % ["[x]" if done else "[ ]", text_body]
	lbl.add_theme_color_override(
		"font_color",
		Color(0.58, 0.90, 0.56, 1.0) if done else Color(0.95, 0.92, 0.86, 1.0)
	)


static func _build_chevron_icon(point_down: bool) -> Texture2D:
	var img := Image.create(7, 7, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := Color(1.0, 0.91, 0.68, 1.0)
	if point_down:
		for x in range(1, 6):
			img.set_pixel(x, 2, col)
		for x in range(2, 5):
			img.set_pixel(x, 3, col)
		img.set_pixel(3, 4, col)
	else:
		for y in range(1, 6):
			img.set_pixel(2, y, col)
		for y in range(2, 5):
			img.set_pixel(3, y, col)
		img.set_pixel(4, 3, col)
	return ImageTexture.create_from_image(img)


func export_save_state() -> Dictionary:
	var disc: Array = []
	for obj_id in _discovered_ids:
		disc.append(obj_id)
	var pinned: Array = []
	for obj_id in _discovered_ids:
		if bool(_pinned_map.get(obj_id, false)):
			pinned.append(obj_id)
	var expanded: Array = []
	for obj_id in _discovered_ids:
		if bool(_expanded_map.get(obj_id, false)):
			expanded.append(obj_id)
	return {
		"discovered_ids": disc,
		"done_map": _done_map.duplicate(true),
		"sticky_done": _sticky_done.duplicate(true),
		"pinned_ids": pinned,
		"expanded_ids": expanded,
		"hud_collapsed": _hud_collapsed,
		"sort_mode": _sort_mode,
		"gate_explored": _gate_explored,
		"best_grass": _best_grass,
		"best_sap": _best_sap,
		"best_stick": _best_stick,
		"initial_announced": _initial_announced,
		"all_done_announced": _all_done_announced,
	}


func import_save_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	if _rows_box:
		for child in _rows_box.get_children():
			child.queue_free()
	_row_widgets.clear()
	_complete_timers.clear()
	_discovered_ids.clear()
	_done_map.clear()
	_sticky_done.clear()
	_pinned_map.clear()
	_expanded_map.clear()

	var raw_disc: Variant = data.get("discovered_ids", [])
	if raw_disc is Array:
		for entry in raw_disc:
			var obj_id := String(entry)
			if not obj_id.is_empty() and not _discovered_ids.has(obj_id):
				_discovered_ids.append(obj_id)
	if _discovered_ids.is_empty():
		_discovered_ids.append("explore_clearing")

	var raw_done: Variant = data.get("done_map", {})
	if raw_done is Dictionary:
		for k in (raw_done as Dictionary).keys():
			_done_map[String(k)] = bool((raw_done as Dictionary)[k])

	var raw_sticky: Variant = data.get("sticky_done", {})
	if raw_sticky is Dictionary:
		for k in (raw_sticky as Dictionary).keys():
			_sticky_done[String(k)] = bool((raw_sticky as Dictionary)[k])

	var raw_pinned: Variant = data.get("pinned_ids", [])
	if raw_pinned is Array:
		for p_id in raw_pinned:
			var sid := String(p_id)
			if _discovered_ids.has(sid):
				_pinned_map[sid] = true

	var raw_expanded: Variant = data.get("expanded_ids", [])
	if raw_expanded is Array:
		for e_id in raw_expanded:
			var sid := String(e_id)
			if _discovered_ids.has(sid):
				_expanded_map[sid] = true

	_hud_collapsed = bool(data.get("hud_collapsed", false))
	var saved_sort := String(data.get("sort_mode", "default"))
	_sort_mode = "default"
	for opt in SORT_MODES:
		if String(opt["id"]) == saved_sort:
			_sort_mode = saved_sort
			break

	_gate_explored = bool(data.get("gate_explored", false))
	_best_grass = int(data.get("best_grass", 0))
	_best_sap = int(data.get("best_sap", 0))
	_best_stick = int(data.get("best_stick", 0))
	_initial_announced = bool(data.get("initial_announced", true))
	_all_done_announced = bool(data.get("all_done_announced", false))
	_last_inventory_sig = ""
	modulate.a = 1.0

	_suppress_notifications = true
	var tree := get_tree()
	if tree:
		var toast := tree.get_first_node_in_group("objective_toast")
		if toast and toast.has_method("clear_queue"):
			toast.call("clear_queue")
	_bind_signs()
	refresh()
	_suppress_notifications = false
