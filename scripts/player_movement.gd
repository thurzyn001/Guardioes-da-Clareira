class_name PlayerMovement
extends RefCounted
## Handles player vertical jump physics, rock climbing/perching, edge teetering, and sprint bonk detection.

const MASK_GROUND_WITH_ROCKS: int = 53
const MASK_PASS_ROCKS: int = 21
const ROCK_TOP_HEIGHT: float = 6.5
const ROCK_PASS_HEIGHT: float = 4.5
const ROCK_MOUNT_RADIUS: float = 12.2
const ROCK_DISMOUNT_RADIUS: float = 13.4
const ROCK_EDGE_TEETER_DIST: float = 5.5

var z_height: float = 0.0
var z_velocity: float = 0.0
var ground_z: float = 0.0
var perched_rock: Harvestable = null
var land_dust_timer: float = 0.0
var bonk_cooldown: float = 0.0


func tick_timers(delta: float) -> void:
	if land_dust_timer > 0.0:
		land_dust_timer = maxf(0.0, land_dust_timer - delta)
	if bonk_cooldown > 0.0:
		bonk_cooldown = maxf(0.0, bonk_cooldown - delta)


func is_airborne() -> bool:
	return z_height > ground_z + 0.4


func is_grounded_tight() -> bool:
	return z_height <= ground_z + 0.1


func get_collision_mask() -> int:
	var can_pass_rocks := z_height >= ROCK_PASS_HEIGHT or perched_rock != null
	return MASK_PASS_ROCKS if can_pass_rocks else MASK_GROUND_WITH_ROCKS


func start_jump(jump_vel: float) -> void:
	z_velocity = jump_vel
	z_height = ground_z + 0.05
	land_dust_timer = 0.08


func find_rock_under_player(player: Node2D) -> Harvestable:
	var tree := player.get_tree()
	if tree == null:
		return null
	var feet_pos := player.global_position + Vector2(0.0, 1.0)
	var limit := ROCK_DISMOUNT_RADIUS if perched_rock != null else ROCK_MOUNT_RADIUS
	var best: Harvestable = null
	var best_d2 := limit * limit
	for node in tree.get_nodes_in_group("rocks"):
		var rock := node as Harvestable
		if not rock or not is_instance_valid(rock) or rock._is_breaking:
			continue
		var d2 := feet_pos.distance_squared_to(rock.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = rock
	return best


func update_jump_physics(player: CharacterBody2D, delta: float, gravity: float) -> bool:
	var under_rock := find_rock_under_player(player)
	if under_rock != null and (perched_rock == under_rock or z_height >= ROCK_PASS_HEIGHT):
		ground_z = ROCK_TOP_HEIGHT
		perched_rock = under_rock
	else:
		ground_z = 0.0
		perched_rock = null

	var just_landed := false
	if z_height > ground_z or z_velocity > 0.0:
		z_velocity -= gravity * delta
		z_height += z_velocity * delta
		if z_height <= ground_z:
			z_height = ground_z
			z_velocity = 0.0
			land_dust_timer = 0.16
			just_landed = true

	# Prevent soft-lock inside a rock collider if the player lands on a lower boundary
	if perched_rock == null and z_height < ROCK_PASS_HEIGHT:
		_push_out_of_rock_overlap(player)

	player.z_index = 2 if (perched_rock != null or (z_height >= ROCK_PASS_HEIGHT and under_rock != null)) else 0
	return just_landed


func _push_out_of_rock_overlap(player: Node2D) -> void:
	var tree := player.get_tree()
	if tree == null:
		return
	var feet_pos := player.global_position + Vector2(0.0, 1.0)
	for node in tree.get_nodes_in_group("rocks"):
		var rock := node as Harvestable
		if not rock or not is_instance_valid(rock) or rock._is_breaking:
			continue
		var diff := feet_pos - rock.global_position
		var dist := diff.length()
		if dist < 12.1:
			var push_dir := diff / dist if dist > 0.001 else Vector2.DOWN
			player.global_position = rock.global_position + push_dir * 12.2 - Vector2(0.0, 1.0)
			feet_pos = player.global_position + Vector2(0.0, 1.0)


func is_on_rock_edge(player: Node2D) -> bool:
	if perched_rock == null or not is_instance_valid(perched_rock) or perched_rock._is_breaking:
		return false
	var edge_vec := (player.global_position + Vector2(0.0, 1.0)) - perched_rock.global_position
	return edge_vec.length() >= ROCK_EDGE_TEETER_DIST


func get_rock_edge_teeter_vector(player: Node2D, blocked: bool) -> Vector2:
	if perched_rock == null or blocked or is_airborne():
		return Vector2.ZERO
	if not is_instance_valid(perched_rock) or perched_rock._is_breaking:
		return Vector2.ZERO
	var edge_vec := (player.global_position + Vector2(0.0, 1.0)) - perched_rock.global_position
	if edge_vec.length() >= ROCK_EDGE_TEETER_DIST:
		return edge_vec
	return Vector2.ZERO


func check_sprint_bonk(player: CharacterBody2D, pre_slide_vel: Vector2, input_dir: Vector2, min_speed: float) -> Dictionary:
	if pre_slide_vel.length() < min_speed:
		return {}
	for i in range(player.get_slide_collision_count()):
		var col := player.get_slide_collision(i)
		var collider := col.get_collider()
		# Bonk against solid world obstacles hit head-on while sprinting, never against ocean water!
		if collider is Node2D and collider != player:
			if (collider as Node).is_in_group("water_barrier"):
				continue
			var normal := col.get_normal()
			if input_dir.normalized().dot(-normal) > 0.55:
				return {"normal": normal, "collider": collider}
	return {}


func check_water_edge_contact(player: CharacterBody2D, input_dir: Vector2) -> Vector2:
	if input_dir == Vector2.ZERO:
		return Vector2.ZERO
	var norm_in := input_dir.normalized()
	for i in range(player.get_slide_collision_count()):
		var col := player.get_slide_collision(i)
		var collider := col.get_collider()
		if collider is Node and (collider as Node).is_in_group("water_barrier"):
			var normal := col.get_normal()
			if norm_in.dot(-normal) > 0.35:
				return normal
	return Vector2.ZERO
