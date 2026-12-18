extends Node
## Autoload save manager handling named save slots with creation timestamp,
## rename, delete, continue/load, and full world/player/inventory/objective persistence.

signal saves_changed
signal game_saved(save_id: String)
signal game_loaded(save_id: String)

const SCHEMA_VERSION := 1
const MAX_NAME_LENGTH := 28

const LoreSignScript := preload("res://scripts/lore_sign.gd")
const StarterBackpackScript := preload("res://scripts/starter_backpack.gd")
const WorldChestScript := preload("res://scripts/world_chest.gd")
const GrassTuftScript := preload("res://scripts/grass_tuft.gd")
const LetterCatalog := preload("res://scripts/lore_letter_catalog.gd")

var saves_dir: String = "user://saves"
var active_save_id: String = ""

var _pending_load_id: String = ""
var _pending_load_data: Dictionary = {}
var _intro_completed_flag: bool = false
var _id_counter: int = 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if MultiplayerManager and MultiplayerManager.is_client():
			return
		if not active_save_id.is_empty() and _find_scene_nodes(null).get("player") != null:
			save_current_game()


func _ensure_saves_dir() -> bool:
	var global_dir := ProjectSettings.globalize_path(saves_dir)
	var err := DirAccess.make_dir_recursive_absolute(global_dir)
	if err != OK:
		push_error("SaveManager: failed to create saves dir '%s' (err=%d)" % [saves_dir, err])
		return false
	return true


func _get_save_path(save_id: String) -> String:
	return saves_dir.rstrip("/") + "/" + save_id + ".json"


func _format_datetime(dt: Dictionary) -> Dictionary:
	var year := int(dt.get("year", 2026))
	var month := int(dt.get("month", 1))
	var day := int(dt.get("day", 1))
	var hour := int(dt.get("hour", 0))
	var minute := int(dt.get("minute", 0))
	var second := int(dt.get("second", 0))
	return {
		"iso": "%04d-%02d-%02d %02d:%02d:%02d" % [year, month, day, hour, minute, second],
		"display": "%02d/%02d/%04d %02d:%02d" % [day, month, year, hour, minute],
	}


func sanitize_save_name(raw_name: String, allow_default: bool = true) -> String:
	var cleaned := raw_name.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	if cleaned.length() > MAX_NAME_LENGTH:
		cleaned = cleaned.substr(0, MAX_NAME_LENGTH).strip_edges()
	if cleaned.is_empty() and allow_default:
		return _generate_default_save_name()
	return cleaned


func _generate_default_save_name() -> String:
	var existing_names: Dictionary = {}
	for meta in list_saves():
		existing_names[String(meta.get("name", "")).to_lower()] = true
	var idx := 1
	while existing_names.has(("aventura %d" % idx)):
		idx += 1
	return "Aventura %d" % idx


func _generate_save_id() -> String:
	_id_counter += 1
	var now_unix := int(Time.get_unix_time_from_system())
	var candidate := "save_%d_%d" % [now_unix, _id_counter]
	while FileAccess.file_exists(_get_save_path(candidate)):
		_id_counter += 1
		candidate = "save_%d_%d" % [now_unix, _id_counter]
	return candidate


func _write_json(save_id: String, payload: Dictionary) -> bool:
	if not _ensure_saves_dir():
		return false
	var path := _get_save_path(save_id)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: failed to open '%s' for writing (err=%d)" % [path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func read_save_data(save_id: String) -> Dictionary:
	if save_id.strip_edges().is_empty():
		return {}
	var path := _get_save_path(save_id)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager: failed to read '%s'" % path)
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_warning("SaveManager: invalid JSON in '%s'" % path)
	return {}


func _extract_meta(data: Dictionary, fallback_id: String = "") -> Dictionary:
	var sid := String(data.get("id", fallback_id))
	var created_at := String(data.get("created_at", ""))
	var created_display := String(data.get("created_display", created_at))
	var updated_at := String(data.get("updated_at", created_at))
	var updated_display := String(data.get("updated_display", created_display))
	return {
		"id": sid,
		"name": String(data.get("name", "Aventura")),
		"created_at": created_at,
		"created_display": created_display,
		"created_unix": int(data.get("created_unix", 0)),
		"updated_at": updated_at,
		"updated_display": updated_display,
		"updated_unix": int(data.get("updated_unix", int(data.get("created_unix", 0)))),
		"has_world_state": bool(data.get("has_world_state", false)),
		"intro_completed": bool(data.get("intro_completed", false)),
	}


