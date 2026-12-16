class_name CritterRaccoon
extends CritterBase
## Curious pixel-art raccoon that forages near trees/rocks/grass, climbs up & down tree trunks,
## and bolts up the nearest tree (or behind rocks/grass) when scared by the player.

const RACCOON_SHEET := preload("res://assets/sprites/raccoon_sheet.png")
static var _shared_frames: SpriteFrames = null

enum State {
	WANDER,
	SNIFF,
	CLIMB_APPROACH,
	CLIMB_UP,
	TREE_PERCH,
	CLIMB_DOWN,
	FLEE_RUN,
	FLEE_CLIMB,
}

var _sprite: AnimatedSprite2D
var _state: int = State.WANDER
var _target_pos: Vector2
var _tree_target: Harvestable = null
var _state_timer: float = 0.0
var _climb_y: float = 0.0
var _home_pos: Vector2


func setup(pos: Vector2) -> void:
	position = pos
	_home_pos = pos
	_max_lifetime = randf_range(34.0, 56.0)


func _ready() -> void:
	_build_visuals()
	_pick_next_action()


func _build_visuals() -> void:
	if _shared_frames == null:
		_shared_frames = build_frames_from_sheet(RACCOON_SHEET, [
			{"name": "idle", "row": 0, "cols": [0, 1, 2, 3], "fps": 4.5, "loop": true},
			{"name": "walk", "row": 1, "cols": [0, 1, 2, 3], "fps": 9.0, "loop": true},
			{"name": "scurry", "row": 2, "cols": [0, 1, 2, 3], "fps": 15.0, "loop": true},
			{"name": "sniff", "row": 3, "cols": [0, 1, 2, 3], "fps": 5.5, "loop": true},
			{"name": "climb", "row": 4, "cols": [0, 1, 2, 3], "fps": 9.5, "loop": true},
		])
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _shared_frames
	_sprite.position = Vector2(0.0, -5.0)
	_sprite.play("idle")
	add_child(_sprite)


func _process(delta: float) -> void:
	super._process(delta)
	if _is_hiding:
		return

	# Drop immediately if a tree we're on gets chopped
	if _tree_target and (not is_instance_valid(_tree_target) or _tree_target._is_breaking):
		_tree_target = null
		if _state == State.CLIMB_UP or _state == State.TREE_PERCH or _state == State.CLIMB_DOWN or _state == State.FLEE_CLIMB:
			_climb_y = 0.0
			_sprite.position.y = -5.0
			z_index = 0
			_start_flee()
			return

	# Check player proximity unless already hiding inside canopy
	if not _is_fleeing and _get_player_fear_distance(76.0) < INF:
		_start_flee()
		return

	match _state:
		State.WANDER:
			var prev := position
			position = position.move_toward(_target_pos, 34.0 * delta)
			_sprite.flip_h = _target_pos.x < prev.x
			if position.distance_to(_target_pos) < 3.0:
				_enter_sniff()
		State.SNIFF:
			_state_timer -= delta
			if _state_timer <= 0.0:
				if _life_timer >= _max_lifetime:
					_start_quiet_hide()
				else:
					_pick_next_action()
		State.CLIMB_APPROACH:
			var trunk_pos := _tree_target.global_position + Vector2(0.0, 2.0)
			var prev := position
			position = position.move_toward(trunk_pos, 38.0 * delta)
			_sprite.flip_h = trunk_pos.x < prev.x
			if position.distance_to(trunk_pos) < 2.5:
				_state = State.CLIMB_UP
				_climb_y = 0.0
				z_index = 12
				_sprite.flip_h = false
				_sprite.speed_scale = 1.0
				_sprite.play("climb")
		State.CLIMB_UP:
			_climb_y = minf(15.0, _climb_y + 22.0 * delta)
			_sprite.position.y = -5.0 - _climb_y
			if _climb_y >= 15.0:
				_state = State.TREE_PERCH
				_state_timer = randf_range(2.0, 4.0)
				_sprite.play("idle")
				_tree_target.rustle_leaves(2)
		State.TREE_PERCH:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = State.CLIMB_DOWN
				_sprite.speed_scale = 1.0
				_sprite.play("climb")
		State.CLIMB_DOWN:
			_climb_y = maxf(0.0, _climb_y - 24.0 * delta)
			_sprite.position.y = -5.0 - _climb_y
			if _climb_y <= 0.0:
				_climb_y = 0.0
				_sprite.position.y = -5.0
				z_index = 0
				_tree_target = null
				_play_fauna_sfx("step", 0.20, -14.0)
				_enter_sniff()
		State.FLEE_RUN:
			if _hide_target and is_instance_valid(_hide_target) and not (_hide_target is Harvestable and _hide_target._is_breaking):
				_target_pos = _hide_anchor_for(_hide_target, _hide_kind)
			var prev := position
			position = position.move_toward(_target_pos, 94.0 * delta)
			_sprite.flip_h = _target_pos.x < prev.x
			if position.distance_to(_target_pos) < 3.5:
				if _hide_kind == "tree" and _hide_target is Harvestable and is_instance_valid(_hide_target):
					_tree_target = _hide_target as Harvestable
					_state = State.FLEE_CLIMB
					_climb_y = 0.0
					z_index = 12
					_sprite.flip_h = false
					_sprite.speed_scale = 1.7
					_sprite.play("climb")
				else:
					_complete_hide_into(_hide_target, _hide_kind)
		State.FLEE_CLIMB:
			_climb_y = minf(16.0, _climb_y + 44.0 * delta)
			_sprite.position.y = -5.0 - _climb_y
			if _climb_y >= 16.0:
				if _tree_target and is_instance_valid(_tree_target):
					_tree_target.rustle_leaves(4)
				_complete_hide_into(_tree_target, "tree")


func _pick_next_action() -> void:
	var nearby := _get_nearby_landmarks(position, 150.0)
	var trees: Array[Harvestable] = []
	for lm in nearby:
		if lm["kind"] == "tree":
			trees.append(lm["node"] as Harvestable)

	if not trees.is_empty() and randf() < 0.48:
		_tree_target = trees[randi() % trees.size()]
		_state = State.CLIMB_APPROACH
		_sprite.speed_scale = 1.0
		_sprite.play("walk")
		return

	_tree_target = null
	_state = State.WANDER
	if not nearby.is_empty() and randf() < 0.72:
		var lm: Dictionary = nearby[randi() % nearby.size()]
		_target_pos = lm["pos"] + Vector2(randf_range(-16.0, 16.0), randf_range(-8.0, 12.0))
	else:
		_target_pos = _home_pos + Vector2(randf_range(-56.0, 56.0), randf_range(-42.0, 42.0))
	_sprite.speed_scale = 1.0
	_sprite.play("walk")


func _enter_sniff() -> void:
	_state = State.SNIFF
	_state_timer = randf_range(1.6, 3.2)
	_sprite.speed_scale = 1.0
	_sprite.play("sniff")


func _start_flee() -> void:
	if _is_fleeing:
		return
	_is_fleeing = true
	_show_alert(-13.0 - _climb_y)
	# If already climbing a tree, scramble quickly up the rest of the trunk!
	if (_state == State.CLIMB_UP or _state == State.TREE_PERCH or _state == State.CLIMB_DOWN) and _tree_target and is_instance_valid(_tree_target):
		_state = State.FLEE_CLIMB
		z_index = 12
		_sprite.flip_h = false
		_sprite.speed_scale = 1.7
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
