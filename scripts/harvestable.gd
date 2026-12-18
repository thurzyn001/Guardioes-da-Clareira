class_name Harvestable
extends StaticBody2D
## Breakable world resource (tree, rock, etc.) that drops Pickup items when destroyed.

signal destroyed(node: Harvestable)

const PICKUP_SCENE := preload("res://scenes/pickup.tscn")

@export var resource_kind: String = "tree"
@export var max_hp: int = 4
@export var drop_item_id: String = "wood"
@export var drop_min: int = 2
@export var drop_max: int = 3
@export var hit_particle_color: Color = Color(0.6, 0.88, 0.45, 1.0)
@export var can_hold_lore_letter: bool = true
@export var lore_anchor_offset: Vector2 = Vector2.ZERO
@export var custom_leaf_texture: Texture2D = null

@onready var sprite: Sprite2D = $Sprite2D
@onready var hit_particles: CPUParticles2D = $HitParticles
@onready var hp_bar_bg: ColorRect = $HpBarBg
@onready var hp_bar_fill: ColorRect = $HpBarBg/HpBarFill

var net_id: String = ""
var _hp: int
var _base_sprite_pos: Vector2
var _hit_tween: Tween
var _is_breaking: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_hp = max_hp
	_base_sprite_pos = sprite.position
	hit_particles.color = hit_particle_color
	hp_bar_bg.visible = false
	add_to_group("harvestables")
	add_to_group("lore_anchor_hosts")
	if resource_kind == "tree":
		add_to_group("trees")
	elif resource_kind == "rock":
		add_to_group("rocks")


func get_lore_anchor_descriptor() -> Dictionary:
	if _is_breaking or not can_hold_lore_letter:
		return {}
	var offset := lore_anchor_offset
	if offset == Vector2.ZERO:
		if resource_kind == "tree":
			offset = Vector2(2.0, -8.0)
		elif resource_kind == "rock":
			offset = Vector2(1.5, -8.0)
		else:
			offset = Vector2(0.0, -8.0)
	return {
		"kind": resource_kind,
		"host": self,
		"world_pos": global_position,
		"visual_offset": offset,
		"z_offset": 1,
	}


func rustle_leaves(leaf_count: int = 3) -> void:
	if _is_breaking or not is_inside_tree():
		return
	AudioManager.play_sfx("leaf_rustle", 0.12, -6.0)
	var container := get_parent()
	if container:
		for i in range(leaf_count):
			var leaf := FallingLeaf.new()
			leaf.setup_drop(global_position + Vector2(randf_range(-9.0, 9.0), randf_range(-19.0, -10.0)), custom_leaf_texture)
			container.call_deferred("add_child", leaf)
	if not (_hit_tween and _hit_tween.is_running()):
		sprite.position = _base_sprite_pos + Vector2(1, 0)
		var tw := create_tween()
		tw.tween_property(sprite, "position", _base_sprite_pos + Vector2(-1, 0), 0.07)
		tw.tween_property(sprite, "position", _base_sprite_pos, 0.08)


func take_hit(tool_item: ItemData, hit_origin: Vector2) -> void:
	if _is_breaking:
		return

	var can_harvest := tool_item != null and tool_item.is_tool and tool_item.bonus_target == resource_kind
	if not can_harvest:
		AudioManager.play_sfx("clink_immune", 0.08, -4.0)
		_play_immune_clink(hit_origin)
		if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty():
			MultiplayerManager.notify_host_entity_hit(net_id, _hp, hit_origin, true, false)
		return

	var dmg := maxi(1, tool_item.bonus_damage)
	_hp = maxi(0, _hp - dmg)
	_update_hp_bar()
	_play_hit_feedback(hit_origin)

	if _hp <= 0:
		AudioManager.play_sfx("tree_break" if resource_kind == "tree" else "rock_break", 0.06, 0.0)
		if resource_kind == "tree":
			_spawn_hit_leaves(4)
		_break_resource()
		if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty():
			MultiplayerManager.notify_host_entity_hit(net_id, 0, hit_origin, false, true)
	else:
		AudioManager.play_sfx("axe_wood" if resource_kind == "tree" else "pick_stone", 0.08, -1.0)
		if resource_kind == "tree":
			_spawn_hit_leaves(2)
		if MultiplayerManager and MultiplayerManager.is_host() and not net_id.is_empty():
			MultiplayerManager.notify_host_entity_hit(net_id, _hp, hit_origin, false, false)


func apply_network_hit(new_hp: int, hit_origin: Vector2, was_immune: bool) -> void:
	if _is_breaking:
		return
	if was_immune:
		AudioManager.play_sfx("clink_immune", 0.08, -4.0)
		_play_immune_clink(hit_origin)
		return
	_hp = clampi(new_hp, 0, max_hp)
	_update_hp_bar()
	_play_hit_feedback(hit_origin)
	AudioManager.play_sfx("axe_wood" if resource_kind == "tree" else "pick_stone", 0.08, -1.0)
	if resource_kind == "tree":
		_spawn_hit_leaves(2)


