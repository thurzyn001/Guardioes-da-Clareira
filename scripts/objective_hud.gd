class_name ObjectiveHud
extends PanelContainer
## Dynamic top-left objective tracker that starts with "Explorar a clareira", unlocks
## new objectives on exploration, and auto-hides completed objectives shortly after completion.

signal objectives_changed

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

var _rows_box: VBoxContainer
var _row_labels: Dictionary = {}
var _complete_lbl: Label

var _discovered_ids: Array[String] = ["explore_clearing"]
var _done_map: Dictionary = {}
var _sticky_done: Dictionary = {}
var _text_map: Dictionary = {}
var _complete_timers: Dictionary = {}
var _hud_dismissed_map: Dictionary = {}
var _gate_explored: bool = false
var _poll_timer: float = 0.0
var _best_grass: int = 0
var _best_sap: int = 0
var _best_stick: int = 0
var _last_inventory_sig: String = ""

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
	Inventory.important_items_changed.connect(refresh)
	Inventory.equipment_changed.connect(refresh)
	Inventory.inventory_reset.connect(_on_inventory_reset)
	_bind_signs()
	_bind_signs.call_deferred()
	refresh()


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
	refresh()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	if not _dismissed:
		_poll_timer += delta
		if _poll_timer >= POLL_INTERVAL:
			_poll_timer = 0.0
			poll_discoveries()
	if not _complete_timers.is_empty():
		advance_hud_dismiss_timers(delta)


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
		_dismiss_hud_row(obj_id)
	_sync_panel_visibility()
	reset_size()


func _dismiss_hud_row(obj_id: String) -> void:
	if bool(_hud_dismissed_map.get(obj_id, false)):
		return
	_hud_dismissed_map[obj_id] = true
	if not _row_labels.has(obj_id):
		return
	var lbl := _row_labels[obj_id] as Label
	if lbl == null or not is_instance_valid(lbl):
		return
	if visible and is_inside_tree() and DisplayServer.get_name() != "headless":
		var tw := create_tween()
		tw.tween_property(lbl, "modulate:a", 0.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			if is_instance_valid(lbl) and bool(_hud_dismissed_map.get(obj_id, false)):
				lbl.visible = false
				_sync_panel_visibility()
				reset_size()
		)
	else:
		lbl.visible = false


func _has_any_visible_hud_content() -> bool:
	if _complete_lbl and _complete_lbl.visible:
		return true
	for obj_id in _discovered_ids:
		if not bool(_hud_dismissed_map.get(obj_id, false)):
			return true
	return false


func _sync_panel_visibility() -> void:
	if _dismissed or _externally_hidden:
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


func is_row_visible_in_hud(obj_id: String) -> bool:
	if not _discovered_ids.has(obj_id):
		return false
	if bool(_hud_dismissed_map.get(obj_id, false)):
		return false
	if not _row_labels.has(obj_id):
		return false
	var lbl := _row_labels[obj_id] as Label
	return lbl != null and lbl.visible


func get_visible_objective_ids() -> Array[String]:
	var result: Array[String] = []
	for obj_id in _discovered_ids:
		if not bool(_hud_dismissed_map.get(obj_id, false)):
			result.append(obj_id)
	return result


func get_objectives(filter_mode: String = "all") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for obj_id in _discovered_ids:
		var done := bool(_done_map.get(obj_id, false))
		if filter_mode == "active" and done:
			continue
		if filter_mode == "completed" and not done:
			continue
		result.append({
			"id": obj_id,
			"text": String(_text_map.get(obj_id, obj_id)),
			"detail": _get_objective_detail(obj_id),
			"done": done,
		})
	return result


func get_objective_counts() -> Dictionary:
	var active_cnt := 0
	var completed_cnt := 0
	for obj_id in _discovered_ids:
		if bool(_done_map.get(obj_id, false)):
			completed_cnt += 1
		else:
			active_cnt += 1
	return {
		"active": active_cnt,
		"completed": completed_cnt,
		"all": _discovered_ids.size(),
	}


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
	vbox.custom_minimum_size = Vector2(172, 0)
	vbox.add_theme_constant_override("separation", 2)
	add_child(vbox)

	var hdr := Label.new()
	hdr.text = "Objetivos"
	hdr.add_theme_font_size_override("font_size", 7)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.87, 0.50, 1.0))
	vbox.add_child(hdr)

	_rows_box = VBoxContainer.new()
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_box.add_theme_constant_override("separation", 2)
	vbox.add_child(_rows_box)

	_ensure_row_label("explore_clearing")

	_complete_lbl = Label.new()
	_complete_lbl.text = "Tudo pronto! Agora você tem itens para fazer uma luz."
	_complete_lbl.custom_minimum_size = Vector2(170, 0)
	_complete_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_complete_lbl.visible = false
	_complete_lbl.add_theme_font_size_override("font_size", 6)
	_complete_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52, 1.0))
	vbox.add_child(_complete_lbl)


