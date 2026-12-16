extends Node2D
## Orchestrates birds, off-screen wind gusts, falling leaves, and interactive meadow wildlife
## (worms, ladybugs, butterflies, tree-climbing raccoons, and nut-carrying squirrels).

const MAX_WORMS: int = 1
const MAX_LADYBUGS: int = 2
const MAX_BUTTERFLIES: int = 2
const MAX_RACCOONS: int = 1
const MAX_SQUIRRELS: int = 1

@export var objects_container_path: NodePath = ^"../WorldObjects"

var _objects_container: Node2D
var _bird_timer: float = 2.5
var _wind_timer: float = 3.5
var _leaf_timer: float = 2.5
var _worm_timer: float = 8.0
var _ladybug_timer: float = 6.0
var _butterfly_timer: float = 5.5
var _raccoon_timer: float = 14.0
var _squirrel_timer: float = 11.0


func _ready() -> void:
	_objects_container = get_node_or_null(objects_container_path) as Node2D
	_spawn_initial_wildlife.call_deferred()


func _process(delta: float) -> void:
	if _objects_container == null:
		return

	_bird_timer -= delta
	if _bird_timer <= 0.0:
		_spawn_bird()
		_bird_timer = randf_range(5.5, 11.0)

	_wind_timer -= delta
	if _wind_timer <= 0.0:
		_spawn_wind_gust()
		_wind_timer = randf_range(6.5, 12.0)

	_leaf_timer -= delta
	if _leaf_timer <= 0.0:
		_spawn_stray_leaf()
		_leaf_timer = randf_range(4.5, 8.5)

	_cull_distant_critters()

	_worm_timer -= delta
	if _worm_timer <= 0.0:
		_try_spawn_worm()
		_worm_timer = randf_range(11.0, 18.0)

	_ladybug_timer -= delta
	if _ladybug_timer <= 0.0:
		_try_spawn_ladybug()
		_ladybug_timer = randf_range(9.0, 15.0)

	_butterfly_timer -= delta
	if _butterfly_timer <= 0.0:
		_try_spawn_butterfly()
		_butterfly_timer = randf_range(8.0, 14.0)

	_raccoon_timer -= delta
	if _raccoon_timer <= 0.0:
		_try_spawn_raccoon()
		_raccoon_timer = randf_range(16.0, 26.0)

	_squirrel_timer -= delta
	if _squirrel_timer <= 0.0:
		_try_spawn_squirrel()
		_squirrel_timer = randf_range(13.0, 22.0)


func _get_trees() -> Array[Harvestable]:
	var list: Array[Harvestable] = []
	for node in get_tree().get_nodes_in_group("trees"):
		if node is Harvestable and is_instance_valid(node) and not node._is_breaking and not node.is_in_group("beach_palms"):
			list.append(node)
	return list


func _get_camera_half_size() -> Vector2:
	var cam := get_viewport().get_camera_2d()
	var view_size := get_viewport_rect().size
	var zoom := cam.zoom if cam else Vector2.ONE
	return Vector2(view_size.x / maxf(0.2, zoom.x), view_size.y / maxf(0.2, zoom.y)) * 0.5


func _get_focus_center() -> Vector2:
	var cam := get_viewport().get_camera_2d()
	if cam:
		return cam.get_screen_center_position()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	return player.global_position if player else Vector2.ZERO


