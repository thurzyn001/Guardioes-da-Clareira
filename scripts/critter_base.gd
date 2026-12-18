class_name CritterBase
extends Node2D
## Shared base class for interactive meadow critters that react to the player and hide in nearby environment objects.

const ALERT_DURATION: float = 0.42

var _is_fleeing: bool = false
var _is_hiding: bool = false
var _hide_target: Node2D = null
var _hide_kind: String = ""
var _life_timer: float = 0.0
var _max_lifetime: float = 28.0
var _alert_timer: float = 0.0
var _alert_offset_y: float = -12.0


func _init() -> void:
	# Critters move inside _process; disable physics interpolation so they glide natively at any monitor refresh rate.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


static func build_frames_from_sheet(sheet: Texture2D, defs: Array) -> SpriteFrames:
	# Each entry in defs: {"name": String, "row": int, "cols": Array, "fps": float, "loop": bool}
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for entry in defs:
		var anim_name: StringName = entry["name"]
		var row: int = entry["row"]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, entry["fps"])
		sf.set_animation_loop(anim_name, entry["loop"])
		for col in entry["cols"]:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(int(col) * 16, row * 16, 16, 16)
			sf.add_frame(anim_name, atlas)
	return sf


func _process(delta: float) -> void:
	_life_timer += delta
	if _alert_timer > 0.0:
		_alert_timer = maxf(0.0, _alert_timer - delta)
		queue_redraw()


func _play_fauna_sfx(sfx_id: String, pitch_jitter: float = 0.18, volume_db: float = -14.0) -> void:
	AudioManager.play_sfx(sfx_id, pitch_jitter, volume_db, &"Fauna")


func _get_player() -> Node2D:
	var tree := get_tree()
	if tree == null:
		return null
	var all_players := tree.get_nodes_in_group("players")
	if all_players.is_empty():
		return tree.get_first_node_in_group("player") as Node2D
	var closest: Node2D = null
	var best_d := INF
	for p in all_players:
		if p is Node2D and is_instance_valid(p):
			var d := global_position.distance_to((p as Node2D).global_position)
			if d < best_d:
				best_d = d
				closest = p as Node2D
	return closest


func _get_player_fear_distance(base_radius: float) -> float:
	var player := _get_player()
	if not player or not is_instance_valid(player):
		return INF
	var effective := base_radius
	if player.get("_is_running"):
		effective *= 1.35
	elif player.get("_is_crouching") or player.get("_is_sitting"):
		effective *= 0.52
	if player.get("_is_acting"):
		effective *= 1.25
	var d := global_position.distance_to(player.global_position)
	return d if d <= effective else INF


func _show_alert(offset_y: float = -12.0) -> void:
	_alert_offset_y = offset_y
	_alert_timer = ALERT_DURATION
	queue_redraw()


func _draw() -> void:
	if _alert_timer <= 0.0:
		return
	var a := clampf(_alert_timer / ALERT_DURATION, 0.0, 1.0)
	var bob := (1.0 - a) * -2.0
	var p := Vector2(0.0, _alert_offset_y + bob)
	# Cute crisp exclamation mark (!)
	draw_rect(Rect2(p.x - 1.0, p.y - 5.0, 2.0, 4.0), Color(0.27, 0.18, 0.24, a))
	draw_rect(Rect2(p.x - 0.5, p.y - 4.5, 1.0, 3.0), Color(1.0, 0.42, 0.38, a))
	draw_rect(Rect2(p.x - 1.0, p.y, 2.0, 2.0), Color(0.27, 0.18, 0.24, a))
	draw_rect(Rect2(p.x - 0.5, p.y + 0.5, 1.0, 1.0), Color(1.0, 0.42, 0.38, a))


func _find_nearest_hide_spot(prefer_kinds: Array[String], max_dist: float, from_pos: Vector2, away_from: Vector2 = Vector2.INF) -> Dictionary:
	var best_score: float = INF
	var best := {}
	var groups := {
		"tree": "trees",
		"rock": "rocks",
		"grass": "grass_tufts",
	}
	for kind in groups.keys():
		var group_name: String = groups[kind]
		var pref_bonus := 0.0
		var idx := prefer_kinds.find(kind)
		if idx == 0:
			pref_bonus = -22.0
		elif idx == 1:
			pref_bonus = -8.0

		for node in get_tree().get_nodes_in_group(group_name):
			if not (node is Node2D) or not is_instance_valid(node):
				continue
			if node is Harvestable and node._is_breaking:
				continue
			var pos := (node as Node2D).global_position
			var dist := from_pos.distance_to(pos)
			if dist > max_dist:
				continue
			var score := dist + pref_bonus
			if away_from != Vector2.INF and pos.distance_to(away_from) < from_pos.distance_to(away_from) * 0.75:
				score += 40.0
			if score < best_score:
				best_score = score
				best = {"node": node, "kind": kind, "pos": _hide_anchor_for(node as Node2D, kind)}
	return best


func _hide_anchor_for(node: Node2D, kind: String) -> Vector2:
	if kind == "tree":
		return node.global_position + Vector2(randf_range(-3.0, 3.0), 1.0)
	elif kind == "rock":
		return node.global_position + Vector2(randf_range(-3.0, 3.0), -2.0)
	return node.global_position + Vector2(randf_range(-3.0, 3.0), -1.0)


func _get_nearby_landmarks(center: Vector2, radius: float) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for g in ["trees", "rocks", "grass_tufts"]:
		var kind := "tree" if g == "trees" else ("rock" if g == "rocks" else "grass")
		for node in get_tree().get_nodes_in_group(g):
			if not (node is Node2D) or not is_instance_valid(node):
				continue
			if node is Harvestable and node._is_breaking:
				continue
			var n2 := node as Node2D
			if n2.global_position.distance_to(center) <= radius:
				results.append({"node": n2, "kind": kind, "pos": n2.global_position})
	return results


func _complete_hide_into(target: Node2D, kind: String) -> void:
	if _is_hiding:
		return
	_is_hiding = true
	if target and is_instance_valid(target):
		if kind == "tree" and target is Harvestable and not target._is_breaking:
			target.rustle_leaves(2)
		elif kind == "grass" and target is GrassTuft:
			target.gust_sway(target.global_position.x - global_position.x, false)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(0.25, 0.25), 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.16)
	tw.chain().tween_callback(queue_free)