func list_saves() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var global_dir := ProjectSettings.globalize_path(saves_dir)
	var dir := DirAccess.open(global_dir)
	if dir == null:
		return result
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var save_id := file_name.trim_suffix(".json")
			var data := read_save_data(save_id)
			if not data.is_empty():
				result.append(_extract_meta(data, save_id))
		file_name = dir.get_next()
	dir.list_dir_end()

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ua := int(a.get("updated_unix", 0))
		var ub := int(b.get("updated_unix", 0))
		if ua != ub:
			return ua > ub
		var ca := int(a.get("created_unix", 0))
		var cb := int(b.get("created_unix", 0))
		if ca != cb:
			return ca > cb
		return String(a.get("id", "")) > String(b.get("id", ""))
	)
	return result


func has_any_saves() -> bool:
	return not list_saves().is_empty()


func get_latest_save() -> Dictionary:
	var saves := list_saves()
	return saves[0] if not saves.is_empty() else {}


func get_save_meta(save_id: String) -> Dictionary:
	var data := read_save_data(save_id)
	if data.is_empty():
		return {}
	return _extract_meta(data, save_id)


func create_new_save(raw_name: String = "") -> Dictionary:
	var save_name := sanitize_save_name(raw_name, true)
	var save_id := _generate_save_id()
	var dt := Time.get_datetime_dict_from_system()
	var fmt := _format_datetime(dt)
	var now_unix := int(Time.get_unix_time_from_system())

	var payload := {
		"schema_version": SCHEMA_VERSION,
		"id": save_id,
		"name": save_name,
		"created_at": String(fmt["iso"]),
		"created_display": String(fmt["display"]),
		"created_unix": now_unix,
		"updated_at": String(fmt["iso"]),
		"updated_display": String(fmt["display"]),
		"updated_unix": now_unix,
		"has_world_state": false,
		"intro_completed": false,
		"player": {},
		"inventory": {},
		"objectives": {},
		"world": {},
	}
	if not _write_json(save_id, payload):
		return {}

	active_save_id = save_id
	_pending_load_id = ""
	_pending_load_data = {}
	_intro_completed_flag = false
	saves_changed.emit()
	return _extract_meta(payload, save_id)


func rename_save(save_id: String, raw_new_name: String) -> bool:
	var clean_name := sanitize_save_name(raw_new_name, false)
	if clean_name.is_empty():
		return false
	var data := read_save_data(save_id)
	if data.is_empty():
		return false
	data["name"] = clean_name
	if not _write_json(save_id, data):
		return false
	if _pending_load_id == save_id and not _pending_load_data.is_empty():
		_pending_load_data["name"] = clean_name
	saves_changed.emit()
	return true


func delete_save(save_id: String) -> bool:
	if save_id.strip_edges().is_empty():
		return false
	var path := _get_save_path(save_id)
	if not FileAccess.file_exists(path):
		return false
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("SaveManager: failed to delete '%s' (err=%d)" % [path, err])
		return false
	if active_save_id == save_id:
		active_save_id = ""
		_intro_completed_flag = false
	if _pending_load_id == save_id:
		clear_pending_load()
	saves_changed.emit()
	return true


func prepare_load_save(save_id: String) -> bool:
	var data := read_save_data(save_id)
	if data.is_empty():
		return false
	active_save_id = save_id
	_pending_load_id = save_id
	_pending_load_data = data
	_intro_completed_flag = bool(data.get("intro_completed", false))
	return true


func clear_pending_load() -> void:
	_pending_load_id = ""
	_pending_load_data = {}


func has_pending_load() -> bool:
	return not _pending_load_data.is_empty()


func has_pending_world_load() -> bool:
	return not _pending_load_data.is_empty() and bool(_pending_load_data.get("has_world_state", false))


func should_skip_intro() -> bool:
	if not _pending_load_data.is_empty():
		return bool(_pending_load_data.get("intro_completed", false))
	return _intro_completed_flag and not active_save_id.is_empty()


func mark_intro_completed() -> void:
	_intro_completed_flag = true


func clear_active_session() -> void:
	active_save_id = ""
	_intro_completed_flag = false
	clear_pending_load()


