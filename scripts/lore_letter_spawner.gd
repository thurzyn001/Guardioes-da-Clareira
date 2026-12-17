class_name LoreLetterSpawner
extends Node
## Spawns lore letters ("cartas deixadas") across randomized multi-surface anchors
## (ground, stone wall, trees, rocks, and any extensible future locations or resources).

const LetterCatalog := preload("res://scripts/lore_letter_catalog.gd")
const LoreSignScript := preload("res://scripts/lore_sign.gd")
const StarterBackpackScript := preload("res://scripts/starter_backpack.gd")
const WorldLayoutScript := preload("res://scripts/world_layout.gd")

const NORTH_WALL_Y := WorldLayoutScript.NORTH_WALL_Y

@export var fixed_seed: int = 0
@export var min_letter_spacing: float = 95.0

var _rng := RandomNumberGenerator.new()
var _custom_anchors: Array[Dictionary] = []


func register_custom_anchor(anchor: Dictionary) -> void:
	if not anchor.is_empty():
		_custom_anchors.append(anchor)


func spawn_letters(container: Node2D) -> Array[Node2D]:
	if container == null:
		return []

	if fixed_seed != 0:
		_rng.seed = fixed_seed
	else:
		_rng.randomize()

	var buckets := _collect_anchor_buckets(container)
	var zones := _collect_anchor_zones(container)
	for kind in buckets.keys():
		_shuffle_array(buckets[kind])

	var letters := LetterCatalog.LETTERS.duplicate(true)
	_shuffle_array(letters)
	# Place spatially constrained letters (e.g. exit/gate letters) first so they always
	# get first choice among local ground, wall, tree, rock, or future prop anchors.
	var constrained: Array = []
	var unconstrained: Array = []
	for letter in letters:
		if float(letter.get("anchor_max_distance", 0.0)) > 0.0 or not (letter.get("allowed_kinds", []) as Array).is_empty():
			constrained.append(letter)
		else:
			unconstrained.append(letter)
	var ordered_letters: Array = []
	ordered_letters.append_array(constrained)
	ordered_letters.append_array(unconstrained)

	var spawned: Array[Node2D] = []
	var used_positions: Array[Vector2] = []
	var used_kinds: Array[String] = []

	for letter in ordered_letters:
		var allowed: Array = letter.get("allowed_kinds", [])
		var chosen := _pick_anchor_for_letter(buckets, zones, letter, allowed, used_positions, used_kinds)
		if chosen.is_empty():
			continue
		var letter_node := LoreSignScript.new()
		letter_node.setup(
			String(letter["id"]),
			String(letter["title"]) + ":",
			String(letter["poem"])
		)
		container.add_child(letter_node)
		letter_node.attach_to_anchor(chosen, _rng)
		spawned.append(letter_node)

		if bool(letter.get("spawns_starter_backpack", false)):
			_spawn_starter_backpack_for_letter(container, letter_node, chosen)

		var pos: Vector2 = chosen.get("world_pos", letter_node.global_position)
		used_positions.append(pos)
		var kind := String(chosen.get("kind", "ground"))
		if not used_kinds.has(kind):
			used_kinds.append(kind)

	return spawned


func _spawn_starter_backpack_for_letter(container: Node2D, letter_node: Node2D, anchor: Dictionary) -> Node2D:
	var kind := String(anchor.get("kind", "ground"))
	var base_pos: Vector2 = anchor.get("world_pos", letter_node.global_position)
	var offsets: Array[Vector2] = []
	match kind:
		"wall":
			offsets = [Vector2(14.0, 10.0), Vector2(-14.0, 10.0), Vector2(0.0, 12.0)]
		"tree":
			offsets = [Vector2(14.0, 5.0), Vector2(-14.0, 5.0), Vector2(0.0, 12.0)]
		"rock":
			offsets = [Vector2(14.0, 4.0), Vector2(-14.0, 4.0), Vector2(0.0, 11.0)]
		_:
			offsets = [Vector2(13.0, 2.0), Vector2(-13.0, 2.0), Vector2(0.0, 11.0)]

	var chosen_pos := Vector2(
		clampf(base_pos.x + offsets[0].x, -WorldLayoutScript.BACKPACK_CLAMP_X, WorldLayoutScript.BACKPACK_CLAMP_X),
		clampf(base_pos.y + offsets[0].y, WorldLayoutScript.BACKPACK_CLAMP_MIN_Y, WorldLayoutScript.BACKPACK_CLAMP_MAX_Y)
	)
	for off in offsets:
		var cand := Vector2(
			clampf(base_pos.x + off.x, -WorldLayoutScript.BACKPACK_CLAMP_X, WorldLayoutScript.BACKPACK_CLAMP_X),
			clampf(base_pos.y + off.y, WorldLayoutScript.BACKPACK_CLAMP_MIN_Y, WorldLayoutScript.BACKPACK_CLAMP_MAX_Y)
		)
		var clear := true
		for child in container.get_children():
			if child is Harvestable and is_instance_valid(child):
				if (child as Node2D).global_position.distance_to(cand) < 13.0:
					clear = false
					break
		if clear:
			chosen_pos = cand
			break

	var backpack := StarterBackpackScript.new()
	backpack.setup("watcher_backpack", ["stone_sword", "stone_pickaxe", "stone_axe"], letter_node)
	container.add_child(backpack)
	if backpack.is_inside_tree():
		backpack.global_position = chosen_pos
	else:
		backpack.position = chosen_pos
	return backpack


