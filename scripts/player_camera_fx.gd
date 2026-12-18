class_name PlayerCameraFX
extends RefCounted
## Handles player camera zoom/shake, shadow scaling, particles, floating widget positioning, and footsteps.

const BASE_SPRITE_Y: float = -4.0

var _camera: Camera2D
var _shadow_sprite: Sprite2D
var _dust_particles: CPUParticles2D
var _breath_particles: CPUParticles2D
var _dirt_particles: CPUParticles2D
var _stamina_bar: Node2D
var _sleep_bubble: Node2D

var target_zoom: float = 1.0
var bob_time: float = 0.0
var step_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.2
var _shake_strength: float = 0.0


func setup(refs: Dictionary) -> void:
	_camera = refs["camera"]
	_shadow_sprite = refs["shadow_sprite"]
	_dust_particles = refs["dust_particles"]
	_breath_particles = refs["breath_particles"]
	_dirt_particles = refs["dirt_particles"]
	_stamina_bar = refs["stamina_bar"]
	_sleep_bubble = refs["sleep_bubble"]


func adjust_zoom(delta_zoom: float, min_z: float, max_z: float) -> void:
	target_zoom = clampf(target_zoom + delta_zoom, min_z, max_z)


func trigger_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = strength
	_shake_duration = maxf(0.05, duration)
	_shake_timer = _shake_duration


func update_camera(delta: float) -> void:
	var zoom_blend := 1.0 - exp(-12.0 * delta)
	_camera.zoom = _camera.zoom.lerp(Vector2.ONE * target_zoom, zoom_blend)
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff := _shake_timer / _shake_duration
		var amp := _shake_strength * falloff
		_camera.offset = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))
	else:
		_camera.offset = Vector2.ZERO


func sync_vertical_visuals(anim_sprite: AnimatedSprite2D, z_height: float, ground_z: float) -> void:
	anim_sprite.position.y = BASE_SPRITE_Y - z_height
	var air_height := maxf(0.0, z_height - ground_z)
	_shadow_sprite.position.y = 2.0 - ground_z
	_shadow_sprite.visible = air_height > 0.5
	if _shadow_sprite.visible:
		_shadow_sprite.modulate.a = clampf(1.0 - air_height / 24.0, 0.45, 0.95)


func update_floating_widgets(anim_sprite: AnimatedSprite2D, z_height: float, lowered: bool, facing_away: bool) -> void:
	var face_sign := -1.0 if anim_sprite.flip_h else 1.0
	var crouch_or_sit_y := 2.0 if lowered else 0.0
	_breath_particles.position = Vector2(4.0 * face_sign, -5.0 - z_height + crouch_or_sit_y)
	_breath_particles.direction = Vector2(face_sign, -0.45)
	_breath_particles.z_index = -1 if facing_away else 4
	_sleep_bubble.position = Vector2(3.0 * face_sign, -4.5 - z_height + crouch_or_sit_y)
	_sleep_bubble.set_face_sign(face_sign)
	_sleep_bubble.z_index = -1 if facing_away else 6
	_dirt_particles.position = Vector2(0.0, -3.0 - z_height)
	_stamina_bar.position = Vector2(11.0, -14.0 - z_height + crouch_or_sit_y)


func set_particles(dust: bool, breath: bool, dirt: bool) -> void:
	_dust_particles.emitting = dust
	_breath_particles.emitting = breath
	_dirt_particles.emitting = dirt


func update_footsteps(delta: float, is_moving: bool, is_acting: bool, airborne: bool, is_running: bool, is_crouching: bool) -> void:
	if is_moving and not is_acting and not airborne:
		step_timer -= delta
		if step_timer <= 0.0:
			var step_vol := -3.0 if is_running else (-10.0 if is_crouching else -5.0)
			var step_jitter := 0.18 if is_running else 0.14
			AudioManager.play_sfx("step", step_jitter, step_vol)
			step_timer = 0.17 if is_running else (0.34 if is_crouching else 0.26)
	else:
		step_timer = 0.05