func _find_scene_nodes(scene_root: Node = null) -> Dictionary:
	var root_node := scene_root
	if root_node == null and get_tree() != null:
		root_node = get_tree().current_scene

	var player: Node = null
	var world_objects: Node2D = null
	var objective_hud: Node = null
	var intro_seq: Node = null

	if root_node != null and is_instance_valid(root_node):
		world_objects = root_node.get_node_or_null("WorldObjects") as Node2D
		player = root_node.get_node_or_null("WorldObjects/Player")
		if player == null:
			player = root_node.get_node_or_null("Player")
		var inv_ui := root_node.get_node_or_null("InventoryUI")
		if inv_ui:
			objective_hud = inv_ui.get("_objective_hud") as Node
			intro_seq = inv_ui.get("_intro_sequence") as Node

	var tree := get_tree()
	if tree != null:
		if player == null:
			player = tree.get_first_node_in_group("player")
		if objective_hud == null:
			objective_hud = tree.get_first_node_in_group("objective_hud")
		if intro_seq == null:
			intro_seq = tree.get_first_node_in_group("intro_sequence")
		if world_objects == null and player != null and player.get_parent() != null:
			world_objects = player.get_parent().get_node_or_null("WorldObjects") as Node2D

	return {
		"root": root_node,
		"player": player,
		"world_objects": world_objects,
		"objective_hud": objective_hud,
		"intro_seq": intro_seq,
	}


func save_current_game(scene_root: Node = null) -> bool:
	if MultiplayerManager and MultiplayerManager.is_client():
		return false
	var nodes := _find_scene_nodes(scene_root)
	var player: Node = nodes["player"]
	if player == null or not is_instance_valid(player):
		return false

	if active_save_id.is_empty():
		var created := create_new_save("")
		if created.is_empty():
			return false

	var existing := read_save_data(active_save_id)
	var dt := Time.get_datetime_dict_from_system()
	var fmt := _format_datetime(dt)
	var now_unix := int(Time.get_unix_time_from_system())

	var save_name := String(existing.get("name", ""))
	if save_name.is_empty():
		save_name = _generate_default_save_name()
	var created_at := String(existing.get("created_at", String(fmt["iso"])))
	var created_display := String(existing.get("created_display", String(fmt["display"])))
	var created_unix := int(existing.get("created_unix", now_unix))

	var intro_done := _intro_completed_flag or bool(existing.get("intro_completed", false))
	var intro_seq: Node = nodes["intro_seq"]
	if intro_seq != null and is_instance_valid(intro_seq) and intro_seq.has_method("get_phase"):
		if int(intro_seq.call("get_phase")) == 3: # IntroSequence.Phase.DONE
			intro_done = true
	_intro_completed_flag = intro_done

	var player_state: Dictionary = {}
	if player.has_method("export_save_state"):
		player_state = player.call("export_save_state")

	var inv_state: Dictionary = Inventory.export_save_state()

	var obj_state: Dictionary = {}
	var objective_hud: Node = nodes["objective_hud"]
	if objective_hud != null and is_instance_valid(objective_hud) and objective_hud.has_method("export_save_state"):
		obj_state = objective_hud.call("export_save_state")

	var world_state := _export_world_state(nodes["world_objects"] as Node2D)

	var payload := {
		"schema_version": SCHEMA_VERSION,
		"id": active_save_id,
		"name": save_name,
		"created_at": created_at,
		"created_display": created_display,
		"created_unix": created_unix,
		"updated_at": String(fmt["iso"]),
		"updated_display": String(fmt["display"]),
		"updated_unix": now_unix,
		"has_world_state": true,
		"intro_completed": intro_done,
		"player": player_state,
		"inventory": inv_state,
		"objectives": obj_state,
		"world": world_state,
	}

	if not _write_json(active_save_id, payload):
		return false
	saves_changed.emit()
	game_saved.emit(active_save_id)
	return true


