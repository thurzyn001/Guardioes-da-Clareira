class_name CritterSquirrel
extends CritterBase
## Nimble pixel-art squirrel that hops near trees/rocks/grass, gathers acorns to eat or stash,
## climbs trees, and bolts away carrying its acorn when scared by the player.

const SQUIRREL_SHEET := preload("res://assets/sprites/squirrel_sheet.png")
const ACORN_TEX := preload("res://assets/sprites/acorn_nut.png")
static var _shared_frames: SpriteFrames = null

enum State {
	HOP,
	IDLE,
	EAT,
	STASH,
	CLIMB_APPROACH,
	CLIMB_UP,
	TREE_PERCH,
	CLIMB_DOWN,
	FLEE_RUN,
	FLEE_CLIMB,
}

var _sprite: AnimatedSprite2D
var _nut_sprite: Sprite2D
var _state: int = State.IDLE
var _target_pos: Vector2
var _tree_target: Harvestable = null
var _state_timer: float = 0.0
var _climb_y: float = 0.0
var _home_pos: Vector2
var _has_nut: bool = false


func setup(pos: Vector2, start_with_nut: bool = false) -> void:
	position = pos
	_home_pos = pos
	_has_nut = start_with_nut
	_max_lifetime = randf_range(34.0, 56.0)


func _ready() -> void:
	_build_visuals()
	_sync_nut_visual()
	_pick_next_action()


func _build_visuals() -> void:
	if _shared_frames == null:
		_shared_frames = build_frames_from_sheet(SQUIRREL_SHEET, [
			{"name": "idle", "row": 0, "cols": [0, 1, 2, 3], "fps": 5.0, "loop": true},
			{"name": "hop", "row": 1, "cols": [0, 1, 2, 3], "fps": 10.5, "loop": true},
			{"name": "scurry", "row": 2, "cols": [0, 1, 2, 3], "fps": 15.0, "loop": true},
			{"name": "eat", "row": 3, "cols": [0, 1, 2, 3], "fps": 7.5, "loop": true},
			{"name": "stash", "row": 4, "cols": [0, 1, 2, 3], "fps": 6.5, "loop": false},
			{"name": "climb", "row": 5, "cols": [0, 1, 2, 3], "fps": 10.0, "loop": true},
		])
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _shared_frames
	_sprite.position = Vector2(0.0, -5.0)
	_sprite.animation_finished.connect(_on_anim_finished)
	_sprite.play("idle")
	add_child(_sprite)

	_nut_sprite = Sprite2D.new()
	_nut_sprite.texture = ACORN_TEX
	_nut_sprite.position = Vector2(5.5, -5.0)
	_nut_sprite.z_index = 1
	add_child(_nut_sprite)


func _sync_nut_visual() -> void:
	if not _nut_sprite:
		return
	var anim := String(_sprite.animation)
	var baked_nut := (anim == "eat" or anim == "stash")
	_nut_sprite.visible = _has_nut and not baked_nut
	if _nut_sprite.visible:
		if anim == "climb":
			_nut_sprite.position = Vector2(0.0, -14.0 - _climb_y)
		else:
			var side := -1.0 if _sprite.flip_h else 1.0
			var y_off := -4.5 if anim == "scurry" else -5.5
			_nut_sprite.position = Vector2(5.8 * side, y_off)


func _process(delta: float) -> void:
	super._process(delta)
	if _is_hiding:
		return

	if _tree_target and (not is_instance_valid(_tree_target) or _tree_target._is_breaking):
		_tree_target = null
		if _state == State.CLIMB_UP or _state == State.TREE_PERCH or _state == State.CLIMB_DOWN or _state == State.FLEE_CLIMB:
			_climb_y = 0.0
			_sprite.position.y = -5.0
			z_index = 0
			_start_flee()
			return

	if not _is_fleeing and _get_player_fear_distance(72.0) < INF:
		_start_flee()
		return

	match _state:
		State.HOP:
			var prev := position
			position = position.move_toward(_target_pos, 42.0 * delta)
			_sprite.flip_h = _target_pos.x < prev.x
			if position.distance_to(_target_pos) < 3.0:
				_on_arrived_hop()
		State.IDLE:
			_state_timer -= delta
			if _state_timer <= 0.0:
				if not _has_nut and randf() < 0.60:
					_has_nut = true
				_decide_after_idle()
		State.EAT:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_has_nut = false
				_decide_after_idle()
		State.STASH:
			pass
		State.CLIMB_APPROACH:
			var trunk_pos := _tree_target.global_position + Vector2(0.0, 2.0)
			var prev := position
			position = position.move_toward(trunk_pos, 46.0 * delta)
			_sprite.flip_h = trunk_pos.x < prev.x
			if position.distance_to(trunk_pos) < 2.5:
				_state = State.CLIMB_UP
				_climb_y = 0.0
				z_index = 12
				_sprite.flip_h = false
				_sprite.speed_scale = 1.0
				_sprite.play("climb")
		State.CLIMB_UP:
			_climb_y = minf(15.0, _climb_y + 26.0 * delta)
			_sprite.position.y = -5.0 - _climb_y
			if _climb_y >= 15.0:
				_state = State.TREE_PERCH
				_state_timer = randf_range(1.8, 3.6)
				_sprite.play("idle")
				_tree_target.rustle_leaves(2)
		State.TREE_PERCH:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CLIMB_DOWN
				_sprite.speed_scale = 1.0
				_sprite.play("climb")
		State.CLIMB_DOWN:
			_climb_y = maxf(0.0, _climb_y - 28.0 * delta)
			_sprite.position.y = -5.0 - _climb_y
			if _climb_y <= 0.0:
				_climb_y = 0.0
				_sprite.position.y = -5.0
				z_index = 0
				_tree_target = null
				_play_fauna_sfx("step", 0.24, -15.0)
				_enter_idle()
		State.FLEE_RUN:
			if _hide_target and is_instance_valid(_hide_target) and not (_hide_target is Harvestable and _hide_target._is_breaking):
				_target_pos = _hide_anchor_for(_hide_target, _hide_kind)
			var prev := position
			# Scurries fast — carrying the nut tightly in mouth!
			position = position.move_toward(_target_pos, 102.0 * delta)
			_sprite.flip_h = _target_pos.x < prev.x
			if position.distance_to(_target_pos) < 3.5:
				if _hide_kind == "tree" and _hide_target is Harvestable and is_instance_valid(_hide_target):
					_tree_target = _hide_target as Harvestable
					_state = State.FLEE_CLIMB
					_climb_y = 0.0
					z_index = 12
					_sprite.flip_h = false
					_sprite.speed_scale = 1.8
					_sprite.play("climb")
				else:
					_complete_hide_into(_hide_target, _hide_kind)
		State.FLEE_CLIMB:
			_climb_y = minf(16.0, _climb_y + 48.0 * delta)
			_sprite.position.y = -5.0 - _climb_y
			if _climb_y >= 16.0:
				if _tree_target and is_instance_valid(_tree_target):
					_tree_target.rustle_leaves(4)
				_complete_hide_into(_tree_target, "tree")

	_sync_nut_visual()


