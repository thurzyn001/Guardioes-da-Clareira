extends Node2D
## Populates and gently respawns breakable trees, rocks, and grass tufts across clear valid positions.

const TREE_SCENE := preload("res://scenes/tree.tscn")
const ROCK_SCENE := preload("res://scenes/rock.tscn")
const GRASS_TUFT_SCENE := preload("res://scenes/grass_tuft.tscn")
const LetterSpawnerScript := preload("res://scripts/lore_letter_spawner.gd")
const WorldLayoutScript := preload("res://scripts/world_layout.gd")

@export var target_trees: int = 24
@export var target_rocks: int = 18
@export var target_grass_tufts: int = 18
@export var spawn_half_extent: float = 430.0
@export var min_spacing: float = 34.0
@export var grass_min_spacing: float = 56.0
@export var player_safe_radius: float = 48.0
@export var letter_seed: int = 0

var _rng := RandomNumberGenerator.new()
var letter_spawner: Node = null


func _ready() -> void:
	_rng.seed = 20261211
	letter_spawner = LetterSpawnerScript.new()
	letter_spawner.fixed_seed = letter_seed
	add_child(letter_spawner)
	if SaveManager and SaveManager.has_pending_world_load():
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	_spawn_initial_resources()
	letter_spawner.spawn_letters(self)


func spawn_network_resource(p_net_id: String, kind: String, pos: Vector2, saved_hp: int = -1) -> Harvestable:
	var scene := TREE_SCENE if kind == "tree" else ROCK_SCENE
	var node: Harvestable = scene.instantiate()
	node.net_id = p_net_id
	node.position = pos
	add_child(node)
	if saved_hp > 0:
		node.set_saved_hp(saved_hp)
	return node


func spawn_network_grass(p_net_id: String, pos: Vector2) -> Node:
	var tuft := GRASS_TUFT_SCENE.instantiate()
	tuft.set("net_id", p_net_id)
	tuft.position = pos
	add_child(tuft)
	return tuft


func spawn_saved_resource(kind: String, pos: Vector2, saved_hp: int = -1) -> Harvestable:
	var scene := TREE_SCENE if kind == "tree" else ROCK_SCENE
	var node: Harvestable = scene.instantiate()
	node.position = pos
	node.destroyed.connect(_on_resource_destroyed.bind(kind))
	add_child(node)
	if saved_hp > 0:
		node.set_saved_hp(saved_hp)
	return node


func spawn_saved_grass(pos: Vector2) -> Node:
	var tuft := GRASS_TUFT_SCENE.instantiate()
	tuft.position = pos
	if tuft.has_signal("cut"):
		tuft.cut.connect(_on_grass_cut)
	add_child(tuft)
	return tuft


func _spawn_initial_resources() -> void:
	for _i in range(target_trees):
		_try_spawn("tree")
	for _i in range(target_rocks):
		_try_spawn("rock")
	for _i in range(target_grass_tufts):
		_try_spawn_grass()


func _try_spawn_grass() -> void:
	for _attempt in range(25):
		var pos := Vector2(
			_rng.randf_range(-spawn_half_extent, spawn_half_extent),
			_rng.randf_range(WorldLayoutScript.MEADOW_SPAWN_MIN_Y, WorldLayoutScript.MEADOW_SPAWN_MAX_Y)
		)
		if _is_position_valid(pos, grass_min_spacing, player_safe_radius * 0.6, false):
			var tuft := GRASS_TUFT_SCENE.instantiate()
			tuft.position = pos
			if tuft.has_signal("cut"):
				tuft.cut.connect(_on_grass_cut)
			add_child(tuft)
			if MultiplayerManager and MultiplayerManager.is_host() and MultiplayerManager.is_in_game():
				MultiplayerManager.notify_host_spawned_grass(tuft, false)
			return


func _on_grass_cut(_node: Node) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	var timer := get_tree().create_timer(10.0, false)
	timer.timeout.connect(_try_spawn_grass)


