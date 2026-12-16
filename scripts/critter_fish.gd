class_name CritterFish
extends Node2D
## Ambient coastal fish that swims beneath the shallow turquoise water near the beach & pier,
## occasionally leaping out of the waves with a sparkle ripple and water splash sound.

const FISH_SHEET := preload("res://assets/sprites/fish_sheet.png")
static var _shared_frames: SpriteFrames = null

enum State { SWIM, JUMP, DART }

var _sprite: AnimatedSprite2D
var _ripple_node: Node2D
var _state: int = State.SWIM
var _variant: String = "swim_orange"
var _swim_dir: Vector2 = Vector2.RIGHT
var _swim_speed: float = 16.0
var _turn_timer: float = 2.5
var _jump_cooldown: float = 5.0
var _jump_age: float = 0.0
var _jump_duration: float = 0.56
var _jump_start: Vector2 = Vector2.ZERO
var _jump_end: Vector2 = Vector2.ZERO
var _jump_height: float = 15.0
var _ripple_radius: float = 0.0
var _ripple_alpha: float = 0.0
var _ripple_pos: Vector2 = Vector2.ZERO
var _life_timer: float = 0.0
var _max_lifetime: float = 40.0

var _water_min_x: float = -450.0
var _water_max_x: float = 450.0
var _water_min_y: float = 472.0
var _water_max_y: float = 562.0


func setup(pos: Vector2, blue_variant: bool = false) -> void:
	position = pos
	_variant = "swim_blue" if blue_variant else "swim_orange"
	var ang := randf_range(-0.35, 0.35) + (0.0 if randf() < 0.5 else PI)
	_swim_dir = Vector2.from_angle(ang)
	_swim_speed = randf_range(12.0, 20.0)
	_jump_cooldown = randf_range(4.5, 11.5)
	_max_lifetime = randf_range(34.0, 58.0)


func _ready() -> void:
	add_to_group("critters")
	add_to_group("beach_fauna")
	add_to_group("beach_fish")
	z_index = -6
	_build_visuals()
	_apply_submerged_look()


func _build_visuals() -> void:
	if _shared_frames == null:
		_shared_frames = CritterBase.build_frames_from_sheet(FISH_SHEET, [
			{"name": "swim_orange", "row": 0, "cols": [0, 1, 2, 3], "fps": 5.5, "loop": true},
			{"name": "swim_blue", "row": 1, "cols": [0, 1, 2, 3], "fps": 5.5, "loop": true},
			{"name": "jump", "row": 2, "cols": [0, 1, 2, 3], "fps": 8.0, "loop": false},
		])

	_ripple_node = Node2D.new()
	_ripple_node.top_level = true
	_ripple_node.z_index = -5
	_ripple_node.draw.connect(_draw_ripple)
	add_child(_ripple_node)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _shared_frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(0.86, 0.86)
	add_child(_sprite)
	_sprite.play(_variant)


func _apply_submerged_look() -> void:
	z_index = -6
	_sprite.modulate = Color(0.76, 0.94, 1.0, 0.72)
	_sprite.position = Vector2.ZERO
	_sprite.rotation = 0.0
	_sprite.play(_variant)


func _draw_ripple() -> void:
	if _ripple_alpha <= 0.02:
		return
	var col := Color(0.92, 0.98, 1.0, _ripple_alpha * 0.78)
	_ripple_node.draw_arc(_ripple_pos, _ripple_radius, 0.0, TAU, 16, col, 1.0)
	if _ripple_radius > 3.5:
		_ripple_node.draw_arc(_ripple_pos, _ripple_radius * 0.55, 0.0, TAU, 12, Color(1.0, 1.0, 1.0, _ripple_alpha * 0.45), 1.0)


func _spawn_ripple(world_pos: Vector2) -> void:
	_ripple_pos = world_pos
	_ripple_radius = 2.0
	_ripple_alpha = 0.92
	_ripple_node.queue_redraw()