func _pick_next_action() -> void:
	var nearby := _get_nearby_landmarks(position, 145.0)
	var trees: Array[Harvestable] = []
	for lm in nearby:
		if lm["kind"] == "tree":
			trees.append(lm["node"] as Harvestable)

	if not trees.is_empty() and randf() < 0.34:
		_tree_target = trees[randi() % trees.size()]
		_state = State.CLIMB_APPROACH
		_sprite.speed_scale = 1.0
		_sprite.play("hop")
		return

	_tree_target = null
	_state = State.HOP
	if not nearby.is_empty() and randf() < 0.78:
		var lm: Dictionary = nearby[randi() % nearby.size()]
		_target_pos = lm["pos"] + Vector2(randf_range(-14.0, 14.0), randf_range(-6.0, 10.0))
	else:
		_target_pos = _home_pos + Vector2(randf_range(-52.0, 52.0), randf_range(-38.0, 38.0))
	_sprite.speed_scale = 1.0
	_sprite.play("hop")


func _on_arrived_hop() -> void:
	if _has_nut and randf() < 0.75:
		if randf() < 0.55:
			_enter_eat()
		else:
			_enter_stash()
	else:
		_enter_idle()


func _decide_after_idle() -> void:
	if _life_timer >= _max_lifetime:
		_start_quiet_hide()
		return
	if _has_nut:
		var roll := randf()
		if roll < 0.42:
			_enter_eat()
			return
		elif roll < 0.74:
			_enter_stash()
			return
	_pick_next_action()


func _enter_idle() -> void:
	_state = State.IDLE
	_state_timer = randf_range(1.2, 2.4)
	_sprite.speed_scale = 1.0
	_sprite.play("idle")


func _enter_eat() -> void:
	_state = State.EAT
	_state_timer = randf_range(2.0, 3.2)
	_sprite.speed_scale = 1.0
	_sprite.play("eat")


func _enter_stash() -> void:
	_state = State.STASH
	_sprite.speed_scale = 1.0
	_sprite.play("stash")
	_play_fauna_sfx("dust_off", 0.18, -14.0)


func _on_anim_finished() -> void:
	if _sprite.animation == "stash" and _state == State.STASH:
		_has_nut = false
		_enter_idle()


func _start_flee() -> void:
	if _is_fleeing:
		return
	_is_fleeing = true
	_show_alert(-13.0 - _climb_y)
	if (_state == State.CLIMB_UP or _state == State.TREE_PERCH or _state == State.CLIMB_DOWN) and _tree_target and is_instance_valid(_tree_target):
		_state = State.FLEE_CLIMB
		z_index = 12
		_sprite.flip_h = false
		_sprite.speed_scale = 1.8
		_sprite.play("climb")
		return

	var player := _get_player()
	var away := player.global_position if player else Vector2.INF
	var spot := _find_nearest_hide_spot(["tree", "rock", "grass"], 280.0, global_position, away)
	_begin_flee_to_spot(spot)


func _start_quiet_hide() -> void:
	var spot := _find_nearest_hide_spot(["tree", "rock", "grass"], 240.0, global_position)
	_begin_flee_to_spot(spot)


func _begin_flee_to_spot(spot: Dictionary) -> void:
	_state = State.FLEE_RUN
	_tree_target = null
	_climb_y = 0.0
	_sprite.position.y = -5.0
	z_index = 0
	if spot.is_empty():
		var player := _get_player()
		var dir := (global_position - player.global_position).normalized() if player else Vector2.RIGHT
		_target_pos = position + dir * 80.0
		_hide_target = null
		_hide_kind = ""
	else:
		_hide_target = spot["node"]
		_hide_kind = spot["kind"]
		_target_pos = spot["pos"]
	_sprite.speed_scale = 1.0
	_sprite.play("scurry")