func _spawn_bird() -> void:
	var trees := _get_trees()
	var center := _get_focus_center()
	var half := _get_camera_half_size()
	var max_dist := maxf(half.x, half.y) + 80.0
	var near_trees: Array[Harvestable] = []
	for t in trees:
		if t.global_position.distance_to(center) < max_dist:
			near_trees.append(t)

	var pool := near_trees if near_trees.size() >= 2 else trees
	var start_tree: Harvestable = null
	var end_tree: Harvestable = null
	if pool.size() >= 2:
		var idx_a := randi() % pool.size()
		var idx_b := (idx_a + randi_range(1, pool.size() - 1)) % pool.size()
		start_tree = pool[idx_a]
		end_tree = pool[idx_b]

	var edge_x := half.x + 50.0
	var fallback_a := center + Vector2(-edge_x, randf_range(-half.y * 0.7, half.y * 0.7))
	var fallback_b := center + Vector2(edge_x, randf_range(-half.y * 0.7, half.y * 0.7))
	if randf() < 0.5:
		var tmp := fallback_a
		fallback_a = fallback_b
		fallback_b = tmp

	var bird := Bird.new()
	bird.setup_flight(start_tree, end_tree, fallback_a, fallback_b)
	_objects_container.add_child(bird)


func _spawn_wind_gust() -> void:
	var center := _get_focus_center()
	var half := _get_camera_half_size()
	var margin := 58.0
	var go_right := randf() < 0.65
	var dir := Vector2(1.0 if go_right else -1.0, randf_range(-0.16, 0.16)).normalized()
	var start_x := center.x - (half.x + margin) * (1.0 if go_right else -1.0)
	var start_y := center.y + randf_range(-half.y * 0.85, half.y * 0.85)
	var travel_dist := (half.x + margin) * 2.0 + 40.0
	var is_swirl := randf() < 0.48
	var carry_leaves := is_swirl or (randf() < 0.65)

	var gust := WindGust.new()
	gust.setup(Vector2(start_x, start_y), dir, carry_leaves, _objects_container, travel_dist, is_swirl)
	_objects_container.add_child(gust)


func _spawn_stray_leaf() -> void:
	var trees := _get_trees()
	if trees.is_empty():
		return
	var center := _get_focus_center()
	var half := _get_camera_half_size()
	var candidates: Array[Harvestable] = []
	for t in trees:
		if absf(t.global_position.x - center.x) <= half.x and absf(t.global_position.y - center.y) <= half.y:
			candidates.append(t)
	if candidates.is_empty():
		return
	var chosen := candidates[randi() % candidates.size()]
	var leaf := FallingLeaf.new()
	leaf.setup_drop(chosen.global_position + Vector2(randf_range(-9.0, 9.0), randf_range(-18.0, -10.0)))
	_objects_container.add_child(leaf)
	AudioManager.play_sfx("leaf_rustle", 0.14, -13.0)


func _spawn_initial_wildlife() -> void:
	if _objects_container == null:
		return
	_try_spawn_ladybug()
	_try_spawn_butterfly()
	_try_spawn_squirrel()


func _count_critters() -> Dictionary:
	var counts := {"worm": 0, "ladybug": 0, "butterfly": 0, "raccoon": 0, "squirrel": 0}
	for node in get_tree().get_nodes_in_group("critters"):
		if not is_instance_valid(node):
			continue
		if node is CritterWorm:
			counts["worm"] += 1
		elif node is CritterLadybug:
			counts["ladybug"] += 1
		elif node is CritterButterfly:
			counts["butterfly"] += 1
		elif node is CritterRaccoon:
			counts["raccoon"] += 1
		elif node is CritterSquirrel:
			counts["squirrel"] += 1
	return counts


func _cull_distant_critters() -> void:
	var center := _get_focus_center()
	var half := _get_camera_half_size()
	var limit := maxf(half.x, half.y) + 240.0
	for node in get_tree().get_nodes_in_group("critters"):
		if node is Node2D and is_instance_valid(node) and not node.is_in_group("beach_fauna"):
			if (node as Node2D).global_position.distance_to(center) > limit:
				node.queue_free()