func _collect_anchor_zones(container: Node2D) -> Dictionary:
	var zones: Dictionary = {}
	var tree := container.get_tree() if container.is_inside_tree() else get_tree()
	if tree == null:
		return zones
	for provider in tree.get_nodes_in_group("lore_anchor_providers"):
		if is_instance_valid(provider) and provider.has_method("get_lore_anchor_zones"):
			var provided: Variant = provider.call("get_lore_anchor_zones")
			if provided is Dictionary:
				for k in provided.keys():
					zones[String(k)] = provided[k]
	return zones


func _collect_anchor_buckets(container: Node2D) -> Dictionary:
	var buckets: Dictionary = {}
	var tree := container.get_tree() if container.is_inside_tree() else get_tree()
	if tree:
		for provider in tree.get_nodes_in_group("lore_anchor_providers"):
			if is_instance_valid(provider) and provider.has_method("get_lore_anchor_spots"):
				var spots: Variant = provider.call("get_lore_anchor_spots")
				if spots is Array:
					for spot in spots:
						if spot is Dictionary and not spot.is_empty():
							_add_bucket_item(buckets, spot)

		for host in tree.get_nodes_in_group("lore_anchor_hosts"):
			if is_instance_valid(host) and host.has_method("get_lore_anchor_descriptor"):
				var desc: Variant = host.call("get_lore_anchor_descriptor")
				if desc is Dictionary and not desc.is_empty():
					var pos: Vector2 = desc.get("world_pos", Vector2.INF)
					if absf(pos.x) <= WorldLayoutScript.LETTER_HOST_MAX_X and pos.y >= WorldLayoutScript.LETTER_HOST_MIN_Y and pos.y <= WorldLayoutScript.LETTER_HOST_MAX_Y:
						_add_bucket_item(buckets, desc)

	for custom in _custom_anchors:
		_add_bucket_item(buckets, custom)

	var ground_spots := _sample_ground_anchors(container)
	for g in ground_spots:
		_add_bucket_item(buckets, g)

	return buckets


func _add_bucket_item(buckets: Dictionary, anchor: Dictionary) -> void:
	var kind := String(anchor.get("kind", "ground"))
	if not buckets.has(kind):
		buckets[kind] = []
	buckets[kind].append(anchor)


func _sample_ground_anchors(container: Node2D) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var tree := container.get_tree() if container.is_inside_tree() else get_tree()
	var player_pos := Vector2(8.0, 8.0)
	if tree:
		var player := tree.get_first_node_in_group("player") as Node2D
		if player and is_instance_valid(player):
			player_pos = player.global_position

	# Include a few atmospheric trail & gate-vicinity spots near the northern entrance
	# plus wide meadow samples so gate-bound letters always have local ground options too.
	var candidates: Array[Vector2] = [
		Vector2(_rng.randf_range(-28.0, -12.0), _rng.randf_range(-370.0, -330.0)),
		Vector2(_rng.randf_range(12.0, 28.0), _rng.randf_range(-370.0, -330.0)),
		Vector2(_rng.randf_range(-135.0, -48.0), _rng.randf_range(-428.0, -325.0)),
		Vector2(_rng.randf_range(48.0, 135.0), _rng.randf_range(-428.0, -325.0)),
	]
	for _i in range(48):
		candidates.append(Vector2(_rng.randf_range(-390.0, 390.0), _rng.randf_range(-200.0, 320.0)))

	for pos in candidates:
		if results.size() >= 24:
			break
		if pos.distance_to(player_pos) < 54.0:
			continue
		var clear := true
		for child in container.get_children():
			if child is Harvestable and is_instance_valid(child):
				if (child as Node2D).global_position.distance_to(pos) < 22.0:
					clear = false
					break
		if not clear:
			continue
		for existing in results:
			if (existing["world_pos"] as Vector2).distance_to(pos) < 42.0:
				clear = false
				break
		if clear:
			results.append({
				"kind": "ground",
				"world_pos": pos,
				"visual_offset": Vector2(0.0, -3.0),
				"z_offset": 0,
			})
	return results


