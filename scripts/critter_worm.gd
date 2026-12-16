class_name CritterWorm
extends CritterBase
## Cute earthworm that pokes out of a tiny dirt burrow, wiggles/crawls nearby, and zips back inside when startled.

const WORM_SHEET := preload("res://assets/sprites/worm_sheet.png")
static var _shared_frames: SpriteFrames = null

enum State { EMERGE, SURFACE, CRAWL_OUT, CRAWL_BACK, RETRACT, HOLE_FADE }

var _sprite: AnimatedSprite2D
var _hole_sprite: Sprite2D
var _state: int = State.EMERGE
var _hole_pos: Vector2
var _crawl_target: Vector2
var _state_timer: float = 0.0


func setup(pos: Vector2) -> void:
	_hole_pos = pos
	position = pos
	_max_lifetime = randf_range(14.0, 24.0)


func _ready() -> void:
	z_index = -1
	_build_visuals()
	_sprite.flip_h = randf() < 0.5
	_sprite.play("emerge")
	_play_fauna_sfx("dust_off", 0.20, -16.0)


func _build_visuals() -> void:
	if _shared_frames == null:
		_shared_frames = build_frames_from_sheet(WORM_SHEET, [
			{"name": "emerge", "row": 0, "cols": [0, 1, 2, 3], "fps": 7.0, "loop": false},
			{"name": "retract", "row": 0, "cols": [3, 2, 1, 0], "fps": 12.0, "loop": false},
			{"name": "wiggle", "row": 1, "cols": [0, 1, 2, 3], "fps": 5.5, "loop": true},
			{"name": "crawl", "row": 2, "cols": [0, 1, 2, 3], "fps": 6.5, "loop": true},
		])

	# Static burrow hole revealed when worm inches slightly away from it
	_hole_sprite = Sprite2D.new()
	var hole_tex := AtlasTexture.new()
	hole_tex.atlas = WORM_SHEET
	hole_tex.region = Rect2(0, 0, 16, 16)
	_hole_sprite.texture = hole_tex
	_hole_sprite.position = Vector2(0.0, -3.0)
	_hole_sprite.visible = false
	add_child(_hole_sprite)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _shared_frames
	_sprite.position = Vector2(0.0, -3.0)
	_sprite.animation_finished.connect(_on_anim_finished)
	add_child(_sprite)


func _process(delta: float) -> void:
	super._process(delta)
	if _is_hiding or _state == State.RETRACT or _state == State.HOLE_FADE:
		if _state == State.HOLE_FADE:
			modulate.a = maxf(0.0, modulate.a - delta * 1.1)
			if modulate.a <= 0.02:
				queue_free()
		return

	if _get_player_fear_distance(50.0) < INF:
		_start_flee_to_hole()
		return

	if _life_timer >= _max_lifetime and (_state == State.SURFACE or _state == State.CRAWL_OUT):
		_start_retract(false)
		return

	match _state:
		State.SURFACE:
			_state_timer -= delta
			if _state_timer <= 0.0:
				if randf() < 0.45:
					_crawl_target = _hole_pos + Vector2(randf_range(-12.0, 12.0), randf_range(-6.0, 6.0))
					if _crawl_target.distance_to(_hole_pos) >= 5.0:
						_state = State.CRAWL_OUT
						_hole_sprite.visible = true
						_hole_sprite.position = (_hole_pos - position) + Vector2(0.0, -3.0)
						_sprite.flip_h = _crawl_target.x < position.x
						_sprite.play("crawl")
						return
				_state_timer = randf_range(2.0, 4.0)
		State.CRAWL_OUT:
			position = position.move_toward(_crawl_target, 10.0 * delta)
			_hole_sprite.position = (_hole_pos - position) + Vector2(0.0, -3.0)
			if position.distance_to(_crawl_target) < 1.0:
				_state_timer = randf_range(1.2, 2.5)
				_state = State.CRAWL_BACK
				_sprite.flip_h = _hole_pos.x < position.x
		State.CRAWL_BACK:
			if _state_timer > 0.0:
				_state_timer -= delta
				return
			position = position.move_toward(_hole_pos, 12.0 * delta)
			_hole_sprite.position = (_hole_pos - position) + Vector2(0.0, -3.0)
			if position.distance_to(_hole_pos) < 1.0:
				position = _hole_pos
				_hole_sprite.visible = false
				_state = State.SURFACE
				_state_timer = randf_range(2.0, 4.0)
				_sprite.play("wiggle")


func _start_flee_to_hole() -> void:
	if _is_fleeing:
		return
	_is_fleeing = true
	_show_alert(-11.0)
	_start_retract(true)


func _start_retract(fast: bool) -> void:
	if _state == State.RETRACT or _state == State.HOLE_FADE:
		return
	_hole_sprite.visible = false
	if position.distance_to(_hole_pos) > 1.5 and fast:
		var tw := create_tween()
		_sprite.flip_h = _hole_pos.x < position.x
		_sprite.speed_scale = 2.0
		_sprite.play("crawl")
		tw.tween_property(self, "position", _hole_pos, position.distance_to(_hole_pos) / 60.0)
		tw.tween_callback(_begin_hole_dive.bind(true))
	else:
		position = _hole_pos
		_begin_hole_dive(fast)


func _begin_hole_dive(fast: bool) -> void:
	_state = State.RETRACT
	_sprite.speed_scale = 1.6 if fast else 1.0
	_sprite.play("retract")
	_play_fauna_sfx("dust_off", 0.22, -15.0)


func _on_anim_finished() -> void:
	if _sprite.animation == "emerge":
		_state = State.SURFACE
		_state_timer = randf_range(2.5, 4.5)
		_sprite.play("wiggle")
	elif _sprite.animation == "retract":
		_state = State.HOLE_FADE
		_sprite.stop()
		_sprite.play("emerge")
		_sprite.pause()
		_sprite.frame = 0
