class_name Bird
extends Node2D
## Cute pixel-art bird that emerges from a tree, flies across the meadow, and dives into another tree's leaves.

const BIRD_SHEET := preload("res://assets/sprites/bird_sheet.png")

var _sprite: AnimatedSprite2D
var _shadow: Sprite2D

var _start_pos: Vector2
var _end_pos: Vector2
var _target_tree: Harvestable = null
var _flight_time: float = 3.0
var _age: float = 0.0
var _arc_height: float = 28.0
var _mid_chirped: bool = false


func setup_flight(start_tree: Harvestable, end_tree: Harvestable, fallback_start: Vector2, fallback_end: Vector2) -> void:
	if start_tree and is_instance_valid(start_tree):
		_start_pos = start_tree.global_position + Vector2(randf_range(-4.0, 4.0), -14.0)
		start_tree.rustle_leaves(3)
	else:
		_start_pos = fallback_start

	if end_tree and is_instance_valid(end_tree):
		_target_tree = end_tree
		_end_pos = end_tree.global_position + Vector2(randf_range(-4.0, 4.0), -14.0)
	else:
		_end_pos = fallback_end

	position = _start_pos
	var dist := _start_pos.distance_to(_end_pos)
	_flight_time = clampf(dist / randf_range(58.0, 76.0), 1.8, 5.0)
	_arc_height = clampf(dist * 0.16, 18.0, 44.0)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	z_index = 40
	_build_visuals()
	_sprite.flip_h = (_end_pos.x < _start_pos.x)
	scale = Vector2(0.35, 0.35)
	var pop := create_tween()
	pop.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	AudioManager.play_sfx("bird", 0.14, -4.0)


func _build_visuals() -> void:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation("fly")
	frames.set_animation_speed("fly", 10.0)
	frames.set_animation_loop("fly", true)
	for col in [0, 1]:
		var atlas := AtlasTexture.new()
		atlas.atlas = BIRD_SHEET
		atlas.region = Rect2(col * 16, 0, 16, 16)
		frames.add_frame("fly", atlas)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.animation = &"fly"
	_sprite.autoplay = "fly"
	_sprite.scale = Vector2(0.78, 0.78)
	add_child(_sprite)

	_shadow = Sprite2D.new()
	var img := Image.create(6, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.15, 0.18, 0.28))
	_shadow.texture = ImageTexture.create_from_image(img)
	_shadow.position = Vector2(0, 18)
	_shadow.z_index = -35
	add_child(_shadow)


func _process(delta: float) -> void:
	_age += delta
	var t := clampf(_age / _flight_time, 0.0, 1.0)

	var base_pos := _start_pos.lerp(_end_pos, t)
	var lift := sin(t * PI) * _arc_height
	var bob := sin(_age * 11.0) * 1.5
	position = base_pos + Vector2(0, -lift + bob)
	_shadow.position.y = 14.0 + lift

	if not _mid_chirped and t >= 0.48:
		_mid_chirped = true
		if randf() < 0.7:
			AudioManager.play_sfx("bird", 0.15, -5.0)

	if t >= 1.0:
		_arrive_at_destination()


func _arrive_at_destination() -> void:
	set_process(false)
	if _target_tree and is_instance_valid(_target_tree):
		_target_tree.rustle_leaves(4)
	var tuck := create_tween().set_parallel(true)
	tuck.tween_property(self, "scale", Vector2(0.25, 0.25), 0.18)
	tuck.tween_property(self, "modulate:a", 0.0, 0.18)
	tuck.finished.connect(queue_free)