func _export_world_state(world_objects: Node2D) -> Dictionary:
	var harvestables: Array = []
	var grass_tufts: Array = []
	var remaining_letters: Array = []
	var chests: Array = []
	var starter_backpack: Dictionary = {"collected": true}

	if world_objects == null or not is_instance_valid(world_objects):
		return {
			"harvestables": harvestables,
			"grass_tufts": grass_tufts,
			"remaining_letters": remaining_letters,
			"starter_backpack": starter_backpack,
			"chests": chests,
		}

	for child in world_objects.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		if child.is_in_group("harvestables"):
			if child.get("_is_breaking") == true:
				continue
			var pos: Vector2 = (child as Node2D).position
			harvestables.append({
				"kind": String(child.get("resource_kind")),
				"pos": [pos.x, pos.y],
				"hp": int(child.get("_hp")),
			})
		elif child.is_in_group("grass_tufts") or child.get_script() == GrassTuftScript:
			if child.get("_is_cut") == true:
				continue
			var gpos: Vector2 = (child as Node2D).position
			grass_tufts.append([gpos.x, gpos.y])
		elif child.is_in_group("lore_signs"):
			if child.get("has_been_read") == true:
				continue
			var lpos: Vector2 = (child as Node2D).global_position
			var voff: Vector2 = child.get("_visual_offset") if child.get("_visual_offset") is Vector2 else Vector2(0.0, -3.0)
			remaining_letters.append({
				"id": String(child.get("sign_id")),
				"header": String(child.get("header_text")),
				"text": String(child.get("lore_text")),
				"anchor_kind": String(child.get("anchor_kind")),
				"place_hint": String(child.get("place_hint")),
				"pos": [lpos.x, lpos.y],
				"visual_offset": [voff.x, voff.y],
				"rot": float(child.get("_letter_rot")),
				"z": int(child.get("_letter_z")),
			})
		elif child.is_in_group("starter_backpacks"):
			if child.get("is_collected") != true:
				var bpos: Vector2 = (child as Node2D).global_position
				var items_arr: Array = []
				var raw_items: Variant = child.get("item_ids")
				if raw_items is Array:
					for it in raw_items:
						items_arr.append(String(it))
				starter_backpack = {
					"collected": false,
					"id": String(child.get("backpack_id")),
					"items": items_arr,
					"pos": [bpos.x, bpos.y],
				}
		elif child.is_in_group("world_chests"):
			if child.get("_is_breaking") == true:
				continue
			if child.has_method("export_save_state"):
				chests.append(child.call("export_save_state"))

	return {
		"harvestables": harvestables,
		"grass_tufts": grass_tufts,
		"remaining_letters": remaining_letters,
		"starter_backpack": starter_backpack,
		"chests": chests,
	}


func apply_pending_load(scene_root: Node = null) -> bool:
	if _pending_load_data.is_empty():
		return false

	var data := _pending_load_data.duplicate(true)
	var save_id := _pending_load_id
	clear_pending_load()
	active_save_id = save_id
	_intro_completed_flag = bool(data.get("intro_completed", false))

	var nodes := _find_scene_nodes(scene_root)
	var player: Node = nodes["player"]
	var world_objects: Node2D = nodes["world_objects"] as Node2D
	var objective_hud: Node = nodes["objective_hud"]
	var intro_seq: Node = nodes["intro_seq"]

	var inv_data: Variant = data.get("inventory", {})
	if inv_data is Dictionary and not (inv_data as Dictionary).is_empty():
		Inventory.import_save_state(inv_data as Dictionary)

	if player != null and is_instance_valid(player) and player.has_method("import_save_state"):
		var player_data: Variant = data.get("player", {})
		if player_data is Dictionary and not (player_data as Dictionary).is_empty():
			player.call("import_save_state", player_data as Dictionary)

	if bool(data.get("has_world_state", false)) and world_objects != null and is_instance_valid(world_objects):
		var world_data: Variant = data.get("world", {})
		if world_data is Dictionary:
			_restore_world_state(world_objects, world_data as Dictionary)

	if objective_hud != null and is_instance_valid(objective_hud) and objective_hud.has_method("import_save_state"):
		var obj_data: Variant = data.get("objectives", {})
		if obj_data is Dictionary and not (obj_data as Dictionary).is_empty():
			objective_hud.call("import_save_state", obj_data as Dictionary)
		elif objective_hud.has_method("refresh"):
			objective_hud.call("refresh")

	if intro_seq != null and is_instance_valid(intro_seq) and _intro_completed_flag:
		if intro_seq.has_method("is_active") and bool(intro_seq.call("is_active")):
			intro_seq.call("skip")

	game_loaded.emit(save_id)
	return true