func _ensure_row_label(obj_id: String) -> Label:
	if _row_labels.has(obj_id):
		return _row_labels[obj_id] as Label
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.custom_minimum_size = Vector2(170, 0)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 6)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.86, 1.0))
	_rows_box.add_child(lbl)
	_row_labels[obj_id] = lbl
	return lbl


func _unlock_objective(obj_id: String, animate_hint: bool = false) -> bool:
	if _discovered_ids.has(obj_id):
		return false
	_discovered_ids.append(obj_id)
	var lbl := _ensure_row_label(obj_id)
	lbl.visible = true
	lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if animate_hint and not _externally_hidden and not _dismissed and is_inside_tree():
		AudioManager.play_sfx("inv_move", 0.14, -14.0)
		lbl.modulate = Color(1.0, 0.94, 0.58, 0.0)
		var tw := create_tween()
		tw.tween_property(lbl, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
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

	_text_map["explore_clearing"] = "Explorar a clareira"
	_text_map["find_info"] = "Encontrar informações (%d/%d cartas)" % [read_signs, signs_target]
	_text_map["explore_gate"] = "Explorar o portão ao norte"
	_text_map["check_backpack"] = "Ver o que há na mochila"
	_text_map["gather_torch_materials"] = "Itens p/ tocha (Grama %d/%d, Seiva %d/%d, Grav %d/%d)" % [
		mini(grass_cnt, GOAL_GRASS),
		GOAL_GRASS,
		mini(sap_cnt, GOAL_SAP),
		GOAL_SAP,
		mini(stick_cnt, GOAL_STICK),
		GOAL_STICK,
	]

	for obj_id in _discovered_ids:
		var was_done := bool(_done_map.get(obj_id, false))
		var is_done := bool(next_done.get(obj_id, false))
		_done_map[obj_id] = is_done

		var lbl := _ensure_row_label(obj_id)
		_apply_step_label(lbl, is_done, String(_text_map.get(obj_id, obj_id)))

		if is_done:
			if not was_done and not bool(_hud_dismissed_map.get(obj_id, false)) and not _complete_timers.has(obj_id):
				_complete_timers[obj_id] = COMPLETE_HIDE_DELAY
		else:
			# If progress dropped below target (e.g. inventory reset), keep row active in HUD again
			_complete_timers.erase(obj_id)
			if bool(_hud_dismissed_map.get(obj_id, false)):
				_hud_dismissed_map.erase(obj_id)
				lbl.visible = true
				lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)

	var all_done := (
		bool(_done_map.get("explore_clearing", false))
		and _discovered_ids.has("find_info") and bool(_done_map.get("find_info", false))
		and _discovered_ids.has("explore_gate") and bool(_done_map.get("explore_gate", false))
		and _discovered_ids.has("check_backpack") and bool(_done_map.get("check_backpack", false))
		and _discovered_ids.has("gather_torch_materials") and bool(_done_map.get("gather_torch_materials", false))
	)
	_complete_lbl.visible = all_done
	_sync_panel_visibility()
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

	objectives_changed.emit()


func _apply_step_label(lbl: Label, done: bool, text_body: String) -> void:
	lbl.text = "%s %s" % ["[x]" if done else "[ ]", text_body]
	lbl.add_theme_color_override(
		"font_color",
		Color(0.58, 0.90, 0.56, 1.0) if done else Color(0.95, 0.92, 0.86, 1.0)
	)


func export_save_state() -> Dictionary:
	var disc: Array = []
	for obj_id in _discovered_ids:
		disc.append(obj_id)
	return {
		"discovered_ids": disc,
		"done_map": _done_map.duplicate(true),
		"sticky_done": _sticky_done.duplicate(true),
		"hud_dismissed_map": _hud_dismissed_map.duplicate(true),
		"gate_explored": _gate_explored,
		"best_grass": _best_grass,
		"best_sap": _best_sap,
		"best_stick": _best_stick,
		"dismissed": _dismissed,
	}


func import_save_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	if _rows_box:
		for child in _rows_box.get_children():
			child.queue_free()
	_row_labels.clear()
	_complete_timers.clear()
	_discovered_ids.clear()
	_done_map.clear()
	_sticky_done.clear()
	_hud_dismissed_map.clear()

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

	var raw_hud_dismissed: Variant = data.get("hud_dismissed_map", {})
	if raw_hud_dismissed is Dictionary:
		for k in (raw_hud_dismissed as Dictionary).keys():
			if bool((raw_hud_dismissed as Dictionary)[k]):
				_hud_dismissed_map[String(k)] = true

	_gate_explored = bool(data.get("gate_explored", false))
	_best_grass = int(data.get("best_grass", 0))
	_best_sap = int(data.get("best_sap", 0))
	_best_stick = int(data.get("best_stick", 0))
	_dismissed = bool(data.get("dismissed", false))
	_fade_started = _dismissed
	_last_inventory_sig = ""
	modulate.a = 0.0 if _dismissed else 1.0

	for obj_id in _discovered_ids:
		var lbl := _ensure_row_label(obj_id)
		lbl.visible = not bool(_hud_dismissed_map.get(obj_id, false))
		lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)

	_bind_signs()
	refresh()