func _try_spawn(kind: String) -> void:
	if not is_inside_tree():
		return
	var pos := _find_free_position()
	if pos == Vector2.INF:
		return

	var scene := TREE_SCENE if kind == "tree" else ROCK_SCENE
	var node: Harvestable = scene.instantiate()
	node.position = pos
	node.destroyed.connect(_on_resource_destroyed.bind(kind))
	add_child(node)
	if MultiplayerManager and MultiplayerManager.is_host() and MultiplayerManager.is_in_game():
		MultiplayerManager.notify_host_spawned_harvestable(node, kind, false)


func _on_resource_destroyed(_node: Harvestable, kind: String) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	var timer := get_tree().create_timer(8.0, false)
	timer.timeout.connect(_try_spawn.bind(kind))


func _find_free_position() -> Vector2:
	for _attempt in range(30):
		var candidate := Vector2(
			_rng.randf_range(-spawn_half_extent, spawn_half_extent),
			_rng.randf_range(WorldLayoutScript.MEADOW_SPAWN_MIN_Y, WorldLayoutScript.MEADOW_SPAWN_MAX_Y)
		)
		if _is_position_valid(candidate, min_spacing, player_safe_radius, true):
			return candidate
	return Vector2.INF


func _is_position_valid(candidate: Vector2, spacing: float, player_radius: float, check_physics: bool) -> bool:
	# Keep the northern stone gate trail and southern beach/pier completely free of meadow biome props
	if absf(candidate.x) < WorldLayoutScript.GATE_TRAIL_CLEAR_HALF_X and candidate.y < WorldLayoutScript.GATE_TRAIL_CLEAR_MAX_Y:
		return false
	if candidate.y > WorldLayoutScript.MEADOW_MAX_Y or (absf(candidate.x) < WorldLayoutScript.PIER_APPROACH_CLEAR_HALF_X and candidate.y > WorldLayoutScript.PIER_APPROACH_MIN_Y):
		return false

	var tree := get_tree()
	if tree:
		var all_players := tree.get_nodes_in_group("players")
		if all_players.is_empty():
			var player := tree.get_first_node_in_group("player") as Node2D
			var player_pos := player.global_position if player else Vector2(8.0, 8.0)
			if candidate.distance_to(player_pos) < player_radius:
				return false
		else:
			for pnode in all_players:
				if pnode is Node2D and is_instance_valid(pnode):
					if candidate.distance_to((pnode as Node2D).global_position) < player_radius:
						return false

		for sign_node in tree.get_nodes_in_group("lore_signs"):
			if sign_node is Node2D and is_instance_valid(sign_node):
				if (sign_node as Node2D).global_position.distance_to(candidate) < 38.0:
					return false

		for bp_node in tree.get_nodes_in_group("starter_backpacks"):
			if bp_node is Node2D and is_instance_valid(bp_node):
				if (bp_node as Node2D).global_position.distance_to(candidate) < 34.0:
					return false

		for chest_node in tree.get_nodes_in_group("world_chests"):
			if chest_node is Node2D and is_instance_valid(chest_node):
				if (chest_node as Node2D).global_position.distance_to(candidate) < 26.0:
					return false

		for palm_node in tree.get_nodes_in_group("beach_palms"):
			if palm_node is Node2D and is_instance_valid(palm_node):
				if (palm_node as Node2D).global_position.distance_to(candidate) < 32.0:
					return false

	for child in get_children():
		if not (child is Node2D) or not is_instance_valid(child):
			continue
		if not (child is Harvestable or child is GrassTuft or child.is_in_group("pickups")):
			continue
		if (child as Node2D).position.distance_to(candidate) < spacing:
			return false

	if check_physics and is_inside_tree() and get_world_2d() != null:
		var space := get_world_2d().direct_space_state
		if space:
			var query := PhysicsShapeQueryParameters2D.new()
			var shape := CircleShape2D.new()
			shape.radius = 12.0
			query.shape = shape
			query.transform = Transform2D(0.0, to_global(candidate))
			query.collide_with_bodies = true
			query.collision_mask = 1 | 2 | 4 | 16 | 32
			if not space.intersect_shape(query, 1).is_empty():
				return false

	return true
