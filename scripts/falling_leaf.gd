class_name FallingLeaf
extends Sprite2D
## Leaf particle that drops from trees, rides straight wind gusts, or orbits inside wind swirls.

const LEAF_TEX := preload("res://assets/sprites/falling_leaf.png")

var _vel: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _lifetime: float = 1.8
var _sway_amp: float = 14.0
var _sway_freq: float = 4.5
var _phase: float = 0.0
var _spin_speed: float = 1.6
var _wind_mode: bool = false

var _swirl_host: Node2D = null
var _orbit_radius: float = 10.0
var _orbit_angle: float = 0.0
var _orbit_speed: float = 5.5
var _custom_texture: Texture2D = null


func setup_drop(start_pos: Vector2, p_texture: Texture2D = null) -> void:
	position = start_pos
	_custom_texture = p_texture
	_wind_mode = false
	_lifetime = randf_range(1.5, 2.2)
	_vel = Vector2(randf_range(-8.0, 8.0), randf_range(12.0, 20.0))
	_sway_amp = randf_range(10.0, 18.0)
	_sway_freq = randf_range(4.0, 6.0)


func setup_wind(start_pos: Vector2, wind_dir: Vector2, speed: float, duration: float = 4.5) -> void:
	position = start_pos
	_wind_mode = true
	_lifetime = duration * randf_range(0.92, 1.08)
	_vel = wind_dir.normalized() * speed * randf_range(0.92, 1.08)
	_sway_amp = randf_range(8.0, 16.0)
	_sway_freq = randf_range(5.0, 8.0)


func setup_swirl(swirl_host: Node2D, radius: float, start_angle: float, duration: float) -> void:
	_swirl_host = swirl_host
	_orbit_radius = radius
	_orbit_angle = start_angle
	_orbit_speed = randf_range(4.5, 7.2)
	_lifetime = duration
	position = swirl_host.position + Vector2.from_angle(start_angle) * radius


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texture = _custom_texture if _custom_texture != null else LEAF_TEX
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 25
	_phase = randf() * TAU
	_spin_speed = randf_range(-3.5, 3.5)
	var tints := [
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.85, 1.0, 0.78, 1.0),
		Color(1.0, 0.94, 0.65, 1.0),
	]
	modulate = tints[randi() % tints.size()]
	scale = Vector2.ONE * randf_range(0.8, 1.1)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _lifetime:
		queue_free()
		return

	if _swirl_host and is_instance_valid(_swirl_host):
		_orbit_angle += _orbit_speed * delta
		var r := _orbit_radius + sin(_age * 3.5 + _phase) * 3.0
		var v_bob := sin(_age * 5.0 + _phase) * 4.0
		position = _swirl_host.position + Vector2(cos(_orbit_angle) * r, sin(_orbit_angle) * r * 0.65 + v_bob)
	elif _wind_mode:
		var perp := Vector2(-_vel.y, _vel.x).normalized()
		position += (_vel + perp * sin(_age * _sway_freq + _phase) * _sway_amp) * delta
	else:
		position.x += (_vel.x + sin(_age * _sway_freq + _phase) * _sway_amp) * delta
		position.y += _vel.y * delta

	rotation += _spin_speed * delta
	var fade_start := _lifetime * 0.7
	if _age > fade_start:
		modulate.a = clampf(1.0 - (_age - fade_start) / (_lifetime - fade_start), 0.0, 1.0)
