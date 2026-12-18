extends Node
## Autoload managing host-authoritative co-op multiplayer (Host + up to 3 guests = 4 players)
## using Godot's ENetMultiplayerPeer, Base32 invite room codes, world snapshots, and conflict-free
## chest locks, pickup claims, harvestables, and shared lore discovery.

signal room_created(code: String)
signal room_joined(code: String)
signal room_closed(reason: String)
signal connection_failed(reason: String)
signal players_changed
signal player_joined(peer_id: int, info: Dictionary)
signal player_left(peer_id: int, info: Dictionary)
signal game_started
signal toast_message(text: String)

enum Role { OFFLINE, HOST, CLIENT }
enum SessionState { IDLE, CONNECTING, LOBBY, IN_GAME }

const MAX_PLAYERS := 4
const MAX_GUESTS := 3 # Host + up to 3 invited players
const DEFAULT_PORT := 24565
const PORT_SCAN_RANGE := 20
const CONNECT_TIMEOUT_SEC := 8.0
const MAX_NAME_LENGTH := 16
const SETTINGS_PATH := "user://multiplayer_settings.cfg"
const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"

const RoomCodeScript := preload("res://scripts/room_code.gd")
const RemotePlayerScript := preload("res://scripts/remote_player.gd")
const WorldLayoutScript := preload("res://scripts/world_layout.gd")
const PlacementGridScript := preload("res://scripts/placement_grid.gd")
const WorldChestScript := preload("res://scripts/world_chest.gd")
const LoreSignScript := preload("res://scripts/lore_sign.gd")
const StarterBackpackScript := preload("res://scripts/starter_backpack.gd")
const GrassTuftScript := preload("res://scripts/grass_tuft.gd")
const LetterCatalogScript := preload("res://scripts/lore_letter_catalog.gd")
const SlotOpsScript := preload("res://scripts/slot_ops.gd")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")

const PLAYER_COLORS: Array[Color] = [
	Color(1.0, 0.89, 0.48, 1.0), # Slot 0 (Host) — Warm Gold
	Color(0.56, 0.90, 0.98, 1.0), # Slot 1 — Sky Teal
	Color(1.0, 0.66, 0.72, 1.0), # Slot 2 — Coral Rose
	Color(0.66, 0.96, 0.64, 1.0), # Slot 3 — Mint Leaf
]

const SPAWN_OFFSETS: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(-24.0, 4.0),
	Vector2(24.0, 4.0),
	Vector2(0.0, 24.0),
]

var role: int = Role.OFFLINE
var state: int = SessionState.IDLE
var room_code: String = ""
var room_port: int = DEFAULT_PORT
var room_token: int = 0
var local_player_name: String = "Guardião"
var local_menu_open: bool = false
var last_disconnect_reason: String = ""

var players: Dictionary = {} # peer_id:int -> Dictionary

var _peer: ENetMultiplayerPeer = null
var _pending_join_token: int = 0
var _connect_timer: float = 0.0
var _world_scene: Node = null
var _world_ready: bool = false
var _net_id_counter: int = 0

var _net_entities: Dictionary = {} # net_id:String -> Node
var _remote_avatars: Dictionary = {} # peer_id:int -> RemotePlayer
var _chest_locks: Dictionary = {} # chest_net_id:String -> peer_id:int
var _collected_letters: Dictionary = {} # sign_id:String -> Dictionary
var _bottle_collected_entry: Dictionary = {}
var _starter_backpack_cleared: bool = false
var _pending_snapshot_peers: Array[int] = []
var _connected_signals: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_player_settings()
	_ensure_multiplayer_signals()


func _exit_tree() -> void:
	leave_room("", false)
	_disconnect_multiplayer_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_multiplayer_active():
			leave_room("", false)


func _ensure_multiplayer_signals() -> void:
	if _connected_signals or multiplayer == null:
		return
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_connected_signals = true


func _disconnect_multiplayer_signals() -> void:
	if not _connected_signals or multiplayer == null:
		return
	if multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.disconnect(_on_peer_connected)
	if multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)
	if multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	if multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.disconnect(_on_connection_failed)
	if multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.disconnect(_on_server_disconnected)
	_connected_signals = false


func _process(delta: float) -> void:
	if state == SessionState.CONNECTING and _connect_timer > 0.0:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			leave_room("", false)
			connection_failed.emit("Tempo esgotado ao conectar na sala.")


# ------------------------------------------------------------------------------
# Public queries & helpers
# ------------------------------------------------------------------------------

func is_multiplayer_active() -> bool:
	return role != Role.OFFLINE


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func is_in_game() -> bool:
	return is_multiplayer_active() and state == SessionState.IN_GAME


func is_local_menu_blocking() -> bool:
	var tree := get_tree()
	if tree != null and tree.paused:
		return true
	return local_menu_open


func get_local_peer_id() -> int:
	if not is_multiplayer_active() or multiplayer == null or multiplayer.multiplayer_peer == null:
		return 1
	return multiplayer.get_unique_id()


func _has_connected_peer(peer_id: int) -> bool:
	if multiplayer == null or multiplayer.multiplayer_peer == null:
		return false
	return peer_id in multiplayer.get_peers()


func get_room_code() -> String:
	return room_code


func get_player_count() -> int:
	return players.size()


func get_player_color(slot_index: int) -> Color:
	return PLAYER_COLORS[clampi(slot_index, 0, PLAYER_COLORS.size() - 1)]


func get_player_list() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pid in players.keys():
		result.append((players[pid] as Dictionary).duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("slot", 99)) < int(b.get("slot", 99))
	)
	return result


func get_player_name(peer_id: int) -> String:
	if players.has(peer_id):
		return String((players[peer_id] as Dictionary).get("name", "Jogador"))
	return "Jogador"


func sanitize_player_name(raw_name: String, fallback: String = "Guardião") -> String:
	var cleaned := raw_name.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	if cleaned.length() > MAX_NAME_LENGTH:
		cleaned = cleaned.substr(0, MAX_NAME_LENGTH).strip_edges()
	return cleaned if not cleaned.is_empty() else fallback


func set_local_player_name(raw_name: String) -> String:
	local_player_name = sanitize_player_name(raw_name, "Guardião")
	_save_player_settings()
	return local_player_name


func _load_player_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	local_player_name = sanitize_player_name(String(cfg.get_value("multiplayer", "player_name", "Guardião")), "Guardião")


func _save_player_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("multiplayer", "player_name", local_player_name)
	cfg.save(SETTINGS_PATH)


# ------------------------------------------------------------------------------
# Room Lifecycle: Host / Join / Start / Kick / Leave
# ------------------------------------------------------------------------------

func host_room(host_name: String = "", preferred_port: int = DEFAULT_PORT, ip_override: String = "") -> Dictionary:
	leave_room("", false)
	_ensure_multiplayer_signals()

	local_player_name = sanitize_player_name(host_name, "Host")
	_save_player_settings()

	var peer := ENetMultiplayerPeer.new()
	var bound_port := -1
	var err := ERR_CANT_CREATE
	for offset in range(PORT_SCAN_RANGE):
		var candidate_port := preferred_port + offset
		err = peer.create_server(candidate_port, MAX_GUESTS)
		if err == OK:
			bound_port = candidate_port
			break

	if bound_port < 0:
		var msg := "Não foi possível abrir a sala (porta indisponível)."
		connection_failed.emit(msg)
		return {"ok": false, "code": "", "error": msg}

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	room_token = rng.randi_range(1, 4095)
	room_port = bound_port
	var adv_ip := ip_override.strip_edges() if not ip_override.strip_edges().is_empty() else RoomCodeScript.pick_best_local_ipv4()
	room_code = RoomCodeScript.encode(adv_ip, room_port, room_token)
	if room_code.is_empty():
		room_code = RoomCodeScript.encode("127.0.0.1", room_port, room_token)

	_peer = peer
	multiplayer.multiplayer_peer = _peer
	role = Role.HOST
	state = SessionState.LOBBY
	last_disconnect_reason = ""
	local_menu_open = false
	_collected_letters.clear()
	_bottle_collected_entry.clear()
	_starter_backpack_cleared = false
	_chest_locks.clear()
	_pending_snapshot_peers.clear()

	players = {
		1: {
			"peer_id": 1,
			"name": local_player_name,
			"slot": 0,
			"is_host": true,
			"pos": Vector2(8.0, 8.0),
		}
	}

	room_created.emit(room_code)
	players_changed.emit()
	return {"ok": true, "code": room_code, "port": room_port, "token": room_token, "error": ""}