func _pick_spawn_near_landmarks(groups: Array[String], min_player_dist: float, offset_radius: float) -> Vector2:
	var center := _get_focus_center()
	var half := _get_camera_half_size()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var player_pos := player.global_position if player else center

	var landmarks: Array[Node2D] = []
	var max_dist := maxf(half.x, half.y) + 60.0
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or not is_instance_valid(n):
				continue
			if n is Harvestable and n._is_breaking:
				continue
			if n.is_in_group("beach_palms") or n.is_in_group("beach_rocks") or n.is_in_group("beach_grass"):
				continue
			var n2 := n as Node2D
			if n2.global_position.distance_to(center) <= max_dist and n2.global_position.distance_to(player_pos) >= min_player_dist * 0.7:
				landmarks.append(n2)

	for _attempt in range(10):
		var candidate := Vector2.INF
		if not landmarks.is_empty():
			var lm := landmarks[randi() % landmarks.size()]
			var ang := randf() * TAU
			candidate = lm.global_position + Vector2.from_angle(ang) * randf_range(10.0, offset_radius)
		else:
			candidate = center + Vector2(randf_range(-half.x, half.x), randf_range(-half.y, half.y))
		candidate.x = clampf(candidate.x, -440.0, 440.0)
		candidate.y = clampf(candidate.y, -440.0, 320.0)
		if candidate.distance_to(player_pos) >= min_player_dist:
			return candidate
	return Vector2.INF


func _is_clear_soil(pos: Vector2) -> bool:
	for g in ["trees", "rocks"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node2D and is_instance_valid(n) and (n as Node2D).global_position.distance_to(pos) < 18.0:
				return false
	return true


func _try_spawn_worm() -> void:
	if _count_critters()["worm"] >= MAX_WORMS:
		return
	var center := _get_focus_center()
	var half := _get_camera_half_size()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var player_pos := player.global_position if player else center
	for _attempt in range(12):
		var pos := center + Vector2(randf_range(-half.x * 0.9, half.x * 0.9), randf_range(-half.y * 0.9, half.y * 0.9))
		pos.x = clampf(pos.x, -430.0, 430.0)
		pos.y = clampf(pos.y, -430.0, 320.0)
		if pos.distance_to(player_pos) >= 65.0 and _is_clear_soil(pos):
			var worm := CritterWorm.new()
			worm.setup(pos)
			worm.add_to_group("critters")
			_objects_container.add_child(worm)
			return


func _try_spawn_ladybug() -> void:
	if _count_critters()["ladybug"] >= MAX_LADYBUGS:
		return
	var pos := _pick_spawn_near_landmarks(["grass_tufts", "rocks", "trees"], 70.0, 26.0)
	if pos == Vector2.INF:
		return
	var bug := CritterLadybug.new()
	bug.setup(pos)
	bug.add_to_group("critters")
	_objects_container.add_child(bug)


func _try_spawn_butterfly() -> void:
	if _count_critters()["butterfly"] >= MAX_BUTTERFLIES:
		return
	var pos := _pick_spawn_near_landmarks(["grass_tufts", "trees", "rocks"], 78.0, 32.0)
	if pos == Vector2.INF:
		return
	var bf := CritterButterfly.new()
	bf.setup(pos)
	bf.add_to_group("critters")
	_objects_container.add_child(bf)


func _try_spawn_raccoon() -> void:
	if _count_critters()["raccoon"] >= MAX_RACCOONS:
		return
	var pos := _pick_spawn_near_landmarks(["trees", "rocks", "grass_tufts"], 95.0, 34.0)
	if pos == Vector2.INF or not _is_clear_soil(pos):
		return
	var rac := CritterRaccoon.new()
	rac.setup(pos)
	rac.add_to_group("critters")
	_objects_container.add_child(rac)


func _try_spawn_squirrel() -> void:
	if _count_critters()["squirrel"] >= MAX_SQUIRRELS:
		return
	var pos := _pick_spawn_near_landmarks(["trees", "rocks", "grass_tufts"], 90.0, 32.0)
	if pos == Vector2.INF or not _is_clear_soil(pos):
		return
	var sq := CritterSquirrel.new()
	sq.setup(pos, randf() < 0.45)
	sq.add_to_group("critters")
	_objects_container.add_child(sq)
