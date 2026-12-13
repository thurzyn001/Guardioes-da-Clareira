class_name LoreLetterSpawner
extends Node
## Spawns lore letters ("cartas deixadas") across randomized multi-surface anchors
## (ground, stone wall, trees, rocks, and any extensible future locations or resources).

const LetterCatalog := preload("res://scripts/lore_letter_catalog.gd")
const LoreSignScript := preload("res://scripts/lore_sign.gd")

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
	for kind in buckets.keys():
		_shuffle_array(buckets[kind])

	var letters := LetterCatalog.LETTERS.duplicate(true)
	_shuffle_array(letters)

	var spawned: Array[Node2D] = []
	var used_positions: Array[Vector2] = []
	var used_kinds: Array[String] = []

	for letter in letters:
		var allowed: Array = letter.get("allowed_kinds", [])
		var chosen := _pick_anchor_for_letter(buckets, allowed, used_positions, used_kinds)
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

		var pos: Vector2 = chosen.get("world_pos", letter_node.global_position)
		used_positions.append(pos)
		var kind := String(chosen.get("kind", "ground"))
		if not used_kinds.has(kind):
			used_kinds.append(kind)

	return spawned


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
					if absf(pos.x) <= 435.0 and pos.y >= -445.0 and pos.y <= 435.0:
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

	# Include a few atmospheric trail spots near the northern gate plus wide meadow samples
	var candidates: Array[Vector2] = [
		Vector2(_rng.randf_range(-28.0, -12.0), _rng.randf_range(-370.0, -330.0)),
		Vector2(_rng.randf_range(12.0, 28.0), _rng.randf_range(-370.0, -330.0)),
	]
	for _i in range(48):
		candidates.append(Vector2(_rng.randf_range(-390.0, 390.0), _rng.randf_range(-380.0, 390.0)))

	for pos in candidates:
		if results.size() >= 16:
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


func _pick_anchor_for_letter(
	buckets: Dictionary,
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

	for min_dist in [min_letter_spacing, 45.0, 0.0]:
		for kind in ordered_kinds:
			var arr: Array = buckets[kind]
			for idx in range(arr.size()):
				var spot: Dictionary = arr[idx]
				var pos: Vector2 = spot.get("world_pos", Vector2.ZERO)
				if _is_spaced_from(pos, used_positions, min_dist):
					arr.remove_at(idx)
					return spot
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