func join_room(raw_code: String, guest_name: String = "") -> Dictionary:
	var decoded := RoomCodeScript.decode(raw_code)
	if not bool(decoded.get("ok", false)):
		var err_msg := String(decoded.get("error", "Código de sala inválido."))
		connection_failed.emit(err_msg)
		return {"ok": false, "error": err_msg}

	leave_room("", false)
	_ensure_multiplayer_signals()

	local_player_name = sanitize_player_name(guest_name, "Guardião")
	_save_player_settings()

	var ip := String(decoded["ip"])
	var port := int(decoded["port"])
	_pending_join_token = int(decoded["token"])
	room_port = port
	room_token = _pending_join_token
	room_code = RoomCodeScript.encode(ip, port, _pending_join_token)

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		room_code = ""
		var msg := "Não foi possível iniciar conexão com a sala."
		connection_failed.emit(msg)
		return {"ok": false, "error": msg}

	_peer = peer
	multiplayer.multiplayer_peer = _peer
	role = Role.CLIENT
	state = SessionState.CONNECTING
	_connect_timer = CONNECT_TIMEOUT_SEC
	last_disconnect_reason = ""
	local_menu_open = false
	players.clear()
	return {"ok": true, "error": ""}


func start_hosted_game() -> bool:
	if role != Role.HOST:
		return false
	state = SessionState.IN_GAME
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_start_game.rpc()
	game_started.emit()
	return true


func kick_peer(peer_id: int) -> bool:
	if role != Role.HOST or peer_id <= 1 or not players.has(peer_id):
		return false
	if _has_connected_peer(peer_id):
		_rpc_join_rejected.rpc_id(peer_id, "Você foi removido da sala pelo host.")
	_remove_peer_internal(peer_id, "removido da sala")
	if _peer != null and _has_connected_peer(peer_id):
		call_deferred("_deferred_disconnect_peer", peer_id)
	return true


func _deferred_disconnect_peer(peer_id: int) -> void:
	if _peer != null and _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED and _has_connected_peer(peer_id):
		_peer.disconnect_peer(peer_id)


func leave_room(reason: String = "", emit_signal: bool = true) -> void:
	var was_active := is_multiplayer_active()
	if role == Role.HOST and _peer != null and multiplayer and multiplayer.multiplayer_peer != null and players.size() > 1:
		_rpc_host_closed_room.rpc("O host encerrou a sala.")

	_clear_remote_avatars()
	_net_entities.clear()
	_chest_locks.clear()
	_collected_letters.clear()
	_bottle_collected_entry.clear()
	_pending_snapshot_peers.clear()
	players.clear()

	if multiplayer and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if _peer != null:
		_peer.close()
		_peer = null

	role = Role.OFFLINE
	state = SessionState.IDLE
	room_code = ""
	room_token = 0
	_pending_join_token = 0
	_connect_timer = 0.0
	_world_scene = null
	_world_ready = false
	_starter_backpack_cleared = false
	local_menu_open = false
	last_disconnect_reason = reason

	if was_active and emit_signal:
		players_changed.emit()
		room_closed.emit(reason)


# ------------------------------------------------------------------------------
# ENet connection callbacks & handshake RPCs
# ------------------------------------------------------------------------------