func _process(delta: float) -> void:
	_life_timer += delta
	if _ripple_alpha > 0.0:
		_ripple_radius += delta * 18.0
		_ripple_alpha = maxf(0.0, _ripple_alpha - delta * 1.45)
		_ripple_node.queue_redraw()

	if _state == State.JUMP:
		_process_jump(delta)
		return

	if _life_timer >= _max_lifetime and _state == State.SWIM:
		modulate.a = maxf(0.0, modulate.a - delta * 0.8)
		if modulate.a <= 0.02:
			queue_free()
			return

	# Dart deeper if a running player approaches the edge of the pier or shoreline
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if _state == State.SWIM and player and is_instance_valid(player):
		var d := global_position.distance_to(player.global_position)
		if d < 54.0 and player.get("_is_running") == true:
			_state = State.DART
			_swim_dir = Vector2(signf(position.x - player.global_position.x) * 0.6, 0.85).normalized()
			_turn_timer = 1.4

	_turn_timer -= delta
	if _turn_timer <= 0.0:
		if _state == State.DART:
			_state = State.SWIM
		var new_ang := _swim_dir.angle() + randf_range(-1.1, 1.1)
		_swim_dir = Vector2.from_angle(new_ang)
		_turn_timer = randf_range(2.2, 4.8)

	var spd := _swim_speed * (2.6 if _state == State.DART else 1.0)
	position += _swim_dir * spd * delta

	# Keep fish comfortably inside coastal waters
	if position.x < _water_min_x:
		position.x = _water_min_x
		_swim_dir.x = absf(_swim_dir.x)
	elif position.x > _water_max_x:
		position.x = _water_max_x
		_swim_dir.x = -absf(_swim_dir.x)
	if position.y < _water_min_y:
		position.y = _water_min_y
		_swim_dir.y = absf(_swim_dir.y)
	elif position.y > _water_max_y:
		position.y = _water_max_y
		_swim_dir.y = -absf(_swim_dir.y)

	_sprite.flip_h = _swim_dir.x < 0.0

	if _state == State.SWIM:
		_jump_cooldown -= delta
		if _jump_cooldown <= 0.0:
			_jump_cooldown = randf_range(10.0, 20.0)
			# Avoid jumping straight through the solid wooden pier planks
			if absf(position.x) > 30.0 or position.y > 530.0:
				_start_jump()


func _start_jump() -> void:
	_state = State.JUMP
	_jump_age = 0.0
	_jump_duration = randf_range(0.50, 0.64)
	_jump_height = randf_range(13.0, 18.0)
	_jump_start = position
	var leap_dx := (1.0 if _swim_dir.x >= 0.0 else -1.0) * randf_range(16.0, 24.0)
	_jump_end = Vector2(
		clampf(position.x + leap_dx, _water_min_x + 12.0, _water_max_x - 12.0),
		clampf(position.y + randf_range(-4.0, 4.0), _water_min_y + 4.0, _water_max_y - 4.0)
	)
	_sprite.flip_h = (_jump_end.x < _jump_start.x)
	z_index = -1
	_sprite.modulate = Color.WHITE
	_sprite.play("jump")
	_spawn_ripple(global_position)
	_play_splash_if_near(-11.0)


func _process_jump(delta: float) -> void:
	_jump_age += delta
	var t := clampf(_jump_age / _jump_duration, 0.0, 1.0)
	position = _jump_start.lerp(_jump_end, t)
	var arc := sin(t * PI) * _jump_height
	_sprite.position = Vector2(0.0, -arc)
	var tilt_sign := -1.0 if _sprite.flip_h else 1.0
	_sprite.rotation = lerpf(-0.42, 0.48, t) * tilt_sign

	if t >= 1.0:
		_state = State.SWIM
		_apply_submerged_look()
		_spawn_ripple(global_position)
		_play_splash_if_near(-10.0)


func _play_splash_if_near(vol_db: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and is_instance_valid(player) and global_position.distance_to(player.global_position) < 270.0:
		AudioManager.play_sfx("water_splash", 0.14, vol_db)