func _resolve_letter_zone_constraint(letter: Dictionary, zones: Dictionary) -> Dictionary:
	var max_dist := float(letter.get("anchor_max_distance", 0.0))
	if max_dist <= 0.0:
		return {}
	var zone_name := String(letter.get("anchor_zone", ""))
	if not zone_name.is_empty() and zones.has(zone_name) and zones[zone_name] is Vector2:
		return {"center": zones[zone_name], "max_dist": max_dist}
	if letter.has("anchor_center") and letter["anchor_center"] is Vector2:
		return {"center": letter["anchor_center"], "max_dist": max_dist}
	return {}


func _pick_anchor_for_letter(
	buckets: Dictionary,
	zones: Dictionary,
	letter: Dictionary,
	allowed_kinds: Array,
	used_positions: Array[Vector2],
	used_kinds: Array[String]
) -> Dictionary:
	var candidate_kinds: Array[String] = []
	for k in buckets.keys():
		var kind := String(k)
		if (buckets[kind] as Array).is_empty():
			continue
		if not allowed_kinds.is_empty() and not allowed_kinds.has(kind):
			continue
		candidate_kinds.append(kind)

	if candidate_kinds.is_empty():
		return {}

	var unused: Array[String] = []
	var repeated: Array[String] = []
	for kind in candidate_kinds:
		if used_kinds.has(kind):
			repeated.append(kind)
		else:
			unused.append(kind)

	_shuffle_array(unused)
	_shuffle_array(repeated)
	var ordered_kinds: Array[String] = []
	ordered_kinds.append_array(unused)
	ordered_kinds.append_array(repeated)

	var zone_rule := _resolve_letter_zone_constraint(letter, zones)
	var has_zone := not zone_rule.is_empty()
	var zone_center: Vector2 = zone_rule.get("center", Vector2.ZERO)
	var zone_max_dist: float = float(zone_rule.get("max_dist", INF))
	var min_wall_dist: float = float(letter.get("min_wall_distance", 0.0))
	var min_allowed_y: float = NORTH_WALL_Y + min_wall_dist if min_wall_dist > 0.0 else -INF

	for min_dist in [min_letter_spacing, 45.0, 0.0]:
		for kind in ordered_kinds:
			if min_wall_dist > 0.0 and kind == "wall":
				continue
			var arr: Array = buckets[kind]
			for idx in range(arr.size()):
				var spot: Dictionary = arr[idx]
				var pos: Vector2 = spot.get("world_pos", Vector2.ZERO)
				if pos.y < min_allowed_y:
					continue
				if has_zone and pos.distance_to(zone_center) > zone_max_dist:
					continue
				if _is_spaced_from(pos, used_positions, min_dist):
					arr.remove_at(idx)
					return spot

	# Defensive fallback if a custom scene lacks anchors within zone_max_dist: pick closest valid spot
	if has_zone:
		var best_kind := ""
		var best_idx := -1
		var best_dist := INF
		for kind in ordered_kinds:
			if min_wall_dist > 0.0 and kind == "wall":
				continue
			var arr: Array = buckets[kind]
			for idx in range(arr.size()):
				var pos: Vector2 = (arr[idx] as Dictionary).get("world_pos", Vector2.ZERO)
				if pos.y < min_allowed_y:
					continue
				var d := pos.distance_to(zone_center)
				if d < best_dist:
					best_dist = d
					best_kind = kind
					best_idx = idx
		if best_idx >= 0:
			var arr: Array = buckets[best_kind]
			var chosen: Dictionary = arr[best_idx]
			arr.remove_at(best_idx)
			return chosen

	return {}


func _is_spaced_from(pos: Vector2, used_positions: Array[Vector2], min_dist: float) -> bool:
	if min_dist <= 0.0:
		return true
	for p in used_positions:
		if pos.distance_to(p) < min_dist:
			return false
	return true


func _shuffle_array(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