func _on_peer_connected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	if players.size() >= MAX_PLAYERS:
		_rpc_join_rejected.rpc_id(peer_id, "Sala cheia (máximo 4 jogadores).")
		call_deferred("_deferred_disconnect_peer", peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if role != Role.HOST:
		return
	if players.has(peer_id):
		_remove_peer_internal(peer_id, "saiu da sala")


func _on_connected_to_server() -> void:
	if role != Role.CLIENT:
		return
	_rpc_client_hello.rpc_id(1, local_player_name, _pending_join_token)


func _on_connection_failed() -> void:
	if role != Role.CLIENT:
		return
	leave_room("", false)
	connection_failed.emit("Não foi possível conectar ao host. Verifique o código.")


func _on_server_disconnected() -> void:
	if role != Role.CLIENT:
		return
	var reason := last_disconnect_reason if not last_disconnect_reason.is_empty() else "Conexão com o host encerrada."
	leave_room(reason, true)
	var tree := get_tree()
	if tree and tree.current_scene and tree.current_scene.scene_file_path != MAIN_MENU_SCENE:
		Inventory.toggle_inventory(0)
		tree.paused = false
		tree.change_scene_to_file(MAIN_MENU_SCENE)


func _remove_peer_internal(peer_id: int, suffix: String) -> void:
	if not players.has(peer_id):
		return
	var info: Dictionary = (players[peer_id] as Dictionary).duplicate(true)
	players.erase(peer_id)
	_pending_snapshot_peers.erase(peer_id)

	# Release any chest locks held by disconnecting player to avoid permanent soft-lock
	var unlocked_chests: Array[String] = []
	for cid in _chest_locks.keys():
		if int(_chest_locks[cid]) == peer_id:
			unlocked_chests.append(String(cid))
	for cid in unlocked_chests:
		_chest_locks.erase(cid)
		_set_chest_lid_visual(cid, false)
		if multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_chest_lid_changed.rpc(cid, false)

	_despawn_remote_avatar(peer_id)
	if multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_peer_removed.rpc(peer_id)
		_rpc_players_updated.rpc(_serialize_players())

	player_left.emit(peer_id, info)
	players_changed.emit()
	toast_message.emit("%s %s." % [String(info.get("name", "Jogador")), suffix])


func _find_free_slot() -> int:
	var used: Dictionary = {}
	for pid in players.keys():
		used[int((players[pid] as Dictionary).get("slot", -1))] = true
	for s in range(1, MAX_PLAYERS):
		if not used.has(s):
			return s
	return -1


func _serialize_players() -> Array:
	var list: Array = []
	for pid in players.keys():
		var d: Dictionary = players[pid]
		var p: Vector2 = d.get("pos", Vector2(8.0, 8.0))
		list.append({
			"peer_id": int(d["peer_id"]),
			"name": String(d["name"]),
			"slot": int(d["slot"]),
			"is_host": bool(d["is_host"]),
			"pos": [p.x, p.y],
		})
	return list


func _deserialize_players(raw_list: Array) -> void:
	players.clear()
	for entry in raw_list:
		if not (entry is Dictionary):
			continue
		var d := entry as Dictionary
		var pid := int(d.get("peer_id", 0))
		if pid <= 0:
			continue
		var raw_pos: Variant = d.get("pos", [8.0, 8.0])
		var pos := Vector2(8.0, 8.0)
		if raw_pos is Array and (raw_pos as Array).size() >= 2:
			pos = Vector2(float(raw_pos[0]), float(raw_pos[1]))
		players[pid] = {
			"peer_id": pid,
			"name": String(d.get("name", "Jogador")),
			"slot": int(d.get("slot", 1)),
			"is_host": bool(d.get("is_host", pid == 1)),
			"pos": pos,
		}


@rpc("any_peer", "reliable")
func _rpc_client_hello(guest_name: String, provided_token: int) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	if provided_token != room_token:
		_rpc_join_rejected.rpc_id(sender, "Código de sala incorreto.")
		call_deferred("_deferred_disconnect_peer", sender)
		return
	if players.size() >= MAX_PLAYERS:
		_rpc_join_rejected.rpc_id(sender, "Sala cheia (máximo 4 jogadores).")
		call_deferred("_deferred_disconnect_peer", sender)
		return

	var slot := _find_free_slot()
	if slot < 0:
		_rpc_join_rejected.rpc_id(sender, "Sala cheia (máximo 4 jogadores).")
		call_deferred("_deferred_disconnect_peer", sender)
		return

	var clean_name := sanitize_player_name(guest_name, "Guardião %d" % (slot + 1))
	var host_pos := _get_local_player_pos()
	var spawn_pos := WorldLayoutScript.clamp_playable(host_pos + SPAWN_OFFSETS[slot])
	var info := {
		"peer_id": sender,
		"name": clean_name,
		"slot": slot,
		"is_host": false,
		"pos": spawn_pos,
	}
	players[sender] = info

	var serialized := _serialize_players()
	_rpc_join_accepted.rpc_id(sender, room_code, state, serialized)
	_rpc_players_updated.rpc(serialized)

	if state == SessionState.IN_GAME and _world_ready:
		_spawn_remote_avatar(sender, info)

	player_joined.emit(sender, info)
	players_changed.emit()
	toast_message.emit("%s entrou na sala." % clean_name)


@rpc("authority", "reliable")
func _rpc_join_accepted(code: String, host_state: int, serialized_players: Array) -> void:
	if role != Role.CLIENT:
		return
	_connect_timer = 0.0
	room_code = code
	_deserialize_players(serialized_players)
	room_joined.emit(room_code)
	players_changed.emit()
	if host_state == SessionState.IN_GAME:
		state = SessionState.IN_GAME
		game_started.emit()
	else:
		state = SessionState.LOBBY


@rpc("authority", "reliable")
func _rpc_join_rejected(reason: String) -> void:
	if role != Role.CLIENT:
		return
	var was_connecting := (state == SessionState.CONNECTING)
	last_disconnect_reason = reason
	leave_room(reason, not was_connecting)
	if was_connecting:
		connection_failed.emit(reason)
	else:
		var tree := get_tree()
		if tree and tree.current_scene and tree.current_scene.scene_file_path != MAIN_MENU_SCENE:
			Inventory.toggle_inventory(0)
			tree.paused = false
			tree.change_scene_to_file(MAIN_MENU_SCENE)


@rpc("authority", "reliable")
func _rpc_host_closed_room(reason: String) -> void:
	if role != Role.CLIENT:
		return
	last_disconnect_reason = reason


@rpc("authority", "reliable")
func _rpc_players_updated(serialized_players: Array) -> void:
	if role != Role.CLIENT:
		return
	var prev_ids := players.keys()
	_deserialize_players(serialized_players)
	if state == SessionState.IN_GAME and _world_ready:
		var my_id := get_local_peer_id()
		for pid in players.keys():
			if pid != my_id:
				_spawn_remote_avatar(pid, players[pid])
		for old_pid in prev_ids:
			if not players.has(old_pid):
				_despawn_remote_avatar(int(old_pid))
	players_changed.emit()


@rpc("authority", "reliable")
func _rpc_peer_removed(peer_id: int) -> void:
	if role != Role.CLIENT:
		return
	var pname := get_player_name(peer_id)
	players.erase(peer_id)
	_despawn_remote_avatar(peer_id)
	players_changed.emit()
	toast_message.emit("%s saiu da sala." % pname)


@rpc("authority", "reliable")
func _rpc_start_game() -> void:
	if role != Role.CLIENT:
		return
	state = SessionState.IN_GAME
	game_started.emit()


# ------------------------------------------------------------------------------
# World Scene Registration, Entity Registry & Full World Snapshot
# ------------------------------------------------------------------------------

func register_world_scene(scene_root: Node) -> void:
	_world_scene = scene_root
	_net_entities.clear()
	_clear_remote_avatars()
	_world_ready = false
	if not is_multiplayer_active():
		return

	state = SessionState.IN_GAME
	if role == Role.HOST:
		_index_host_world_entities()
		_world_ready = true
		for pid in players.keys():
			if pid != 1:
				_spawn_remote_avatar(int(pid), players[pid])
		for pending_pid in _pending_snapshot_peers:
			if players.has(pending_pid):
				_send_world_snapshot_to(pending_pid)
		_pending_snapshot_peers.clear()
	elif role == Role.CLIENT:
		Inventory.reset_to_default()
		_world_ready = true
		if multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_client_scene_ready.rpc_id(1)


func _get_world_objects() -> Node2D:
	if _world_scene == null or not is_instance_valid(_world_scene):
		return null
	return _world_scene.get_node_or_null("WorldObjects") as Node2D


func _get_beach_border() -> Node2D:
	var wo := _get_world_objects()
	if wo == null:
		return null
	return wo.get_node_or_null("SouthBeachBorder") as Node2D


func _get_local_player() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("player") as Node2D


func _get_local_player_pos() -> Vector2:
	var p := _get_local_player()
	return p.global_position if p and is_instance_valid(p) else Vector2(8.0, 8.0)


func allocate_net_id(prefix: String) -> String:
	_net_id_counter += 1
	return "%s_%d" % [prefix, _net_id_counter]


func register_net_entity(net_id: String, node: Node) -> void:
	if net_id.is_empty() or node == null:
		return
	if "net_id" in node:
		node.set("net_id", net_id)
	_net_entities[net_id] = node


func unregister_net_entity(net_id: String) -> void:
	if _net_entities.has(net_id):
		_net_entities.erase(net_id)
	if _chest_locks.has(net_id):
		_chest_locks.erase(net_id)


func get_net_entity(net_id: String) -> Node:
	var node: Variant = _net_entities.get(net_id, null)
	if node != null and is_instance_valid(node) and not (node as Node).is_queued_for_deletion():
		return node as Node
	return null


func _index_host_world_entities() -> void:
	_net_entities.clear()
	var wo := _get_world_objects()
	if wo:
		for child in wo.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if child.is_in_group("harvestables"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("h")
				register_net_entity(nid, child)
			elif child.is_in_group("grass_tufts") or child.get_script() == GrassTuftScript:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("g")
				register_net_entity(nid, child)
			elif child.is_in_group("lore_signs"):
				register_net_entity("l_" + String(child.get("sign_id")), child)
			elif child.is_in_group("starter_backpacks"):
				register_net_entity("bp_starter", child)
			elif child.is_in_group("world_chests"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("c")
				register_net_entity(nid, child)
			elif child.is_in_group("pickups"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("p")
				register_net_entity(nid, child)

	var beach := _get_beach_border()
	if beach:
		for child in beach.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if child.is_in_group("beach_palms") or child.is_in_group("beach_rocks"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bh")
				register_net_entity(nid, child)
			elif child.is_in_group("beach_grass"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bg")
				register_net_entity(nid, child)
			elif child.is_in_group("beach_shells"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bs")
				register_net_entity(nid, child)

	# Sync already collected letters from Host's loaded save into shared discovery cache
	for item in Inventory.get_important_items("letter"):
		var meta: Variant = item.get("meta", {})
		if meta is Dictionary and meta.has("sign_id"):
			_collected_letters[String(meta["sign_id"])] = item.duplicate(true)
	for bitem in Inventory.get_important_items("bottle_letter"):
		_bottle_collected_entry = bitem.duplicate(true)

	_starter_backpack_cleared = (get_net_entity("bp_starter") == null)


@rpc("any_peer", "reliable")
func _rpc_client_scene_ready() -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	if not _world_ready:
		if not _pending_snapshot_peers.has(sender):
			_pending_snapshot_peers.append(sender)
		return
	_spawn_remote_avatar(sender, players[sender])
	_send_world_snapshot_to(sender)


func _send_world_snapshot_to(peer_id: int) -> void:
	if not _has_connected_peer(peer_id):
		return
	var snap := build_world_snapshot(peer_id)
	_rpc_receive_world_snapshot.rpc_id(peer_id, snap)


func build_world_snapshot(for_peer_id: int = 0) -> Dictionary:
	var harvestables: Array = []
	var grass_tufts: Array = []
	var remaining_letters: Array = []
	var chests: Array = []
	var pickups: Array = []
	var starter_bp: Dictionary = {"present": false}
	var beach_palms: Array = []
	var beach_rocks: Array = []
	var beach_grass: Array = []
	var beach_shells: Array = []
	var bottle_state: Dictionary = {"collected": true, "pos": [0.0, 440.0]}

	var wo := _get_world_objects()
	if wo:
		for child in wo.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if child.is_in_group("harvestables") and child.get("_is_breaking") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("h")
					register_net_entity(nid, child)
				var pos: Vector2 = (child as Node2D).position
				harvestables.append({
					"net_id": nid,
					"kind": String(child.get("resource_kind")),
					"pos": [pos.x, pos.y],
					"hp": int(child.get("_hp")),
				})
			elif (child.is_in_group("grass_tufts") or child.get_script() == GrassTuftScript) and child.get("_is_cut") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("g")
					register_net_entity(nid, child)
				var gpos: Vector2 = (child as Node2D).position
				grass_tufts.append({"net_id": nid, "pos": [gpos.x, gpos.y]})
			elif child.is_in_group("lore_signs") and child.get("has_been_read") != true:
				var sid := String(child.get("sign_id"))
				var lpos: Vector2 = (child as Node2D).global_position
				var voff: Vector2 = child.get("_visual_offset") if child.get("_visual_offset") is Vector2 else Vector2(0.0, -3.0)
				remaining_letters.append({
					"id": sid,
					"header": String(child.get("header_text")),
					"text": String(child.get("lore_text")),
					"anchor_kind": String(child.get("anchor_kind")),
					"place_hint": String(child.get("place_hint")),
					"pos": [lpos.x, lpos.y],
					"visual_offset": [voff.x, voff.y],
					"rot": float(child.get("_letter_rot")),
					"z": int(child.get("_letter_z")),
				})
			elif child.is_in_group("starter_backpacks") and child.get("is_collected") != true:
				var bpos: Vector2 = (child as Node2D).global_position
				starter_bp = {
					"present": true,
					"id": String(child.get("backpack_id")),
					"pos": [bpos.x, bpos.y],
				}
			elif child.is_in_group("world_chests") and child.get("_is_breaking") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("c")
					register_net_entity(nid, child)
				var cd: Dictionary = child.call("export_save_state")
				cd["net_id"] = nid
				cd["lid_open"] = _chest_locks.has(nid)
				chests.append(cd)
			elif child.is_in_group("pickups"):
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("p")
					register_net_entity(nid, child)
				var ppos: Vector2 = (child as Node2D).global_position
				pickups.append({
					"net_id": nid,
					"item_id": String(child.get("item_id")),
					"amount": int(child.get("amount")),
					"pos": [ppos.x, ppos.y],
				})

	var beach := _get_beach_border()
	if beach:
		for child in beach.get_children():
			if not is_instance_valid(child) or child.is_queued_for_deletion():
				continue
			if child.is_in_group("beach_palms") and child.get("_is_breaking") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bh")
					register_net_entity(nid, child)
				var ppos: Vector2 = (child as Node2D).position
				beach_palms.append({
					"net_id": nid,
					"pos": [ppos.x, ppos.y],
					"hp": int(child.get("_hp")),
					"alt": bool(child.get_meta("palm_alt", false)),
				})
			elif child.is_in_group("beach_rocks") and child.get("_is_breaking") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bh")
					register_net_entity(nid, child)
				var rpos: Vector2 = (child as Node2D).position
				beach_rocks.append({
					"net_id": nid,
					"pos": [rpos.x, rpos.y],
					"hp": int(child.get("_hp")),
				})
			elif child.is_in_group("beach_grass") and child.get("_is_cut") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bg")
					register_net_entity(nid, child)
				var bgpos: Vector2 = (child as Node2D).position
				beach_grass.append({"net_id": nid, "pos": [bgpos.x, bgpos.y]})
			elif child.is_in_group("beach_shells") and child.get("is_collected") != true:
				var nid := String(child.get("net_id"))
				if nid.is_empty():
					nid = allocate_net_id("bs")
					register_net_entity(nid, child)
				var spos: Vector2 = (child as Node2D).position
				beach_shells.append({"net_id": nid, "pos": [spos.x, spos.y]})

		var bnode := beach.get("_bottle_node") as Node2D
		var bcol := bool(beach.get("_bottle_collected"))
		if bnode and is_instance_valid(bnode):
			bottle_state = {
				"collected": bcol,
				"pos": [bnode.position.x, bnode.position.y],
			}

	var host_pos := _get_local_player_pos()
	if players.has(1):
		(players[1] as Dictionary)["pos"] = host_pos

	var slot_idx := 1
	if players.has(for_peer_id):
		slot_idx = int((players[for_peer_id] as Dictionary).get("slot", 1))
	var guest_spawn := WorldLayoutScript.clamp_playable(host_pos + SPAWN_OFFSETS[clampi(slot_idx, 0, SPAWN_OFFSETS.size() - 1)])

	var shared_letters: Array = []
	for sid in _collected_letters.keys():
		shared_letters.append((_collected_letters[sid] as Dictionary).duplicate(true))

	return {
		"spawn_pos": [guest_spawn.x, guest_spawn.y],
		"harvestables": harvestables,
		"grass_tufts": grass_tufts,
		"remaining_letters": remaining_letters,
		"collected_letters": shared_letters,
		"starter_backpack": starter_bp,
		"grant_starter_kit": not bool(starter_bp.get("present", false)),
		"chests": chests,
		"pickups": pickups,
		"beach_palms": beach_palms,
		"beach_rocks": beach_rocks,
		"beach_grass": beach_grass,
		"beach_shells": beach_shells,
		"bottle": bottle_state,
		"bottle_entry": _bottle_collected_entry.duplicate(true),
		"players": _serialize_players(),
	}


@rpc("authority", "reliable")
func _rpc_receive_world_snapshot(snapshot: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	apply_world_snapshot(snapshot)


func apply_world_snapshot(snapshot: Dictionary) -> void:
	var wo := _get_world_objects()
	if wo == null:
		return

	# Remove any stale world nodes before populating authoritative Host snapshot
	var to_remove: Array[Node] = []
	for child in wo.get_children():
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
	for n in to_remove:
		wo.remove_child(n)
		n.queue_free()

	var beach := _get_beach_border()
	if beach:
		var b_remove: Array[Node] = []
		for child in beach.get_children():
			if not is_instance_valid(child):
				continue
			if (
				child.is_in_group("beach_palms")
				or child.is_in_group("beach_rocks")
				or child.is_in_group("beach_grass")
				or child.is_in_group("beach_shells")
			):
				b_remove.append(child)
		for bn in b_remove:
			beach.remove_child(bn)
			bn.queue_free()

	_net_entities.clear()

	# Spawn meadow harvestables
	var restored_harv: Array[Node2D] = []
	for entry in (snapshot.get("harvestables", []) as Array):
		var d := entry as Dictionary
		var p: Array = d["pos"]
		var node: Node2D = wo.call("spawn_network_resource", String(d["net_id"]), String(d["kind"]), Vector2(float(p[0]), float(p[1])), int(d["hp"]))
		if node:
			register_net_entity(String(d["net_id"]), node)
			restored_harv.append(node)

	# Spawn meadow grass
	for g_entry in (snapshot.get("grass_tufts", []) as Array):
		var gd := g_entry as Dictionary
		var gp: Array = gd["pos"]
		var gnode: Node = wo.call("spawn_network_grass", String(gd["net_id"]), Vector2(float(gp[0]), float(gp[1])))
		if gnode:
			register_net_entity(String(gd["net_id"]), gnode)

	# Spawn remaining letters
	var restored_letters: Dictionary = {}
	for l_entry in (snapshot.get("remaining_letters", []) as Array):
		var ld := l_entry as Dictionary
		var sid := String(ld["id"])
		var lp: Array = ld["pos"]
		var lpos := Vector2(float(lp[0]), float(lp[1]))
		var vo: Array = ld.get("visual_offset", [0.0, -3.0])
		var kind := String(ld.get("anchor_kind", "ground"))
		var host_node: Node2D = null
		if kind == "tree" or kind == "rock":
			for h in restored_harv:
				if is_instance_valid(h) and h.global_position.distance_to(lpos) <= 4.0:
					host_node = h
					break
		var letter_node: Node2D = LoreSignScript.new()
		letter_node.call("setup", sid, String(ld["header"]), String(ld["text"]), String(ld.get("place_hint", LetterCatalogScript.get_place_hint(kind))))
		wo.add_child(letter_node)
		letter_node.call("attach_to_anchor", {
			"kind": kind,
			"host": host_node,
			"world_pos": lpos,
			"visual_offset": Vector2(float(vo[0]), float(vo[1])),
			"z_offset": int(ld.get("z", 0)),
			"place_hint": String(ld.get("place_hint", "")),
		})
		letter_node.set("_letter_rot", float(ld.get("rot", 0.0)))
		var spr := letter_node.get("_sprite") as Sprite2D
		if spr:
			spr.rotation = float(ld.get("rot", 0.0))
		register_net_entity("l_" + sid, letter_node)
		restored_letters[sid] = letter_node

	# Unlock already-collected lore letters for joining guest
	for col_entry in (snapshot.get("collected_letters", []) as Array):
		if col_entry is Dictionary:
			Inventory.add_important_item(col_entry as Dictionary)

	# Starter backpack or auto-grant starter tools if Host already cleared it
	var bp_info: Dictionary = snapshot.get("starter_backpack", {})
	if bool(bp_info.get("present", false)):
		var bpp: Array = bp_info["pos"]
		var bp_node: Node2D = StarterBackpackScript.new()
		bp_node.call("setup", String(bp_info.get("id", "watcher_backpack")), ["stone_sword", "stone_pickaxe", "stone_axe"], restored_letters.get("west_watch", null))
		wo.add_child(bp_node)
		bp_node.global_position = Vector2(float(bpp[0]), float(bpp[1]))
		register_net_entity("bp_starter", bp_node)
	elif bool(snapshot.get("grant_starter_kit", false)):
		_grant_coop_starter_kit_if_needed()

	# Spawn placed chests
	for c_entry in (snapshot.get("chests", []) as Array):
		var cd := c_entry as Dictionary
		var cp: Array = cd["pos"]
		var chest: Node2D = WorldChestScript.new()
		wo.add_child(chest)
		chest.global_position = Vector2(float(cp[0]), float(cp[1]))
		register_net_entity(String(cd["net_id"]), chest)
		chest.call("import_save_state", cd)
		if bool(cd.get("lid_open", false)):
			chest.call("set_lid_open", true)

	# Spawn ground pickups
	for p_entry in (snapshot.get("pickups", []) as Array):
		var pd := p_entry as Dictionary
		var pp: Array = pd["pos"]
		_spawn_synced_pickup_local(String(pd["net_id"]), String(pd["item_id"]), int(pd["amount"]), Vector2(float(pp[0]), float(pp[1])), Vector2.ZERO, 0.15)

	# Spawn beach resources
	if beach:
		for palm_d in (snapshot.get("beach_palms", []) as Array):
			var d := palm_d as Dictionary
			var pp: Array = d["pos"]
			var node: Node2D = beach.call("spawn_network_palm", String(d["net_id"]), Vector2(float(pp[0]), float(pp[1])), bool(d.get("alt", false)), int(d.get("hp", -1)))
			if node:
				register_net_entity(String(d["net_id"]), node)
		for rock_d in (snapshot.get("beach_rocks", []) as Array):
			var d := rock_d as Dictionary
			var rp: Array = d["pos"]
			var node: Node2D = beach.call("spawn_network_beach_rock", String(d["net_id"]), Vector2(float(rp[0]), float(rp[1])), int(d.get("hp", -1)))
			if node:
				register_net_entity(String(d["net_id"]), node)
		for bg_d in (snapshot.get("beach_grass", []) as Array):
			var d := bg_d as Dictionary
			var gp: Array = d["pos"]
			var node: Node = beach.call("spawn_network_beach_grass", String(d["net_id"]), Vector2(float(gp[0]), float(gp[1])))
			if node:
				register_net_entity(String(d["net_id"]), node)
		for sh_d in (snapshot.get("beach_shells", []) as Array):
			var d := sh_d as Dictionary
			var sp: Array = d["pos"]
			var node: Node2D = beach.call("spawn_network_shell", String(d["net_id"]), Vector2(float(sp[0]), float(sp[1])))
			if node:
				register_net_entity(String(d["net_id"]), node)
		var bottle_info: Dictionary = snapshot.get("bottle", {})
		if beach.has_method("apply_network_bottle_state"):
			beach.call("apply_network_bottle_state", bottle_info)
		var bottle_entry: Dictionary = snapshot.get("bottle_entry", {})
		if not bottle_entry.is_empty():
			Inventory.add_important_item(bottle_entry)

	# Place local player safely beside Host
	var raw_spawn: Variant = snapshot.get("spawn_pos", null)
	var local_player := _get_local_player()
	if local_player and raw_spawn is Array and (raw_spawn as Array).size() >= 2:
		local_player.global_position = Vector2(float(raw_spawn[0]), float(raw_spawn[1]))
		local_player.reset_physics_interpolation()
		var cam := local_player.get("camera") as Camera2D
		if cam:
			cam.reset_smoothing()
			cam.reset_physics_interpolation()

	# Spawn remote avatars for Host & all other guests
	_deserialize_players(snapshot.get("players", []) as Array)
	var my_id := get_local_peer_id()
	for pid in players.keys():
		if int(pid) != my_id:
			_spawn_remote_avatar(int(pid), players[pid])
	players_changed.emit()


func _grant_coop_starter_kit_if_needed() -> void:
	if not Inventory.has_backpack_equipped():
		Inventory.equip_backpack("watcher_backpack")
	for tool_id in Inventory.STARTER_TOOLS:
		if Inventory.get_item_count(tool_id) == 0 and Inventory.get_equipment_item_id("off_hand") != tool_id:
			Inventory.add_item(tool_id, 1)


# ------------------------------------------------------------------------------
# Remote Player Avatars & Transform/Animation Sync (20 Hz)
# ------------------------------------------------------------------------------

func _spawn_remote_avatar(peer_id: int, info: Dictionary) -> void:
	if peer_id == get_local_peer_id():
		return
	var wo := _get_world_objects()
	if wo == null:
		return
	if _remote_avatars.has(peer_id) and is_instance_valid(_remote_avatars[peer_id]):
		return
	var avatar: RemotePlayer = RemotePlayerScript.new()
	var slot := int(info.get("slot", 1))
	var pos: Vector2 = info.get("pos", _get_local_player_pos())
	avatar.setup(peer_id, String(info.get("name", "Jogador")), slot, get_player_color(slot), pos)
	wo.add_child(avatar)
	_remote_avatars[peer_id] = avatar


func _despawn_remote_avatar(peer_id: int) -> void:
	if not _remote_avatars.has(peer_id):
		return
	var avatar: Variant = _remote_avatars[peer_id]
	_remote_avatars.erase(peer_id)
	if avatar != null and is_instance_valid(avatar):
		(avatar as Node).queue_free()


func _clear_remote_avatars() -> void:
	for pid in _remote_avatars.keys():
		var avatar: Variant = _remote_avatars[pid]
		if avatar != null and is_instance_valid(avatar):
			(avatar as Node).queue_free()
	_remote_avatars.clear()


func get_remote_avatar(peer_id: int) -> Node2D:
	var av: Variant = _remote_avatars.get(peer_id, null)
	return av as Node2D if av != null and is_instance_valid(av) else null


func send_local_player_state(state_dict: Dictionary) -> void:
	if not is_in_game() or multiplayer == null or multiplayer.multiplayer_peer == null:
		return
	var my_id := get_local_peer_id()
	if players.has(my_id) and state_dict.has("pos") and state_dict["pos"] is Vector2:
		(players[my_id] as Dictionary)["pos"] = state_dict["pos"]
	if players.size() <= 1:
		return
	_rpc_sync_player_state.rpc(my_id, state_dict)


func send_local_player_swing(aim_dir: Vector2, z_val: float, tool_id: String) -> void:
	if not is_in_game() or players.size() <= 1 or multiplayer == null or multiplayer.multiplayer_peer == null:
		return
	_rpc_player_swing.rpc(get_local_peer_id(), aim_dir, z_val, tool_id)


@rpc("any_peer", "unreliable_ordered")
func _rpc_sync_player_state(peer_id: int, state_dict: Dictionary) -> void:
	if not is_in_game():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return
	if peer_id == get_local_peer_id():
		return
	if players.has(peer_id) and state_dict.has("pos") and state_dict["pos"] is Vector2:
		(players[peer_id] as Dictionary)["pos"] = state_dict["pos"]
	if not _remote_avatars.has(peer_id) and players.has(peer_id):
		_spawn_remote_avatar(peer_id, players[peer_id])
	var avatar := get_remote_avatar(peer_id)
	if avatar and avatar.has_method("apply_network_state"):
		avatar.call("apply_network_state", state_dict)


@rpc("any_peer", "reliable")
func _rpc_player_swing(peer_id: int, aim_dir: Vector2, z_val: float, tool_id: String) -> void:
	if not is_in_game():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return
	var avatar := get_remote_avatar(peer_id)
	if avatar and avatar.has_method("play_remote_swing"):
		avatar.call("play_remote_swing", aim_dir, z_val, tool_id)


# ------------------------------------------------------------------------------
# Authoritative Harvestables, Grass, Shells & Pickups
# ------------------------------------------------------------------------------

func request_hit_entity(net_id: String, tool_id: String, hit_origin: Vector2) -> void:
	if not is_in_game() or net_id.is_empty():
		return
	if is_host():
		_apply_host_hit(net_id, tool_id, hit_origin)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_hit_entity.rpc_id(1, net_id, tool_id, hit_origin)


@rpc("any_peer", "reliable")
func _rpc_request_hit_entity(net_id: String, tool_id: String, hit_origin: Vector2) -> void:
	if role != Role.HOST:
		return
	_apply_host_hit(net_id, tool_id, hit_origin)


func _apply_host_hit(net_id: String, tool_id: String, hit_origin: Vector2) -> void:
	var target := get_net_entity(net_id)
	if target == null:
		return
	var tool_item := Inventory.get_item_data(tool_id) if not tool_id.is_empty() else null
	if target.has_method("take_hit"):
		target.call("take_hit", tool_item, hit_origin)


func notify_host_entity_hit(net_id: String, new_hp: int, hit_origin: Vector2, was_immune: bool, broke: bool) -> void:
	if role != Role.HOST or net_id.is_empty():
		return
	if broke:
		unregister_net_entity(net_id)
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_entity_hit_result.rpc(net_id, new_hp, hit_origin, was_immune, broke)


@rpc("authority", "reliable")
func _rpc_entity_hit_result(net_id: String, new_hp: int, hit_origin: Vector2, was_immune: bool, broke: bool) -> void:
	if role != Role.CLIENT:
		return
	var target := get_net_entity(net_id)
	if target == null:
		return
	if broke:
		unregister_net_entity(net_id)
		if target.has_method("apply_network_break"):
			target.call("apply_network_break")
	elif target.has_method("apply_network_hit"):
		target.call("apply_network_hit", new_hp, hit_origin, was_immune)


func request_cut_grass(net_id: String, hit_origin: Vector2) -> void:
	if not is_in_game() or net_id.is_empty():
		return
	if is_host():
		var target := get_net_entity(net_id)
		if target and target.has_method("cut_with_sword"):
			target.call("cut_with_sword", hit_origin)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_cut_grass.rpc_id(1, net_id, hit_origin)


@rpc("any_peer", "reliable")
func _rpc_request_cut_grass(net_id: String, hit_origin: Vector2) -> void:
	if role != Role.HOST:
		return
	var target := get_net_entity(net_id)
	if target and target.has_method("cut_with_sword"):
		target.call("cut_with_sword", hit_origin)


func notify_host_grass_cut(net_id: String) -> void:
	if role != Role.HOST or net_id.is_empty():
		return
	unregister_net_entity(net_id)
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_grass_cut.rpc(net_id)


@rpc("authority", "reliable")
func _rpc_grass_cut(net_id: String) -> void:
	if role != Role.CLIENT:
		return
	var target := get_net_entity(net_id)
	unregister_net_entity(net_id)
	if target and target.has_method("apply_network_cut"):
		target.call("apply_network_cut")


func request_collect_shell(net_id: String) -> void:
	if not is_in_game() or net_id.is_empty():
		return
	if is_host():
		_apply_host_collect_shell(net_id, 1)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_collect_shell.rpc_id(1, net_id)


@rpc("any_peer", "reliable")
func _rpc_request_collect_shell(net_id: String) -> void:
	if role != Role.HOST:
		return
	_apply_host_collect_shell(net_id, multiplayer.get_remote_sender_id())


func _apply_host_collect_shell(net_id: String, collector_peer: int) -> void:
	var shell := get_net_entity(net_id)
	if shell == null or shell.get("is_collected") == true:
		return
	unregister_net_entity(net_id)
	if collector_peer == 1:
		shell.call("collect")
	else:
		shell.call("apply_network_collect", true)
		if _has_connected_peer(collector_peer):
			_rpc_grant_pickup_items.rpc_id(collector_peer, "shell", 1)
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_shell_collected.rpc(net_id)


@rpc("authority", "reliable")
func _rpc_shell_collected(net_id: String) -> void:
	if role != Role.CLIENT:
		return
	var shell := get_net_entity(net_id)
	unregister_net_entity(net_id)
	if shell and shell.has_method("apply_network_collect"):
		shell.call("apply_network_collect", false)


# ------------------------------------------------------------------------------
# Host Respawn Broadcasts
# ------------------------------------------------------------------------------

func notify_host_spawned_harvestable(node: Node2D, kind: String, is_beach: bool = false, palm_alt: bool = false) -> String:
	var nid := allocate_net_id("bh" if is_beach else "h")
	if is_multiplayer_active():
		register_net_entity(nid, node)
		if role == Role.HOST and players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_spawn_harvestable.rpc(nid, kind, node.position, is_beach, palm_alt)
	return nid


@rpc("authority", "reliable")
func _rpc_spawn_harvestable(net_id: String, kind: String, pos: Vector2, is_beach: bool, palm_alt: bool) -> void:
	if role != Role.CLIENT:
		return
	var spawned: Node2D = null
	if is_beach:
		var beach := _get_beach_border()
		if beach:
			if kind == "tree":
				spawned = beach.call("spawn_network_palm", net_id, pos, palm_alt, -1)
			else:
				spawned = beach.call("spawn_network_beach_rock", net_id, pos, -1)
	else:
		var wo := _get_world_objects()
		if wo:
			spawned = wo.call("spawn_network_resource", net_id, kind, pos, -1)
	if spawned:
		register_net_entity(net_id, spawned)


func notify_host_spawned_grass(node: Node2D, is_beach: bool = false) -> String:
	var nid := allocate_net_id("bg" if is_beach else "g")
	if is_multiplayer_active():
		register_net_entity(nid, node)
		if role == Role.HOST and players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_spawn_grass.rpc(nid, node.position, is_beach)
	return nid


@rpc("authority", "reliable")
func _rpc_spawn_grass(net_id: String, pos: Vector2, is_beach: bool) -> void:
	if role != Role.CLIENT:
		return
	var spawned: Node = null
	if is_beach:
		var beach := _get_beach_border()
		if beach:
			spawned = beach.call("spawn_network_beach_grass", net_id, pos)
	else:
		var wo := _get_world_objects()
		if wo:
			spawned = wo.call("spawn_network_grass", net_id, pos)
	if spawned:
		register_net_entity(net_id, spawned)


func notify_host_spawned_shell(node: Node2D) -> String:
	var nid := allocate_net_id("bs")
	if is_multiplayer_active():
		register_net_entity(nid, node)
		if role == Role.HOST and players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_spawn_shell.rpc(nid, node.position)
	return nid


@rpc("authority", "reliable")
func _rpc_spawn_shell(net_id: String, pos: Vector2) -> void:
	if role != Role.CLIENT:
		return
	var beach := _get_beach_border()
	if beach:
		var spawned: Node2D = beach.call("spawn_network_shell", net_id, pos)
		if spawned:
			register_net_entity(net_id, spawned)


# ------------------------------------------------------------------------------
# Authoritative Pickups (Zero Duplication Guarantee!)
# ------------------------------------------------------------------------------

func spawn_authoritative_pickup(item_id: String, amount: int, world_pos: Vector2, launch_dir: Vector2, delay: float = 0.28) -> Node2D:
	if amount <= 0:
		return null
	var nid := allocate_net_id("p")
	var pickup := _spawn_synced_pickup_local(nid, item_id, amount, world_pos, launch_dir, delay)
	if role == Role.HOST and players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_spawn_pickup.rpc(nid, item_id, amount, world_pos, launch_dir, delay)
	return pickup


func _spawn_synced_pickup_local(net_id: String, item_id: String, amount: int, world_pos: Vector2, launch_dir: Vector2, delay: float) -> Node2D:
	var wo := _get_world_objects()
	if wo == null:
		return null
	var pickup: Node2D = PICKUP_SCENE.instantiate()
	pickup.global_position = world_pos
	pickup.call("setup", item_id, amount, launch_dir, delay)
	register_net_entity(net_id, pickup)
	wo.add_child(pickup)
	return pickup


@rpc("authority", "reliable")
func _rpc_spawn_pickup(net_id: String, item_id: String, amount: int, world_pos: Vector2, launch_dir: Vector2, delay: float) -> void:
	if role != Role.CLIENT:
		return
	if get_net_entity(net_id) != null:
		return
	_spawn_synced_pickup_local(net_id, item_id, amount, world_pos, launch_dir, delay)


func request_drop_item(item_id: String, amount: int, world_pos: Vector2, toss_dir: Vector2) -> void:
	if not is_in_game() or amount <= 0:
		return
	if is_host():
		spawn_authoritative_pickup(item_id, amount, world_pos, toss_dir, 1.15)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_drop_item.rpc_id(1, item_id, amount, world_pos, toss_dir)


@rpc("any_peer", "reliable")
func _rpc_request_drop_item(item_id: String, amount: int, world_pos: Vector2, toss_dir: Vector2) -> void:
	if role != Role.HOST or amount <= 0:
		return
	if Inventory.get_item_data(item_id) == null:
		return
	var clamped_pos := WorldLayoutScript.clamp_playable(world_pos)
	spawn_authoritative_pickup(item_id, clampi(amount, 1, 99), clamped_pos, toss_dir, 1.15)


func request_claim_pickup(net_id: String, max_space: int) -> void:
	if not is_in_game() or net_id.is_empty() or max_space <= 0:
		return
	if is_host():
		_apply_host_claim_pickup(net_id, 1, max_space)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_claim_pickup.rpc_id(1, net_id, max_space)


@rpc("any_peer", "reliable")
func _rpc_request_claim_pickup(net_id: String, max_space: int) -> void:
	if role != Role.HOST:
		return
	_apply_host_claim_pickup(net_id, multiplayer.get_remote_sender_id(), max_space)


func _apply_host_claim_pickup(net_id: String, peer_id: int, max_space: int) -> void:
	var pickup := get_net_entity(net_id)
	if pickup == null or max_space <= 0:
		return
	var current_amount := int(pickup.get("amount"))
	if current_amount <= 0:
		return
	var item_id := String(pickup.get("item_id"))
	var taken := mini(current_amount, max_space)
	if taken <= 0:
		return

	var leftover := current_amount - taken
	if leftover <= 0:
		unregister_net_entity(net_id)
		pickup.set("amount", 0)
		pickup.queue_free()
		if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_pickup_removed.rpc(net_id)
	else:
		pickup.set("amount", leftover)
		pickup.set("_claim_pending", false)
		if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_pickup_updated.rpc(net_id, leftover)

	if peer_id == 1:
		var rem := Inventory.add_item(item_id, taken)
		if rem < taken:
			AudioManager.play_sfx("pickup", 0.08, -2.0)
		if rem > 0:
			spawn_authoritative_pickup(item_id, rem, _get_local_player_pos(), Vector2(0.0, 1.0), 0.6)
	elif _has_connected_peer(peer_id):
		_rpc_grant_pickup_items.rpc_id(peer_id, item_id, taken)


@rpc("authority", "reliable")
func _rpc_grant_pickup_items(item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	var rem := Inventory.add_item(item_id, amount)
	if rem < amount:
		AudioManager.play_sfx("pickup", 0.08, -2.0)
	if rem > 0 and is_in_game():
		request_drop_item(item_id, rem, _get_local_player_pos(), Vector2(0.0, 1.0))


@rpc("authority", "reliable")
func _rpc_pickup_updated(net_id: String, new_amount: int) -> void:
	if role != Role.CLIENT:
		return
	var pickup := get_net_entity(net_id)
	if pickup:
		pickup.set("amount", new_amount)
		pickup.set("_claim_pending", false)


@rpc("authority", "reliable")
func _rpc_pickup_removed(net_id: String) -> void:
	if role != Role.CLIENT:
		return
	var pickup := get_net_entity(net_id)
	unregister_net_entity(net_id)
	if pickup:
		pickup.queue_free()


# ------------------------------------------------------------------------------
# Authoritative Chest Placement, Single-User Locking & Slot Sync
# ------------------------------------------------------------------------------

func request_place_chest(snapped_pos: Vector2, slot_index: int) -> void:
	if not is_in_game():
		return
	if is_host():
		_apply_host_place_chest(1, snapped_pos, slot_index)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_place_chest.rpc_id(1, snapped_pos, slot_index)


@rpc("any_peer", "reliable")
func _rpc_request_place_chest(snapped_pos: Vector2, slot_index: int) -> void:
	if role != Role.HOST:
		return
	_apply_host_place_chest(multiplayer.get_remote_sender_id(), snapped_pos, slot_index)


func _apply_host_place_chest(peer_id: int, desired_pos: Vector2, slot_index: int) -> void:
	var wo := _get_world_objects()
	var actor: Node2D = _get_local_player() if peer_id == 1 else get_remote_avatar(peer_id)
	if wo == null or actor == null:
		if peer_id != 1 and _has_connected_peer(peer_id):
			_rpc_place_chest_result.rpc_id(peer_id, false, slot_index)
		return

	var placed: WorldChest = WorldChestScript.try_place_at(wo, actor, desired_pos)
	if placed == null:
		if peer_id == 1:
			AudioManager.play_sfx("clink_immune", 0.08, -8.0)
		elif _has_connected_peer(peer_id):
			_rpc_place_chest_result.rpc_id(peer_id, false, slot_index)
		return

	var nid := allocate_net_id("c")
	register_net_entity(nid, placed)
	var state_data := placed.export_save_state()
	state_data["net_id"] = nid

	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_spawn_chest.rpc(nid, placed.global_position, state_data)

	if peer_id == 1:
		Inventory.remove_from_slot(slot_index, 1)
	elif _has_connected_peer(peer_id):
		_rpc_place_chest_result.rpc_id(peer_id, true, slot_index)


@rpc("authority", "reliable")
func _rpc_place_chest_result(ok: bool, slot_index: int) -> void:
	if role != Role.CLIENT:
		return
	if ok:
		Inventory.remove_from_slot(slot_index, 1)
	else:
		AudioManager.play_sfx("clink_immune", 0.08, -8.0)


@rpc("authority", "reliable")
func _rpc_spawn_chest(net_id: String, world_pos: Vector2, state_data: Dictionary) -> void:
	if role != Role.CLIENT:
		return
	if get_net_entity(net_id) != null:
		return
	var wo := _get_world_objects()
	if wo == null:
		return
	var chest: WorldChest = WorldChestScript.new()
	wo.add_child(chest)
	chest.global_position = world_pos
	register_net_entity(net_id, chest)
	chest.import_save_state(state_data)
	AudioManager.play_sfx("axe_wood", 0.10, -4.0)


func request_open_chest(net_id: String) -> void:
	if not is_in_game() or net_id.is_empty():
		return
	if is_host():
		_apply_host_open_chest(net_id, 1)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_open_chest.rpc_id(1, net_id)


@rpc("any_peer", "reliable")
func _rpc_request_open_chest(net_id: String) -> void:
	if role != Role.HOST:
		return
	_apply_host_open_chest(net_id, multiplayer.get_remote_sender_id())


func _apply_host_open_chest(net_id: String, peer_id: int) -> void:
	var chest := get_net_entity(net_id) as WorldChest
	if chest == null or chest.get("_is_breaking") == true:
		return
	var holder := int(_chest_locks.get(net_id, 0))
	if holder != 0 and holder != peer_id:
		var holder_name := get_player_name(holder)
		var msg := "Baú em uso por %s!" % holder_name
		if peer_id == 1:
			toast_message.emit(msg)
			AudioManager.play_sfx("clink_immune", 0.08, -6.0)
		elif _has_connected_peer(peer_id):
			_rpc_open_chest_denied.rpc_id(peer_id, msg)
		return

	_chest_locks[net_id] = peer_id
	_set_chest_lid_visual(net_id, true)
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_chest_lid_changed.rpc(net_id, true)

	var slots_data := SlotOpsScript.export_slots(chest.slots, WorldChestScript.CHEST_SLOTS)
	if peer_id == 1:
		_open_local_chest_modal(chest)
	elif _has_connected_peer(peer_id):
		_rpc_open_chest_granted.rpc_id(peer_id, net_id, slots_data)


@rpc("authority", "reliable")
func _rpc_open_chest_granted(net_id: String, slots_data: Array) -> void:
	if role != Role.CLIENT:
		return
	var chest := get_net_entity(net_id) as WorldChest
	if chest == null:
		return
	chest.apply_network_slots(slots_data)
	_open_local_chest_modal(chest)


@rpc("authority", "reliable")
func _rpc_open_chest_denied(msg: String) -> void:
	AudioManager.play_sfx("clink_immune", 0.08, -6.0)
	toast_message.emit(msg)


func _open_local_chest_modal(chest: WorldChest) -> void:
	var tree := get_tree()
	if tree == null:
		return
	var modal := tree.get_first_node_in_group("chest_modal")
	if modal and modal.has_method("open_for_chest"):
		modal.call("open_for_chest", chest)


func sync_chest_slots(net_id: String, slots_array: Array[Dictionary]) -> void:
	if not is_in_game() or net_id.is_empty():
		return
	var exported := SlotOpsScript.export_slots(slots_array, WorldChestScript.CHEST_SLOTS)
	if is_host():
		if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_chest_slots_updated.rpc(net_id, exported)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_sync_chest_slots.rpc_id(1, net_id, exported)


@rpc("any_peer", "reliable")
func _rpc_request_sync_chest_slots(net_id: String, slots_data: Array) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if int(_chest_locks.get(net_id, 0)) != sender:
		return
	var chest := get_net_entity(net_id) as WorldChest
	if chest == null:
		return
	chest.apply_network_slots(slots_data)
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		for pid in players.keys():
			var target_pid := int(pid)
			if target_pid != 1 and target_pid != sender and _has_connected_peer(target_pid):
				_rpc_chest_slots_updated.rpc_id(target_pid, net_id, slots_data)


@rpc("authority", "reliable")
func _rpc_chest_slots_updated(net_id: String, slots_data: Array) -> void:
	if role != Role.CLIENT:
		return
	var chest := get_net_entity(net_id) as WorldChest
	if chest:
		chest.apply_network_slots(slots_data)


func notify_chest_closed(net_id: String) -> void:
	if not is_in_game() or net_id.is_empty():
		return
	if is_host():
		if int(_chest_locks.get(net_id, 0)) == 1:
			_chest_locks.erase(net_id)
			_set_chest_lid_visual(net_id, false)
			if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
				_rpc_chest_lid_changed.rpc(net_id, false)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_notify_chest_closed.rpc_id(1, net_id)


@rpc("any_peer", "reliable")
func _rpc_notify_chest_closed(net_id: String) -> void:
	if role != Role.HOST:
		return
	var sender := multiplayer.get_remote_sender_id()
	if int(_chest_locks.get(net_id, 0)) == sender:
		_chest_locks.erase(net_id)
		_set_chest_lid_visual(net_id, false)
		if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
			_rpc_chest_lid_changed.rpc(net_id, false)


@rpc("authority", "reliable")
func _rpc_chest_lid_changed(net_id: String, open_state: bool) -> void:
	_set_chest_lid_visual(net_id, open_state)


func _set_chest_lid_visual(net_id: String, open_state: bool) -> void:
	var chest := get_net_entity(net_id) as WorldChest
	if chest:
		chest.set_lid_open(open_state)


func is_chest_locked(net_id: String) -> bool:
	return int(_chest_locks.get(net_id, 0)) != 0


func is_chest_locked_by_other(net_id: String) -> bool:
	var holder := int(_chest_locks.get(net_id, 0))
	return holder != 0 and holder != get_local_peer_id()


# ------------------------------------------------------------------------------
# Shared Lore Letters & Castaway Bottle Discovery
# ------------------------------------------------------------------------------

func notify_letter_collected(sign_id: String, title: String, body: String, subtitle: String, anchor_kind: String) -> void:
	if not is_in_game() or sign_id.is_empty():
		return
	var entry := {
		"id": "letter_" + sign_id,
		"item_id": "lore_letter",
		"category": "letter",
		"title": title.trim_suffix(":"),
		"subtitle": subtitle,
		"body": body,
		"icon_path": "res://assets/sprites/lore_letter.png",
		"readable": true,
		"meta": {"sign_id": sign_id, "anchor_kind": anchor_kind},
	}
	if is_host():
		_apply_host_letter_collected(sign_id, entry, 1)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_letter_collected.rpc_id(1, sign_id, entry)


@rpc("any_peer", "reliable")
func _rpc_request_letter_collected(sign_id: String, entry: Dictionary) -> void:
	if role != Role.HOST:
		return
	_apply_host_letter_collected(sign_id, entry, multiplayer.get_remote_sender_id())


func _apply_host_letter_collected(sign_id: String, entry: Dictionary, finder_peer: int) -> void:
	if _collected_letters.has(sign_id):
		return
	_collected_letters[sign_id] = entry.duplicate(true)
	var finder_name := get_player_name(finder_peer)
	if finder_peer != 1:
		Inventory.add_important_item(entry)
		_remove_world_letter_remote(sign_id)
		toast_message.emit("%s encontrou: %s" % [finder_name, String(entry.get("title", "Carta"))])
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_letter_collected_broadcast.rpc(sign_id, entry, finder_peer, finder_name)


@rpc("authority", "reliable")
func _rpc_letter_collected_broadcast(sign_id: String, entry: Dictionary, finder_peer: int, finder_name: String) -> void:
	if role != Role.CLIENT:
		return
	if finder_peer == get_local_peer_id():
		return
	Inventory.add_important_item(entry)
	_remove_world_letter_remote(sign_id)
	toast_message.emit("%s encontrou: %s" % [finder_name, String(entry.get("title", "Carta"))])


func _remove_world_letter_remote(sign_id: String) -> void:
	var nid := "l_" + sign_id
	var node := get_net_entity(nid)
	unregister_net_entity(nid)
	if node and node.has_method("apply_network_collected"):
		node.call("apply_network_collected")
	elif node:
		node.queue_free()


func notify_bottle_collected(entry: Dictionary) -> void:
	if not is_in_game() or entry.is_empty():
		return
	if is_host():
		_apply_host_bottle_collected(entry, 1)
	elif multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_request_bottle_collected.rpc_id(1, entry)


@rpc("any_peer", "reliable")
func _rpc_request_bottle_collected(entry: Dictionary) -> void:
	if role != Role.HOST:
		return
	_apply_host_bottle_collected(entry, multiplayer.get_remote_sender_id())


func _apply_host_bottle_collected(entry: Dictionary, finder_peer: int) -> void:
	if not _bottle_collected_entry.is_empty():
		return
	_bottle_collected_entry = entry.duplicate(true)
	var finder_name := get_player_name(finder_peer)
	if finder_peer != 1:
		Inventory.add_important_item(entry)
		var beach := _get_beach_border()
		if beach and beach.has_method("apply_network_bottle_state"):
			beach.call("apply_network_bottle_state", {"collected": true})
		toast_message.emit("%s encontrou a Carta na Garrafa!" % finder_name)
	if players.size() > 1 and multiplayer and multiplayer.multiplayer_peer != null:
		_rpc_bottle_collected_broadcast.rpc(entry, finder_peer, finder_name)


@rpc("authority", "reliable")
func _rpc_bottle_collected_broadcast(entry: Dictionary, finder_peer: int, finder_name: String) -> void:
	if role != Role.CLIENT:
		return
	if finder_peer == get_local_peer_id():
		return
	Inventory.add_important_item(entry)
	var beach := _get_beach_border()
	if beach and beach.has_method("apply_network_bottle_state"):
		beach.call("apply_network_bottle_state", {"collected": true})
	toast_message.emit("%s encontrou a Carta na Garrafa!" % finder_name)