func _restore_world_state(world_objects: Node2D, world_data: Dictionary) -> void:
	# Clear any existing world entities before restoring saved state
	var to_remove: Array[Node] = []
	for child in world_objects.get_children():
		if not is_instance_valid(child):
			continue
		if (
			child.is_in_group("harvestables")
			or child.is_in_group("lore_signs")
			or child.is_in_group("starter_backpacks")
			or child.is_in_group("world_chests")
			or child.is_in_group("pickups")
			or child.get_script() == GrassTuftScript
		):
			to_remove.append(child)
	for node in to_remove:
		world_objects.remove_child(node)
		node.queue_free()

	var restored_harvestables: Array[Node2D] = []
	var raw_harv: Variant = world_data.get("harvestables", [])
	if raw_harv is Array and world_objects.has_method("spawn_saved_resource"):
		for item in raw_harv:
			if not (item is Dictionary):
				continue
			var d := item as Dictionary
			var raw_pos: Variant = d.get("pos", null)
			if not (raw_pos is Array) or (raw_pos as Array).size() < 2:
				continue
			var pos := Vector2(float(raw_pos[0]), float(raw_pos[1]))
			var kind := String(d.get("kind", "tree"))
			var hp := int(d.get("hp", -1))
			var spawned: Node2D = world_objects.call("spawn_saved_resource", kind, pos, hp)
			if spawned:
				restored_harvestables.append(spawned)

	var raw_grass: Variant = world_data.get("grass_tufts", [])
	if raw_grass is Array and world_objects.has_method("spawn_saved_grass"):
		for gp in raw_grass:
			if gp is Array and (gp as Array).size() >= 2:
				world_objects.call("spawn_saved_grass", Vector2(float(gp[0]), float(gp[1])))

	var restored_letters: Dictionary = {}
	var raw_letters: Variant = world_data.get("remaining_letters", [])
	if raw_letters is Array:
		for entry in raw_letters:
			if not (entry is Dictionary):
				continue
			var ld := entry as Dictionary
			var sid := String(ld.get("id", ""))
			if sid.is_empty():
				continue
			var raw_pos: Variant = ld.get("pos", null)
			if not (raw_pos is Array) or (raw_pos as Array).size() < 2:
				continue
			var lpos := Vector2(float(raw_pos[0]), float(raw_pos[1]))
			var raw_voff: Variant = ld.get("visual_offset", [0.0, -3.0])
			var voff := Vector2(0.0, -3.0)
			if raw_voff is Array and (raw_voff as Array).size() >= 2:
				voff = Vector2(float(raw_voff[0]), float(raw_voff[1]))
			var kind := String(ld.get("anchor_kind", "ground"))
			var host_node: Node2D = null
			if kind == "tree" or kind == "rock":
				for h in restored_harvestables:
					if is_instance_valid(h) and h.global_position.distance_to(lpos) <= 4.0:
						host_node = h
						break
			var letter_node: Node2D = LoreSignScript.new()
			letter_node.call(
				"setup",
				sid,
				String(ld.get("header", "Carta:")),
				String(ld.get("text", "")),
				String(ld.get("place_hint", LetterCatalog.get_place_hint(kind)))
			)
			world_objects.add_child(letter_node)
			letter_node.call("attach_to_anchor", {
				"kind": kind,
				"host": host_node,
				"world_pos": lpos,
				"visual_offset": voff,
				"z_offset": int(ld.get("z", 0)),
				"place_hint": String(ld.get("place_hint", "")),
			})
			letter_node.set("_letter_rot", float(ld.get("rot", 0.0)))
			var spr := letter_node.get("_sprite") as Sprite2D
			if spr:
				spr.rotation = float(ld.get("rot", 0.0))
			restored_letters[sid] = letter_node

	var raw_bp: Variant = world_data.get("starter_backpack", {})
	if raw_bp is Dictionary and not bool((raw_bp as Dictionary).get("collected", true)):
		var bpd := raw_bp as Dictionary
		var raw_pos: Variant = bpd.get("pos", null)
		if raw_pos is Array and (raw_pos as Array).size() >= 2:
			var bp_node: Node2D = StarterBackpackScript.new()
			var companion: Node2D = restored_letters.get("west_watch", null) as Node2D
			var bp_items: Array = bpd.get("items", ["stone_sword", "stone_pickaxe", "stone_axe"])
			bp_node.call("setup", String(bpd.get("id", "watcher_backpack")), bp_items, companion)
			world_objects.add_child(bp_node)
			bp_node.global_position = Vector2(float(raw_pos[0]), float(raw_pos[1]))

	var raw_chests: Variant = world_data.get("chests", [])
	if raw_chests is Array:
		for c_entry in raw_chests:
			if not (c_entry is Dictionary):
				continue
			var cd := c_entry as Dictionary
			var raw_pos: Variant = cd.get("pos", null)
			if not (raw_pos is Array) or (raw_pos as Array).size() < 2:
				continue
			var chest: Node2D = WorldChestScript.new()
			world_objects.add_child(chest)
			chest.global_position = Vector2(float(raw_pos[0]), float(raw_pos[1]))
			if chest.has_method("import_save_state"):
				chest.call("import_save_state", cd)