func apply_network_break() -> void:
	if _is_breaking:
		return
	_is_breaking = true
	hp_bar_bg.visible = false
	$CollisionShape2D.set_deferred("disabled", true)
	AudioManager.play_sfx("tree_break" if resource_kind == "tree" else "rock_break", 0.06, 0.0)
	if resource_kind == "tree":
		_spawn_hit_leaves(4)
	destroyed.emit(self)
	var pop := create_tween().set_parallel(true)
	pop.tween_property(sprite, "scale", Vector2(1.2, 0.2), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	pop.tween_property(sprite, "modulate:a", 0.0, 0.16)
	pop.finished.connect(queue_free)


func _spawn_hit_leaves(count: int) -> void:
	var container := get_parent()
	if container == null or not is_inside_tree():
		return
	for _i in range(count):
		var leaf := FallingLeaf.new()
		leaf.setup_drop(position + Vector2(randf_range(-10.0, 10.0), randf_range(-28.0, -14.0)), custom_leaf_texture)
		container.call_deferred("add_child", leaf)


func _play_immune_clink(hit_origin: Vector2) -> void:
	var push_dir := (global_position - hit_origin).normalized()
	if push_dir == Vector2.ZERO:
		push_dir = Vector2.RIGHT
	if _hit_tween:
		_hit_tween.kill()
	sprite.position = _base_sprite_pos + push_dir * 1.2
	_hit_tween = create_tween()
	_hit_tween.tween_property(sprite, "position", _base_sprite_pos, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _update_hp_bar() -> void:
	hp_bar_bg.visible = _hp < max_hp and _hp > 0
	var ratio := float(_hp) / float(maxi(1, max_hp))
	hp_bar_fill.size.x = floorf(12.0 * ratio)


func set_saved_hp(saved_hp: int) -> void:
	_hp = clampi(saved_hp, 1, max_hp)
	if hp_bar_bg and hp_bar_fill:
		_update_hp_bar()


func _play_hit_feedback(hit_origin: Vector2) -> void:
	hit_particles.restart()
	hit_particles.emitting = true

	var push_dir := (global_position - hit_origin).normalized()
	if push_dir == Vector2.ZERO:
		push_dir = Vector2.RIGHT

	if _hit_tween:
		_hit_tween.kill()
	sprite.modulate = Color(1.6, 1.6, 1.6, 1.0)
	sprite.position = _base_sprite_pos + push_dir * 2.5
	sprite.scale = Vector2(1.12, 0.9)

	_hit_tween = create_tween().set_parallel(true)
	_hit_tween.tween_property(sprite, "modulate", Color.WHITE, 0.14)
	_hit_tween.tween_property(sprite, "position", _base_sprite_pos, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_hit_tween.tween_property(sprite, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _break_resource() -> void:
	_is_breaking = true
	hp_bar_bg.visible = false
	$CollisionShape2D.set_deferred("disabled", true)

	var drop_count := randi_range(drop_min, drop_max)
	var container := get_parent()
	var use_mp_host := MultiplayerManager != null and MultiplayerManager.is_host() and MultiplayerManager.is_in_game()
	for i in range(drop_count):
		var drop_pos := global_position + Vector2(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0))
		var angle := (TAU / float(drop_count)) * float(i) + randf_range(-0.4, 0.4)
		if use_mp_host:
			MultiplayerManager.spawn_authoritative_pickup(drop_item_id, 1, drop_pos, Vector2.from_angle(angle))
		elif container:
			var pickup := PICKUP_SCENE.instantiate()
			pickup.global_position = drop_pos
			pickup.setup(drop_item_id, 1, Vector2.from_angle(angle))
			container.call_deferred("add_child", pickup)

	if resource_kind == "tree" and container:
		var extra_drops: Array[String] = ["sap", "stick"]
		if randf() < 0.55:
			extra_drops.append("stick")
		for j in range(extra_drops.size()):
			var extra_pos := global_position + Vector2(randf_range(-5.0, 5.0), randf_range(-3.0, 3.0))
			var extra_angle := (TAU / float(extra_drops.size())) * float(j) + randf_range(-0.45, 0.45)
			if use_mp_host:
				MultiplayerManager.spawn_authoritative_pickup(extra_drops[j], 1, extra_pos, Vector2.from_angle(extra_angle))
			else:
				var extra_pickup := PICKUP_SCENE.instantiate()
				extra_pickup.global_position = extra_pos
				extra_pickup.setup(extra_drops[j], 1, Vector2.from_angle(extra_angle))
				container.call_deferred("add_child", extra_pickup)

	destroyed.emit(self)

	var pop := create_tween().set_parallel(true)
	pop.tween_property(sprite, "scale", Vector2(1.2, 0.2), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	pop.tween_property(sprite, "modulate:a", 0.0, 0.16)
	pop.finished.connect(queue_free)
