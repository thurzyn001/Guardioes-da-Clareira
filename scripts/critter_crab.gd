class_name CritterCrab
extends CritterBase
## Cute coastal crab that scuttles sideways across the southern beach sand, snaps its claws,
## and scurries away to burrow into the sand whenever startled by the player.

const CRAB_SHEET := preload("res://assets/sprites/crab_sheet.png")
static var _shared_frames: SpriteFrames = null

enum State { IDLE, SCUTTLE, FLEE, BURROW, FADE }

var _sprite: AnimatedSprite2D
var _shadow: Sprite2D
var _state: int = State.IDLE
var _state_timer: float = 0.0
var _target_pos: Vector2 = Vector2.ZERO
var _home_min_x: float = -420.0
var _home_max_x: float = 420.0
var _sand_min_y: float = 388.0
var _sand_max_y: float = 446.0


func setup(pos: Vector2) -> void:
	position = pos
	_target_pos = pos
	_max_lifetime = randf_range(24.0, 42.0)


func _ready() -> void:
	add_to_group("beach_fauna")
	add_to_group("beach_crabs")
	_build_visuals()
	_state = State.IDLE
	_state_timer = randf_range(0.8, 2.2)
	_sprite.play("idle")


func _build_visuals() -> void:
	if _shared_frames == null:
		_shared_frames = build_frames_from_sheet(CRAB_SHEET, [
			{"name": "idle", "row": 0, "cols": [0, 1, 2, 3], "fps": 4.2, "loop": true},
			{"name": "scuttle", "row": 1, "cols": [0, 1, 2, 3], "fps": 11.0, "loop": true},
			{"name": "burrow", "row": 2, "cols": [0, 1, 2, 3], "fps": 8.0, "loop": false},
		])

	_shadow = Sprite2D.new()
	var sh_img := Image.create(10, 3, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.24, 0.16, 0.12, 0.28))
	_shadow.texture = ImageTexture.create_from_image(sh_img)
	_shadow.position = Vector2(0.0, 2.0)
	_shadow.z_index = -1
	add_child(_shadow)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _shared_frames
	_sprite.position = Vector2(0.0, -3.0)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.animation_finished.connect(_on_anim_finished)
	add_child(_sprite)


func _process(delta: float) -> void:
	super._process(delta)
	if _state == State.BURROW:
		return
	if _state == State.FADE:
		modulate.a = maxf(0.0, modulate.a - delta * 1.1)
		if modulate.a <= 0.02:
			queue_free()
		return

	if not _is_fleeing and _get_player_fear_distance(56.0) < INF:
		_start_flee()
		return

	if _life_timer >= _max_lifetime and _state == State.IDLE:
		_start_burrow()
		return

	match _state:
		State.IDLE:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_pick_sideways_target()
				_state = State.SCUTTLE
				_sprite.play("scuttle")
				if _get_player_distance() < 220.0:
					_play_fauna_sfx("crab_scuttle", 0.16, -15.0)
		State.SCUTTLE:
			position = position.move_toward(_target_pos, 26.0 * delta)
			if position.distance_to(_target_pos) <= 1.5:
				_state = State.IDLE
				_state_timer = randf_range(1.2, 3.0)
				_sprite.play("idle")
		State.FLEE:
			position = position.move_toward(_target_pos, 64.0 * delta)
			if position.distance_to(_target_pos) <= 2.5:
				_start_burrow()


func _pick_sideways_target() -> void:
	var dir_x := -1.0 if randf() < 0.5 else 1.0
	var next_x := clampf(position.x + dir_x * randf_range(18.0, 44.0), _home_min_x, _home_max_x)
	# Avoid walking right onto the wooden pier planks
	if absf(next_x) < 32.0:
		next_x = -36.0 if position.x < 0.0 else 36.0
	var next_y := clampf(position.y + randf_range(-10.0, 10.0), _sand_min_y, _sand_max_y)
	_target_pos = Vector2(next_x, next_y)


func _start_flee() -> void:
	_is_fleeing = true
	_show_alert(-11.0)
	var away := Vector2.RIGHT
	var player := _get_player()
	if player:
		var delta_vec := global_position - player.global_position
		if delta_vec.length_squared() > 0.01:
			# Crabs dart mostly sideways away from the player
			var sx := signf(delta_vec.x)
			if is_zero_approx(sx):
				sx = -1.0 if randf() < 0.5 else 1.0
			away = Vector2(sx, clampf(delta_vec.y * 0.015, -0.35, 0.35)).normalized()
	var dest := position + away * randf_range(34.0, 56.0)
	dest.x = clampf(dest.x, _home_min_x, _home_max_x)
	dest.y = clampf(dest.y, _sand_min_y, _sand_max_y)
	if absf(dest.x) < 32.0:
		dest.x = -36.0 if position.x < 0.0 else 36.0
	_target_pos = dest
	_state = State.FLEE
	_sprite.play("scuttle")
	_play_fauna_sfx("crab_scuttle", 0.14, -10.0)


func _start_burrow() -> void:
	if _state == State.BURROW or _state == State.FADE:
		return
	_state = State.BURROW
	_is_hiding = true
	if _shadow:
		_shadow.visible = false
	_sprite.play("burrow")
	if _get_player_distance() < 220.0:
		_play_fauna_sfx("dust_off", 0.16, -15.0)


func _on_anim_finished() -> void:
	if _state == State.BURROW:
		_state = State.FADE


func _get_player_distance() -> float:
	var player := _get_player()
	return global_position.distance_to(player.global_position) if player else INF
