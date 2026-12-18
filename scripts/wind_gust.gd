class_name WindGust
extends Node2D
## Pixel-art wind gusts and swirling eddies rendered as gray-to-white pixels with varying opacity.

const WIND_PALETTE := [
	Color(1.00, 1.00, 1.00, 1.0),
	Color(0.89, 0.91, 0.94, 1.0),
	Color(0.76, 0.80, 0.85, 1.0),
	Color(0.60, 0.65, 0.71, 1.0),
]

var _dir: Vector2 = Vector2.RIGHT
var _speed: float = 95.0
var _age: float = 0.0
var _lifetime: float = 4.5
var _is_swirl: bool = false
var _variant: int = 0
var _motes: Array[Dictionary] = []
var _gust_target: Node2D = null


func setup(start_pos: Vector2, direction: Vector2, carry_leaves: bool, objects_parent: Node2D, travel_distance: float = 620.0, is_swirl: bool = false) -> void:
	position = start_pos
	_dir = direction.normalized()
	_is_swirl = is_swirl
	_variant = (randi() % 3) if is_swirl else (2 + randi() % 2)
	_speed = randf_range(76.0, 102.0) if is_swirl else randf_range(95.0, 125.0)
	_lifetime = maxf(2.6, travel_distance / _speed)
	_gust_target = objects_parent

	if carry_leaves and objects_parent:
		var count := randi_range(3, 5) if is_swirl else randi_range(2, 3)
		for i in range(count):
			var leaf := FallingLeaf.new()
			if is_swirl:
				var angle := (TAU / float(count)) * float(i) + randf_range(-0.4, 0.4)
				leaf.setup_swirl(self, randf_range(7.0, 17.0), angle, _lifetime)
			else:
				var offset := Vector2(randf_range(-16.0, 16.0), randf_range(-14.0, 14.0))
				leaf.setup_wind(start_pos + offset, _dir, _speed, _lifetime)
			objects_parent.add_child(leaf)
		AudioManager.play_sfx("leaf_rustle", 0.12, -8.0)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	z_index = 35
	AudioManager.play_sfx("wind_gust", 0.10, -4.0)
	_build_pixel_motes()


func _build_pixel_motes() -> void:
	var count := randi_range(18, 26) if _is_swirl else randi_range(14, 20)
	var sizes := [Vector2(1, 1), Vector2(1, 1), Vector2(2, 1), Vector2(2, 2)]

	for i in range(count):
		var color_idx := randi() % WIND_PALETTE.size()
		var sub_center := Vector2.ZERO
		if _variant == 1:
			sub_center = Vector2(-10.0, -7.0) if (i % 2 == 0) else Vector2(10.0, 7.0)

		_motes.append({
			"angle": randf() * TAU,
			"ang_speed": randf_range(3.2, 6.8) * (-1.0 if (_variant == 1 and i % 2 == 1) else 1.0),
			"radius": randf_range(4.0, 22.0),
			"rad_amp": randf_range(1.5, 5.5),
			"offset": Vector2(randf_range(-24.0, 24.0), randf_range(-14.0, 14.0)),
			"sub_center": sub_center,
			"phase": randf() * TAU,
			"fade_freq": randf_range(2.2, 4.8),
			"base_alpha": lerpf(0.85, 0.42, float(color_idx) / 3.0),
			"color": WIND_PALETTE[color_idx],
			"size": sizes[randi() % sizes.size()],
			"curl_phase": randf() * TAU,
		})


func _process(delta: float) -> void:
	_age += delta
	if _age >= _lifetime:
		queue_free()
		return

	var drift := Vector2.ZERO
	if _is_swirl:
		var perp := Vector2(-_dir.y, _dir.x)
		drift = perp * sin(_age * 2.8) * 14.0

	position += (_dir * _speed + drift) * delta
	queue_redraw()

	if _gust_target and randf() < 0.35:
		for tuft in get_tree().get_nodes_in_group("grass_tufts"):
			if tuft is GrassTuft and tuft.global_position.distance_squared_to(global_position) < 1400.0:
				tuft.gust_sway(_dir.x, _is_swirl)


func _draw() -> void:
	var global_fade := sin(PI * clampf(_age / _lifetime, 0.0, 1.0))

	for m in _motes:
		var shimmer := 0.15 + 0.85 * pow(sin(_age * float(m["fade_freq"]) + float(m["phase"])), 2.0)
		var alpha: float = global_fade * float(m["base_alpha"]) * shimmer
		if alpha <= 0.04:
			continue

		var pos := Vector2.ZERO
		if _variant <= 1:
			# Swirling vortex pixels (single eddy or twin eddies)
			var ang: float = float(m["angle"]) + _age * float(m["ang_speed"])
			var rad: float = float(m["radius"]) + sin(_age * 2.6 + float(m["phase"])) * float(m["rad_amp"])
			pos = Vector2(m["sub_center"]) + Vector2(cos(ang) * rad, sin(ang) * rad * 0.62)
		elif _variant == 2:
			# Curling breeze pixels with tight micro-loops
			var base_off: Vector2 = m["offset"]
			var curl := _age * float(m["ang_speed"]) + float(m["curl_phase"])
			pos = base_off + Vector2(cos(curl) * 7.0, sin(curl) * 4.5)
		else:
			# Scattered drifting gust pixels with gentle wave
			var base_off: Vector2 = m["offset"]
			var travel := fmod(_age * 16.0 + float(m["phase"]) * 4.0, 26.0) - 13.0
			pos = base_off + _dir * travel + Vector2(0.0, sin(_age * 4.0 + float(m["phase"])) * 4.0)

		var col: Color = m["color"]
		col.a = alpha
		var sz: Vector2 = m["size"]
		draw_rect(Rect2(floorf(pos.x), floorf(pos.y), sz.x, sz.y), col)
