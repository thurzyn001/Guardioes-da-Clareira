class_name CritterSeagull
extends Node2D
## Coastal seagull that glides over the southern beach & ocean, optionally perches on pier
## bollards or sand, calls softly on the Fauna bus, and takes flight if the player gets close.

const SEAGULL_SHEET := preload("res://assets/sprites/seagull_sheet.png")
static var _shared_frames: SpriteFrames = null

enum State { FLY_IN, PERCH, FLY_AWAY }

var _sprite: AnimatedSprite2D
var _shadow: Sprite2D
var _state: int = State.FLY_IN

var _start_pos: Vector2 = Vector2.ZERO
var _end_pos: Vector2 = Vector2.ZERO
var _perch_pos: Vector2 = Vector2.ZERO
var _will_perch: bool = false
var _flight_time: float = 4.0
var _age: float = 0.0
var _arc_height: float = 34.0
var _perch_timer: float = 0.0
var _mid_called: bool = false


func setup_glide(start_pos: Vector2, end_pos: Vector2, perch_pos: Vector2 = Vector2.INF) -> void:
	_start_pos = start_pos
	_end_pos = end_pos
	_will_perch = (perch_pos != Vector2.INF)
	_perch_pos = perch_pos
	position = start_pos
	var first_dest := _perch_pos if _will_perch else _end_pos
	var dist := _start_pos.distance_to(first_dest)
	_flight_time = clampf(dist / randf_range(54.0, 72.0), 2.2, 6.2)
	_arc_height = clampf(dist * 0.14, 22.0, 48.0)


func _ready() -> void:
	add_to_group("critters")
	add_to_group("beach_fauna")
	add_to_group("beach_seagulls")
	z_index = 42
	_build_visuals()
	var target := _perch_pos if _will_perch else _end_pos
	_sprite.flip_h = (target.x < _start_pos.x)
	_sprite.play("fly")
	_play_call_if_near(-8.0)


func _build_visuals() -> void:
	if _shared_frames == null:
		_shared_frames = CritterBase.build_frames_from_sheet(SEAGULL_SHEET, [
			{"name": "fly", "row": 0, "cols": [0, 1, 2, 3], "fps": 7.5, "loop": true},
			{"name": "perch", "row": 1, "cols": [0, 1, 2, 3], "fps": 3.0, "loop": true},
		])

	_shadow = Sprite2D.new()
	var sh_img := Image.create(8, 3, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.14, 0.16, 0.22, 0.24))
	_shadow.texture = ImageTexture.create_from_image(sh_img)
	_shadow.position = Vector2(0.0, 22.0)
	_shadow.z_index = -38
	add_child(_shadow)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _shared_frames
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2(0.95, 0.95)
	add_child(_sprite)


func _process(delta: float) -> void:
	match _state:
		State.FLY_IN:
			_age += delta
			var t := clampf(_age / _flight_time, 0.0, 1.0)
			var dest := _perch_pos if _will_perch else _end_pos
			var base := _start_pos.lerp(dest, t)
			var lift := (1.0 - t) * _arc_height * 0.8 + sin(t * PI) * (_arc_height * 0.55) if _will_perch else (18.0 + sin(t * PI) * _arc_height)
			var bob := sin(_age * 6.5) * 1.6
			position = base + Vector2(0.0, -lift + bob)
			_shadow.position.y = 8.0 + lift
			_shadow.scale = Vector2.ONE * clampf(1.0 - lift * 0.008, 0.55, 1.0)

			if not _mid_called and t >= 0.45:
				_mid_called = true
				if randf() < 0.72:
					_play_call_if_near(-7.0)

			if t >= 1.0:
				if _will_perch:
					_enter_perch()
				else:
					queue_free()

		State.PERCH:
			_perch_timer -= delta
			var player := get_tree().get_first_node_in_group("player") as Node2D
			var startled := player != null and is_instance_valid(player) and global_position.distance_to(player.global_position) < 62.0
			if startled or _perch_timer <= 0.0:
				_take_off(startled)

		State.FLY_AWAY:
			_age += delta
			var t := clampf(_age / _flight_time, 0.0, 1.0)
			var base := _start_pos.lerp(_end_pos, t)
			var lift := t * _arc_height + sin(t * PI) * 18.0
			var bob := sin(_age * 8.0) * 1.4
			position = base + Vector2(0.0, -lift + bob)
			_shadow.position.y = 8.0 + lift
			_shadow.scale = Vector2.ONE * clampf(1.0 - lift * 0.008, 0.5, 1.0)
			if t >= 1.0:
				queue_free()


func _enter_perch() -> void:
	_state = State.PERCH
	position = _perch_pos
	z_index = 6
	_shadow.position = Vector2(0.0, 5.0)
	_shadow.scale = Vector2(0.85, 0.85)
	_perch_timer = randf_range(4.5, 9.5)
	_sprite.play("perch")


func _take_off(startled: bool) -> void:
	_state = State.FLY_AWAY
	z_index = 42
	_start_pos = position
	var dir_x := -1.0 if randf() < 0.5 else 1.0
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if startled and player and is_instance_valid(player):
		dir_x = -1.0 if position.x < player.global_position.x else 1.0
	_end_pos = Vector2(position.x + dir_x * randf_range(260.0, 360.0), position.y + randf_range(10.0, 80.0))
	_age = 0.0
	_flight_time = clampf(_start_pos.distance_to(_end_pos) / (76.0 if startled else 60.0), 2.4, 5.2)
	_arc_height = 44.0
	_sprite.flip_h = (_end_pos.x < _start_pos.x)
	_sprite.play("fly")
	_play_call_if_near(-6.0 if startled else -9.0)


func _play_call_if_near(vol_db: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and is_instance_valid(player) and global_position.distance_to(player.global_position) < 340.0:
		AudioManager.play_sfx("seagull", 0.14, vol_db)
