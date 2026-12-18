extends Area2D
## Collectible ground drop that pops out, clamps to playable bounds, and magnetically flies into the player.

const WorldLayoutScript := preload("res://scripts/world_layout.gd")

var net_id: String = ""
var item_id: String = "wood"
var amount: int = 1
var pickup_delay: float = 0.28

@onready var sprite: Sprite2D = $Sprite2D

var _velocity: Vector2 = Vector2.ZERO
var _z_height: float = 0.0
var _z_velocity: float = 0.0
var _age: float = 0.0
var _bob_offset: float = 0.0
var _full_warn_cooldown: float = 0.0
var _target_player: Node2D = null
var _claim_pending: bool = false


func setup(p_item_id: String, p_amount: int, launch_dir: Vector2, p_pickup_delay: float = 0.28) -> void:
	item_id = p_item_id
	amount = p_amount
	pickup_delay = maxf(0.15, p_pickup_delay)
	_velocity = launch_dir * randf_range(26.0, 48.0)
	_z_velocity = randf_range(55.0, 80.0)


func _ready() -> void:
	add_to_group("pickups")
	_bob_offset = randf() * TAU
	var data := Inventory.get_item_data(item_id)
	if data and data.icon:
		sprite.texture = data.icon
	scale = Vector2(0.75, 0.75)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_age += delta
	if _full_warn_cooldown > 0.0:
		_full_warn_cooldown = maxf(0.0, _full_warn_cooldown - delta)

	# Pop-out hop physics
	if _z_height > 0.0 or _z_velocity > 0.0:
		_z_height += _z_velocity * delta
		_z_velocity -= 240.0 * delta
		if _z_height <= 0.0:
			_z_height = 0.0
			_z_velocity = 0.0
			_velocity *= 0.25

	global_position = WorldLayoutScript.clamp_playable(global_position + _velocity * delta)
	_velocity = _velocity.move_toward(Vector2.ZERO, 140.0 * delta)

	# Gentle magnet toward player after short spawn grace period
	if _age >= pickup_delay:
		if _target_player == null or not is_instance_valid(_target_player):
			_target_player = get_tree().get_first_node_in_group("player") as Node2D
		if _target_player:
			var to_player := _target_player.global_position - global_position
			var dist := to_player.length()
			var use_mp_claim := MultiplayerManager != null and MultiplayerManager.is_in_game() and not net_id.is_empty()
			if dist < 10.0:
				if Inventory.has_space_for(item_id, 1):
					if use_mp_claim:
						if not _claim_pending:
							_claim_pending = true
							MultiplayerManager.request_claim_pickup(net_id, Inventory.get_available_space_for(item_id))
					else:
						var prev_amount := amount
						var leftover := Inventory.add_item(item_id, amount)
						if leftover < prev_amount:
							AudioManager.play_sfx("pickup", 0.08, -2.0)
						if leftover <= 0:
							queue_free()
							return
						amount = leftover
				elif _full_warn_cooldown <= 0.0:
					_full_warn_cooldown = 1.6
					_z_velocity = 36.0
					AudioManager.play_sfx("clink_immune", 0.08, -11.0)
					_spawn_full_warning_label()
			elif dist < 42.0 and Inventory.has_space_for(item_id, 1):
				var pull_speed := lerpf(160.0, 65.0, dist / 42.0)
				global_position += to_player.normalized() * pull_speed * delta

	var bob := sin(_age * 5.0 + _bob_offset) * 1.2 if _z_height == 0.0 else 0.0
	sprite.position.y = -_z_height + bob


func _spawn_full_warning_label() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var lbl := Label.new()
	lbl.text = "Inventário cheio!"
	lbl.position = global_position + Vector2(-42.0, -22.0)
	lbl.custom_minimum_size = Vector2(84.0, 12.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.z_index = 40
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	lbl.add_theme_font_size_override("font_size", 7)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.56, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.14, 0.96))
	lbl.add_theme_constant_override("outline_size", 2)
	parent.add_child(lbl)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 12.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.9).set_delay(0.15)
	tw.chain().tween_callback(lbl.queue_free)
