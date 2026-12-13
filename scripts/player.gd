extends CharacterBody2D
## Top-down 8-directional player controller with smooth chest-pass hand swap,
## running/stamina with delayed trail bar, tired breath FX, cozy sitting with
## tool slung on back, idle->sit->sleep-bubbles->fall->wake/dust-off cycle,
## obstacle bonk while running, crouch-walk, hop, and rock climbing/teetering.

signal stamina_changed(current: float, max_value: float, exhausted: bool)
signal sit_state_changed(is_sitting: bool)

enum SpecialState {
	NONE,
	BONK_FALL,
	SLEEP_FALL,
	DUST_OFF,
}

enum FidgetState {
	NONE,
	STRETCH,
	FOOT_TAP,
	PLAY_TOOL,
}

const BASE_SPRITE_Y: float = -4.0
const BASE_TOOL_Y: float = -2.0
const CROUCH_TOOL_Y_OFFSET: float = 3.0
const DIR_NAMES := ["side", "down_side", "down", "down_side", "side", "up_side", "up", "up_side"]
const DIR_FLIP_H := [false, false, false, true, true, true, false, false]
const MASK_GROUND_WITH_ROCKS: int = 53
const MASK_PASS_ROCKS: int = 21
const ROCK_TOP_HEIGHT: float = 6.5
const ROCK_MOUNT_RADIUS: float = 11.0
const ROCK_DISMOUNT_RADIUS: float = 12.8
const ROCK_EDGE_TEETER_DIST: float = 5.5

@export var move_speed: float = 96.0
@export var run_speed_multiplier: float = 1.62
@export var crouch_speed_multiplier: float = 0.56
@export var exhausted_speed_multiplier: float = 0.78
@export var acceleration: float = 900.0
@export var friction: float = 1100.0
@export var max_stamina: float = 100.0
@export var stamina_drain_rate: float = 14.0
@export var jump_stamina_cost: float = 9.0
@export var action_stamina_cost: float = 6.0
@export var hit_stamina_cost: float = 4.0
@export var stamina_regen_delay: float = 0.85
@export var stamina_regen_idle: float = 12.0
@export var stamina_regen_move: float = 6.0
@export var stamina_regen_sit: float = 26.0
@export var exhausted_recover_threshold: float = 30.0
@export var idle_to_sit_delay: float = 60.0
@export var sit_to_sleep_delay: float = 10.0
@export var sleep_to_fall_delay: float = 7.0
@export var jump_velocity: float = 128.0
@export var jump_gravity: float = 580.0
@export var min_zoom: float = 0.75
@export var max_zoom: float = 2.0
@export var zoom_step: float = 0.15

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var shadow_sprite: Sprite2D = $Shadow
@onready var dust_particles: CPUParticles2D = $DustParticles
@onready var breath_particles: CPUParticles2D = $BreathParticles
@onready var dirt_particles: CPUParticles2D = $DirtParticles
@onready var stamina_bar: Node2D = $StaminaBar
@onready var sleep_bubble: Node2D = $SleepBubble
@onready var tool_pivot: Node2D = $ToolPivot
@onready var tool_sprite: Sprite2D = $ToolPivot/ToolSprite
@onready var hitbox: Area2D = $Hitbox
@onready var camera: Camera2D = $Camera2D

var is_reading_sign: bool = false
var _is_acting: bool = false
var _body_sector: int = 2 # 0=E, 1=SE, 2=S(down), 3=SW, 4=W, 5=NW, 6=N(up), 7=NE
var _hand_right: bool = true
var _hand_blend: float = 1.0 # +1.0 = right hand, -1.0 = left hand
var _equip_tuck: float = 0.0
var _current_tool_id: String = ""
var _bob_time: float = 0.0
var _step_timer: float = 0.0
var _target_zoom: float = 1.0
var _stamina: float = 100.0
var _is_exhausted: bool = false
var _regen_delay_timer: float = 0.0
var _is_crouching: bool = false
var _is_running: bool = false
var _is_sitting: bool = false
var _is_sleeping: bool = false
var _is_teetering: bool = false
var _special_state: int = SpecialState.NONE
var _special_timer: float = 0.0
var _dust_second_sfx_done: bool = false
var _fidget_state: int = FidgetState.NONE
var _fidget_timer: float = 0.0
var _fidget_idle_accum: float = 0.0
var _next_fidget_wait: float = 7.5
var _tool_toss_offset: float = 0.0
var _tool_toss_spin: float = 0.0
var _bonk_cooldown: float = 0.0
var _idle_timer: float = 0.0
var _sit_timer: float = 0.0
var _sleep_timer: float = 0.0
var _z_height: float = 0.0
var _z_velocity: float = 0.0
var _ground_z: float = 0.0
var _perched_rock: Harvestable = null
var _land_dust_timer: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.2
var _shake_strength: float = 0.0
var _hand_swap_tween: Tween
var _equip_tween: Tween
var _swing_tween: Tween
var _toss_tween: Tween


func _ready() -> void:
	add_to_group("player")
	motion_mode = MOTION_MODE_FLOATING
	_stamina = max_stamina
	anim_sprite.animation_finished.connect(_on_animation_finished)
	_apply_body_orientation()
	anim_sprite.play("idle_down")
	Inventory.selected_slot_changed.connect(_on_inventory_updated)
	Inventory.inventory_changed.connect(_on_inventory_updated)
	_refresh_equipped_tool(true)
	stamina_bar.set_stamina(_stamina, max_stamina, _is_exhausted)
	stamina_changed.emit(_stamina, max_stamina, _is_exhausted)
	sit_state_changed.emit(_is_sitting)


func _input(event: InputEvent) -> void:
	var has_user_activity := false
	if event is InputEventKey or event is InputEventMouseButton:
		has_user_activity = true
	elif event is InputEventMouseMotion and event.relative.length_squared() > 1.0:
		has_user_activity = true
	if has_user_activity:
		_idle_timer = 0.0
		if _is_sitting and not _is_sleeping:
			_sit_timer = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if Inventory.is_inventory_open or is_reading_sign or get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed and event.ctrl_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_zoom = clampf(_target_zoom + zoom_step, min_zoom, max_zoom)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_zoom = clampf(_target_zoom - zoom_step, min_zoom, max_zoom)
			return
	if _special_state == SpecialState.BONK_FALL:
		return
	if event.is_action_pressed("sit"):
		_idle_timer = 0.0
		_cancel_fidget()
		if _special_state != SpecialState.NONE:
			_cancel_special_wake_state()
		toggle_sit()
		return
	if event.is_action_pressed("jump"):
		_idle_timer = 0.0
		_cancel_fidget()
		if _special_state != SpecialState.NONE:
			_cancel_special_wake_state()
		if _can_jump():
			_start_jump()
		elif _is_exhausted and _z_height <= _ground_z + 0.1 and not _is_acting:
			stamina_bar.trigger_exhausted_flash()
		return
	if event.is_action_pressed("interact") and not _is_acting:
		_idle_timer = 0.0
		_cancel_fidget()
		if _special_state != SpecialState.NONE:
			_cancel_special_wake_state()
		if _is_exhausted:
			stamina_bar.trigger_exhausted_flash()
			return
		set_sitting(false)
		_start_action()


func toggle_sit() -> void:
	if Inventory.is_inventory_open or get_tree().paused or _is_acting:
		return
	if _z_height > _ground_z + 0.4 or _special_state != SpecialState.NONE:
		return
	if not _is_sitting and (_is_teetering or _is_on_rock_edge()):
		return
	set_sitting(not _is_sitting)


func set_sitting(active: bool) -> void:
	if active and (_z_height > _ground_z + 0.4 or _is_acting or _is_teetering or _is_on_rock_edge()):
		return
	if _is_sitting == active:
		return
	_is_sitting = active
	if _is_sitting:
		_is_crouching = false
		_is_running = false
		_is_teetering = false
		_is_sleeping = false
		_sit_timer = 0.0
		_sleep_timer = 0.0
		_regen_delay_timer = minf(_regen_delay_timer, 0.12)
	else:
		_set_sleeping(false)
		_sit_timer = 0.0
		_sleep_timer = 0.0
	_apply_body_orientation()
	sit_state_changed.emit(_is_sitting)


func _set_sleeping(active: bool) -> void:
	if _is_sleeping == active:
		return
	_is_sleeping = active
	_sleep_timer = 0.0
	sleep_bubble.set_sleeping(_is_sleeping)


func _cancel_special_wake_state() -> void:
	if _special_state == SpecialState.SLEEP_FALL or _special_state == SpecialState.DUST_OFF:
		_special_state = SpecialState.NONE
		_special_timer = 0.0
		_apply_body_orientation()


func _physics_process(delta: float) -> void:
	camera.zoom = camera.zoom.lerp(Vector2.ONE * _target_zoom, minf(1.0, delta * 12.0))
	_update_camera_shake(delta)
	if _land_dust_timer > 0.0:
		_land_dust_timer = maxf(0.0, _land_dust_timer - delta)
	if _bonk_cooldown > 0.0:
		_bonk_cooldown = maxf(0.0, _bonk_cooldown - delta)

	if Inventory.is_inventory_open or is_reading_sign:
		_update_rock_collision_mask()
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		move_and_slide()
		_update_jump_physics(delta)
		_is_running = false
		_is_crouching = false
		_is_teetering = false
		_special_state = SpecialState.NONE
		_idle_timer = 0.0
		set_sitting(false)
		_update_stamina(delta, false, false, false)
		dust_particles.emitting = false
		breath_particles.emitting = false
		dirt_particles.emitting = false
		_cancel_fidget()
		if not _is_acting and _z_height <= _ground_z + 0.4:
			_play_state_anim("idle")
		_update_rest_tool_pose(delta, false)
		_update_floating_widgets()
		return

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var wants_move := input_dir != Vector2.ZERO
	var airborne := _z_height > _ground_z + 0.4

	# Cancel wake/dust-off immediately on directional movement or crouch
	if _special_state != SpecialState.NONE:
		if (_special_state == SpecialState.SLEEP_FALL or _special_state == SpecialState.DUST_OFF) and (wants_move or Input.is_action_pressed("crouch")):
			_cancel_special_wake_state()
		else:
			_process_special_state(delta)
			return

	if wants_move or Input.is_action_pressed("crouch") or airborne or _is_acting:
		_idle_timer = 0.0
		_cancel_fidget()
		set_sitting(false)

	var wants_crouch := Input.is_action_pressed("crouch") and not airborne and not _is_acting and not _is_sitting
	_is_crouching = wants_crouch

	var wants_sprint := Input.is_action_pressed("sprint") and wants_move and not _is_crouching and not _is_sitting and not _is_acting
	if wants_sprint and _is_exhausted and Input.is_action_just_pressed("sprint"):
		stamina_bar.trigger_exhausted_flash()
	var wants_run := wants_sprint and not _is_exhausted and _stamina > 0.0
	_is_running = wants_run and not airborne

	var speed_scale := 1.0
	if _is_acting:
		speed_scale = 0.45
	elif _is_crouching:
		speed_scale = crouch_speed_multiplier
	elif wants_run:
		speed_scale = run_speed_multiplier
	elif _is_exhausted:
		speed_scale = exhausted_speed_multiplier

	_update_rock_collision_mask()
	if wants_move and not _is_sitting:
		velocity = velocity.move_toward(input_dir * move_speed * speed_scale, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	var pre_slide_vel := velocity
	move_and_slide()

	# Check face-first sprint collision into a tree or rock
	if _is_running and not airborne and _bonk_cooldown <= 0.0 and _check_sprint_bonk(pre_slide_vel, input_dir):
		return

	_update_jump_physics(delta)
	airborne = _z_height > _ground_z + 0.4

	if _is_sitting and _is_on_rock_edge():
		set_sitting(false)

	var is_moving := wants_move and not _is_sitting and velocity.length_squared() > 4.0
	_update_stamina(delta, _is_running and is_moving, not is_moving or _is_crouching, _is_sitting)

	var teeter_vec := _get_rock_edge_teeter_vector(is_moving, airborne)
	_is_teetering = teeter_vec != Vector2.ZERO
	if _is_teetering:
		_idle_timer = 0.0
		_body_sector = _vector_to_sector(teeter_vec)
		anim_sprite.flip_h = teeter_vec.x < 0.0
	else:
		_update_body_facing(wants_move, input_dir)

	_update_tool_hand_from_cursor()

	var is_tired_state := _is_exhausted or (not _is_sitting and not _is_running and _stamina < max_stamina * 0.25)

	# Idle -> auto-sit -> sleep (bubbles!) -> sleep fall -> wake & dust off!
	_update_idle_sleep_progression(delta, is_moving, airborne, is_tired_state)
	if _special_state != SpecialState.NONE:
		return

	_update_idle_fidgets(delta, is_moving, airborne, is_tired_state)

	dust_particles.emitting = (is_moving and not _is_acting and not _is_crouching and not airborne) or _land_dust_timer > 0.0
	breath_particles.emitting = (_is_exhausted or (is_tired_state and not is_moving)) and not _is_sleeping
	dirt_particles.emitting = false

	var bob_rate := 16.0 if _is_running else (8.5 if _is_crouching else (11.0 if is_moving else (2.4 if _is_sleeping else (2.8 if _is_sitting else 4.0))))
	_bob_time += delta * bob_rate

	if is_moving and not _is_acting and not airborne:
		_step_timer -= delta
		if _step_timer <= 0.0:
			var step_vol := -3.0 if _is_running else (-10.0 if _is_crouching else -5.0)
			var step_jitter := 0.18 if _is_running else 0.14
			AudioManager.play_sfx("step", step_jitter, step_vol)
			_step_timer = 0.17 if _is_running else (0.34 if _is_crouching else 0.26)
	else:
		_step_timer = 0.05

	if not _is_acting:
		_update_rest_tool_pose(delta, is_moving)
		var state := "idle"
		if airborne:
			state = "jump_up" if _z_velocity >= 0.0 else "jump_down"
		elif _is_sleeping:
			state = "sleep"
		elif _is_sitting:
			state = "sit"
		elif _is_teetering:
			state = "teeter"
		elif _is_crouching:
			state = "crouch_walk" if is_moving else "crouch_idle"
		elif _is_running and is_moving:
			state = "run"
		elif is_moving:
			state = "walk"
		elif is_tired_state:
			state = "tired"
		elif _fidget_state == FidgetState.STRETCH:
			state = "stretch"
		elif _fidget_state == FidgetState.FOOT_TAP:
			state = "foot_tap"
		elif _fidget_state == FidgetState.PLAY_TOOL:
			state = "play_tool"
		_play_state_anim(state)

	_update_floating_widgets()


func _check_sprint_bonk(pre_slide_vel: Vector2, input_dir: Vector2) -> bool:
	if pre_slide_vel.length() < move_speed * 1.1:
		return false
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		# Bonk em qualquer elemento colidível ao bater de frente durante o sprint
		if collider is Node2D and collider != self:
			var normal := col.get_normal()
			if input_dir.normalized().dot(-normal) > 0.55:
				_trigger_bonk(normal, input_dir.normalized(), collider as Node)
				return true
	return false


func _trigger_bonk(push_normal: Vector2, impact_dir: Vector2, hit_node: Node) -> void:
	_special_state = SpecialState.BONK_FALL
	_special_timer = 0.72
	_bonk_cooldown = 1.05
	_is_running = false
	_is_crouching = false
	_is_teetering = false
	_idle_timer = 0.0
	set_sitting(false)

	_body_sector = _vector_to_sector(impact_dir)
	_apply_body_orientation()
	velocity = push_normal * 105.0
	_z_velocity = 64.0
	_z_height = maxf(_z_height, _ground_z + 0.25)
	_land_dust_timer = 0.30
	dust_particles.emitting = true
	breath_particles.emitting = false
	_trigger_camera_shake(2.8, 0.22)
	AudioManager.play_sfx("bonk", 0.06, 3.0)
	if hit_node and is_instance_valid(hit_node):
		if hit_node is Harvestable:
			if hit_node.resource_kind == "tree":
				hit_node.rustle_leaves(6)
			else:
				hit_node.hit_particles.restart()
				hit_node.hit_particles.emitting = true
				hit_node._play_immune_clink(global_position)
	_play_state_anim("bonk")


func _trigger_camera_shake(strength: float, duration: float) -> void:
	_shake_strength = strength
	_shake_duration = maxf(0.05, duration)
	_shake_timer = _shake_duration


func _update_camera_shake(delta: float) -> void:
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff := _shake_timer / _shake_duration
		var amp := _shake_strength * falloff
		camera.offset = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))
	else:
		camera.offset = Vector2.ZERO


func _update_idle_sleep_progression(delta: float, is_moving: bool, airborne: bool, is_tired_state: bool) -> void:
	if is_moving or airborne or _is_crouching or _is_acting or _is_teetering:
		_idle_timer = 0.0
		return

	if not _is_sitting:
		if is_tired_state:
			_idle_timer = 0.0
			return
		_idle_timer += delta
		if _idle_timer >= idle_to_sit_delay:
			_idle_timer = 0.0
			set_sitting(true)
		return

	if not _is_sleeping:
		_sit_timer += delta
		if _sit_timer >= sit_to_sleep_delay:
			_set_sleeping(true)
	else:
		_sleep_timer += delta
		if _sleep_timer >= sleep_to_fall_delay:
			_trigger_sleep_fall()


func _trigger_sleep_fall() -> void:
	_set_sleeping(false)
	_is_sitting = false
	sit_state_changed.emit(false)
	_cancel_fidget()
	_special_state = SpecialState.SLEEP_FALL
	_special_timer = 0.85
	_idle_timer = 0.0
	var flop_sign := -1.0 if anim_sprite.flip_h else 1.0
	velocity = Vector2(flop_sign * 46.0, 12.0)
	_z_velocity = 58.0
	_z_height = maxf(_z_height, _ground_z + 0.2)
	_trigger_camera_shake(2.4, 0.20)
	AudioManager.play_sfx("bonk", 0.16, -2.5)
	AudioManager.play_sfx("land", 0.08, 2.0)
	_land_dust_timer = 0.30
	dust_particles.emitting = true
	dirt_particles.emitting = true
	breath_particles.emitting = false
	_apply_body_orientation()
	_play_state_anim("sleep_fall")


func _start_dust_off() -> void:
	_special_state = SpecialState.DUST_OFF
	_special_timer = 1.65
	_dust_second_sfx_done = false
	_land_dust_timer = 0.35
	dust_particles.emitting = true
	dirt_particles.emitting = true
	AudioManager.play_sfx("dust_off", 0.08, 0.5)
	_apply_body_orientation()
	_play_state_anim("dust_off")


func _process_special_state(delta: float) -> void:
	_update_rock_collision_mask()
	velocity = velocity.move_toward(Vector2.ZERO, friction * 0.75 * delta)
	move_and_slide()
	_update_jump_physics(delta)
	_update_stamina(delta, false, true, false)
	_bob_time += delta * 4.0
	_update_rest_tool_pose(delta, false)
	dust_particles.emitting = _land_dust_timer > 0.0
	breath_particles.emitting = false
	if _special_state == SpecialState.DUST_OFF:
		dirt_particles.emitting = _special_timer > 0.35
		if not _dust_second_sfx_done and _special_timer <= 0.82:
			_dust_second_sfx_done = true
			AudioManager.play_sfx("dust_off", 0.10, 0.5)
	elif _special_state == SpecialState.SLEEP_FALL:
		dirt_particles.emitting = _special_timer < 0.55
	else:
		dirt_particles.emitting = false
	_update_floating_widgets()

	_special_timer -= delta
	if _special_timer <= 0.0:
		if _special_state == SpecialState.BONK_FALL or _special_state == SpecialState.SLEEP_FALL:
			_start_dust_off()
		elif _special_state == SpecialState.DUST_OFF:
			_special_state = SpecialState.NONE
			dirt_particles.emitting = false
			_idle_timer = 0.0
			_apply_body_orientation()


func _update_idle_fidgets(delta: float, is_moving: bool, airborne: bool, is_tired_state: bool) -> void:
	if is_moving or airborne or _is_crouching or _is_sitting or _is_teetering or _is_acting or is_tired_state or _special_state != SpecialState.NONE:
		_cancel_fidget()
		return
	if _fidget_state != FidgetState.NONE:
		_fidget_timer -= delta
		if _fidget_timer <= 0.0:
			_fidget_state = FidgetState.NONE
			_tool_toss_offset = 0.0
			_tool_toss_spin = 0.0
			_fidget_idle_accum = 0.0
			_next_fidget_wait = randf_range(6.5, 11.5)
		return
	_fidget_idle_accum += delta
	if _fidget_idle_accum >= _next_fidget_wait:
		_fidget_idle_accum = 0.0
		var choices: Array[int] = [FidgetState.STRETCH, FidgetState.FOOT_TAP]
		if tool_sprite.visible:
			choices.append(FidgetState.PLAY_TOOL)
			choices.append(FidgetState.PLAY_TOOL) # extra chance to play with held item!
		var pick: int = choices[randi() % choices.size()]
		_start_fidget(pick)


func _start_fidget(kind: int) -> void:
	_fidget_state = kind
	if kind == FidgetState.STRETCH:
		_fidget_timer = 1.25
	elif kind == FidgetState.FOOT_TAP:
		_fidget_timer = 1.25
	elif kind == FidgetState.PLAY_TOOL:
		_fidget_timer = 0.85
		_play_tool_toss()


func _cancel_fidget() -> void:
	_fidget_idle_accum = 0.0
	if _fidget_state == FidgetState.NONE:
		return
	_fidget_state = FidgetState.NONE
	_fidget_timer = 0.0
	_tool_toss_offset = 0.0
	_tool_toss_spin = 0.0
	if _toss_tween:
		_toss_tween.kill()


func _play_tool_toss() -> void:
	if _toss_tween:
		_toss_tween.kill()
	_tool_toss_offset = 0.0
	_tool_toss_spin = 0.0
	var spin_dir := 1.0 if _hand_blend >= 0.0 else -1.0
	AudioManager.play_sfx("inv_move", 0.18, -7.0)
	_toss_tween = create_tween().set_parallel(true)
	_toss_tween.tween_property(self, "_tool_toss_offset", -12.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_toss_tween.tween_property(self, "_tool_toss_offset", 0.0, 0.30).set_delay(0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_toss_tween.tween_property(self, "_tool_toss_spin", TAU * spin_dir, 0.58).set_trans(Tween.TRANS_LINEAR)


func _is_on_rock_edge() -> bool:
	if _perched_rock == null or not is_instance_valid(_perched_rock) or _perched_rock._is_breaking:
		return false
	var edge_vec := (global_position + Vector2(0.0, 1.0)) - _perched_rock.global_position
	return edge_vec.length() >= ROCK_EDGE_TEETER_DIST


func _get_rock_edge_teeter_vector(is_moving: bool, airborne: bool) -> Vector2:
	if _perched_rock == null or is_moving or airborne or _is_sitting or _is_crouching or _is_acting:
		return Vector2.ZERO
	if not is_instance_valid(_perched_rock) or _perched_rock._is_breaking:
		return Vector2.ZERO
	var edge_vec := (global_position + Vector2(0.0, 1.0)) - _perched_rock.global_position
	if edge_vec.length() >= ROCK_EDGE_TEETER_DIST:
		return edge_vec
	return Vector2.ZERO


func _update_floating_widgets() -> void:
	var face_sign := -1.0 if anim_sprite.flip_h else 1.0
	var crouch_or_sit_y := 2.0 if (_is_sitting or _is_sleeping or _is_crouching) else 0.0
	breath_particles.position = Vector2(4.0 * face_sign, -5.0 - _z_height + crouch_or_sit_y)
	breath_particles.direction = Vector2(face_sign, -0.45)
	sleep_bubble.position = Vector2(3.0 * face_sign, -4.5 - _z_height + crouch_or_sit_y)
	sleep_bubble.set_face_sign(face_sign)
	dirt_particles.position = Vector2(0.0, -3.0 - _z_height)
	stamina_bar.position = Vector2(11.0, -14.0 - _z_height + crouch_or_sit_y)


func _update_rock_collision_mask() -> void:
	var can_pass_rocks := _z_height >= 3.2 or _perched_rock != null
	collision_mask = MASK_PASS_ROCKS if can_pass_rocks else MASK_GROUND_WITH_ROCKS


func _find_rock_under_player() -> Harvestable:
	var feet_pos := global_position + Vector2(0.0, 1.0)
	var limit := ROCK_DISMOUNT_RADIUS if _perched_rock != null else ROCK_MOUNT_RADIUS
	var best: Harvestable = null
	var best_d2 := limit * limit
	for node in get_tree().get_nodes_in_group("rocks"):
		var rock := node as Harvestable
		if not rock or not is_instance_valid(rock) or rock._is_breaking:
			continue
		var d2 := feet_pos.distance_squared_to(rock.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = rock
	return best


func _vector_to_sector(v: Vector2) -> int:
	return wrapi(int(roundi(v.angle() / (PI * 0.25))), 0, 8)


func _apply_body_orientation() -> void:
	anim_sprite.flip_h = DIR_FLIP_H[_body_sector]
	var dir_name: String = DIR_NAMES[_body_sector]
	var facing_away := dir_name == "up" or dir_name == "up_side"
	if _is_sitting or _special_state != SpecialState.NONE:
		tool_pivot.z_index = 1 if facing_away else -1
	else:
		tool_pivot.z_index = -1 if facing_away else 0


func _play_state_anim(state: String) -> void:
	var dir_name: String = DIR_NAMES[_body_sector]
	var target := "%s_%s" % [state, dir_name]
	if anim_sprite.animation != target:
		anim_sprite.play(target)


func _update_body_facing(wants_move: bool, input_dir: Vector2) -> void:
	if _is_acting or _is_sleeping:
		return
	var next_sector := _body_sector
	if wants_move and not _is_sitting:
		next_sector = _vector_to_sector(input_dir)
	else:
		var to_cursor := get_global_mouse_position() - global_position
		if to_cursor.length() > 14.0:
			next_sector = _vector_to_sector(to_cursor)
	if next_sector != _body_sector or anim_sprite.flip_h != DIR_FLIP_H[_body_sector]:
		_body_sector = next_sector
		_apply_body_orientation()


func _update_tool_hand_from_cursor() -> void:
	if _is_acting or _is_sitting or _special_state != SpecialState.NONE:
		return
	var dx := get_global_mouse_position().x - global_position.x
	if absf(dx) > 10.0:
		var next_right := dx >= 0.0
		if next_right != _hand_right:
			_start_hand_swap(next_right)


func _start_hand_swap(next_right: bool) -> void:
	_hand_right = next_right
	var target_blend := 1.0 if next_right else -1.0
	if _hand_swap_tween:
		_hand_swap_tween.kill()
	_hand_swap_tween = create_tween()
	_hand_swap_tween.tween_property(self, "_hand_blend", target_blend, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _update_rest_tool_pose(delta: float, is_moving: bool) -> void:
	var smooth := minf(1.0, delta * 18.0)
	if _is_sitting or _special_state != SpecialState.NONE:
		var dir_name_back: String = DIR_NAMES[_body_sector]
		var facing_away := dir_name_back == "up" or dir_name_back == "up_side"
		tool_pivot.z_index = 1 if facing_away else -1
		var bob_sit := sin(_bob_time) * 0.2
		var back_pos := Vector2(-_hand_blend * 1.5, BASE_TOOL_Y + 0.5 - _z_height + bob_sit)
		tool_pivot.position = tool_pivot.position.lerp(back_pos, smooth)
		tool_pivot.scale = Vector2.ONE
		tool_sprite.offset = tool_sprite.offset.lerp(Vector2(0.0, -3.5), smooth)
		var back_rot := -0.72 if _hand_blend >= 0.0 else 0.72
		tool_pivot.rotation = lerp_angle(tool_pivot.rotation, back_rot, minf(1.0, delta * 14.0))
		return

	var crouch_offset := CROUCH_TOOL_Y_OFFSET if _is_crouching else 0.0
	var center_arc := maxf(0.0, 1.0 - absf(_hand_blend))
	var dir_name: String = DIR_NAMES[_body_sector]
	var reach_x := 4.8 if dir_name == "side" else 4.5

	var target_x := _hand_blend * reach_x
	var bob_amp := 0.45 if _is_crouching else (0.75 if is_moving else 0.35)
	var bob_y := sin(_bob_time) * bob_amp
	var back_y := -0.8 if (dir_name == "up" or dir_name == "up_side") else 0.0
	var chest_pass_y := -center_arc * 1.4
	var equip_y := _equip_tuck * 3.5
	var target_y := BASE_TOOL_Y + crouch_offset - _z_height + bob_y + back_y + chest_pass_y + equip_y + _tool_toss_offset

	tool_pivot.position.x = lerpf(tool_pivot.position.x, target_x, smooth)
	if _fidget_state == FidgetState.PLAY_TOOL:
		tool_pivot.position.y = target_y
	else:
		tool_pivot.position.y = lerpf(tool_pivot.position.y, target_y, smooth)
	tool_pivot.scale = Vector2.ONE

	tool_sprite.offset = Vector2(_hand_blend * 4.5, -4.5)
	tool_sprite.flip_h = _hand_blend < 0.0

	if _fidget_state == FidgetState.PLAY_TOOL:
		tool_pivot.rotation = _hand_blend * 0.16 + _tool_toss_spin
	else:
		var sway := sin(_bob_time) * (0.14 if _is_running else (0.11 if is_moving else 0.04)) * absf(_hand_blend)
		var equip_rot := -_hand_blend * _equip_tuck * 0.55
		var rest_rot := _hand_blend * 0.16 + sway + equip_rot
		tool_pivot.rotation = lerp_angle(tool_pivot.rotation, rest_rot, minf(1.0, delta * 15.0))


func _can_jump() -> bool:
	return _z_height <= _ground_z + 0.1 and not _is_acting and not _is_exhausted and _stamina >= 4.0 and _special_state == SpecialState.NONE


func _start_jump() -> void:
	set_sitting(false)
	_is_crouching = false
	_is_teetering = false
	_idle_timer = 0.0
	_z_velocity = jump_velocity
	_z_height = _ground_z + 0.05
	_consume_stamina(jump_stamina_cost)
	_land_dust_timer = 0.08
	AudioManager.play_sfx("jump", 0.10, -4.0)


func _update_jump_physics(delta: float) -> void:
	var under_rock := _find_rock_under_player()
	if under_rock != null and (_perched_rock == under_rock or _z_height >= ROCK_TOP_HEIGHT - 2.0):
		_ground_z = ROCK_TOP_HEIGHT
		_perched_rock = under_rock
	else:
		_ground_z = 0.0
		_perched_rock = null

	if _z_height > _ground_z or _z_velocity > 0.0:
		_z_velocity -= jump_gravity * delta
		_z_height += _z_velocity * delta
		if _z_height <= _ground_z:
			_z_height = _ground_z
			_z_velocity = 0.0
			_land_dust_timer = 0.16
			AudioManager.play_sfx("land", 0.12, -4.0)

	anim_sprite.position.y = BASE_SPRITE_Y - _z_height
	var air_height := maxf(0.0, _z_height - _ground_z)
	shadow_sprite.position.y = 2.0 - _ground_z
	shadow_sprite.visible = air_height > 0.5
	if shadow_sprite.visible:
		shadow_sprite.modulate.a = clampf(1.0 - air_height / 24.0, 0.45, 0.95)
	z_index = 2 if (_perched_rock != null or (_z_height >= 3.2 and under_rock != null)) else 0


func _consume_stamina(amount: float) -> void:
	var prev_stamina := _stamina
	var prev_exhausted := _is_exhausted
	_stamina = maxf(0.0, _stamina - amount)
	_regen_delay_timer = stamina_regen_delay
	if _stamina <= 0.0:
		_is_exhausted = true
	if not is_equal_approx(prev_stamina, _stamina) or prev_exhausted != _is_exhausted:
		stamina_bar.set_stamina(_stamina, max_stamina, _is_exhausted)
		stamina_changed.emit(_stamina, max_stamina, _is_exhausted)


func _update_stamina(delta: float, draining: bool, fast_regen: bool, sitting_regen: bool) -> void:
	var prev_stamina := _stamina
	var prev_exhausted := _is_exhausted
	if draining:
		_stamina = maxf(0.0, _stamina - stamina_drain_rate * delta)
		_regen_delay_timer = stamina_regen_delay
		if _stamina <= 0.0:
			_is_exhausted = true
	elif _regen_delay_timer > 0.0:
		_regen_delay_timer = maxf(0.0, _regen_delay_timer - delta)
	elif _stamina < max_stamina:
		var rate := stamina_regen_sit if sitting_regen else (stamina_regen_idle if fast_regen else stamina_regen_move)
		_stamina = minf(max_stamina, _stamina + rate * delta)
		if _is_exhausted and _stamina >= exhausted_recover_threshold:
			_is_exhausted = false
	if not is_equal_approx(prev_stamina, _stamina) or prev_exhausted != _is_exhausted:
		stamina_bar.set_stamina(_stamina, max_stamina, _is_exhausted)
		stamina_changed.emit(_stamina, max_stamina, _is_exhausted)


func _start_action() -> void:
	_is_acting = true
	_is_teetering = false
	_consume_stamina(action_stamina_cost)
	var to_cursor := get_global_mouse_position() - global_position
	var aim_dir := to_cursor.normalized() if to_cursor.length_squared() > 1.0 else (Vector2.RIGHT if _hand_right else Vector2.LEFT)

	_body_sector = _vector_to_sector(aim_dir)
	_apply_body_orientation()

	if absf(to_cursor.x) > 1.0:
		_hand_right = to_cursor.x >= 0.0
	if _hand_swap_tween:
		_hand_swap_tween.kill()
	_hand_blend = 1.0 if _hand_right else -1.0

	hitbox.rotation = aim_dir.angle()
	anim_sprite.scale = Vector2.ONE
	_play_state_anim("action")
	_play_tool_swing(aim_dir)
	_apply_hit_on_impact()


func _apply_hit_on_impact() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var equipped := Inventory.get_equipped_item()
	var hit_any := false
	for body in hitbox.get_overlapping_bodies():
		if body is Harvestable:
			body.take_hit(equipped, global_position)
			hit_any = true
	if hit_any:
		_consume_stamina(hit_stamina_cost)


func _play_tool_swing(aim_dir: Vector2) -> void:
	if not tool_sprite.visible:
		return
	if _swing_tween:
		_swing_tween.kill()

	tool_sprite.offset = Vector2(_hand_blend * 4.5, -4.5)
	tool_sprite.flip_h = not _hand_right
	tool_pivot.position = Vector2(4.8 if _hand_right else -4.8, BASE_TOOL_Y - _z_height)
	tool_pivot.scale = Vector2.ONE

	var aim_angle := aim_dir.angle()
	var target_rot := wrapf((aim_angle + PI * 0.25) if _hand_right else (aim_angle + PI * 0.75), -PI, PI)
	var windup_rot := target_rot + (-0.75 if _hand_right else 0.75)
	var strike_rot := target_rot + (0.95 if _hand_right else -0.95)
	var base_rest := 0.16 * _hand_blend
	var rest_rot := strike_rot + angle_difference(strike_rot, base_rest)

	tool_pivot.rotation = wrapf(tool_pivot.rotation, -PI, PI)
	_swing_tween = create_tween()
	_swing_tween.tween_property(tool_pivot, "rotation", windup_rot, 0.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing_tween.tween_property(tool_pivot, "rotation", strike_rot, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_swing_tween.tween_property(tool_pivot, "rotation", rest_rot, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_animation_finished() -> void:
	if String(anim_sprite.animation).begins_with("action_"):
		_is_acting = false


func _on_inventory_updated(_arg: Variant = null) -> void:
	_refresh_equipped_tool(false)


func _refresh_equipped_tool(instant: bool) -> void:
	var item := Inventory.get_equipped_item()
	var next_id := item.id if (item and item.is_tool and item.icon) else ""
	if not instant and next_id == _current_tool_id:
		return
	var had_tool := _current_tool_id != ""
	_current_tool_id = next_id

	if _equip_tween:
		_equip_tween.kill()

	if instant:
		_equip_tuck = 0.0
		if next_id != "":
			tool_sprite.texture = item.icon
			tool_sprite.visible = true
		else:
			tool_sprite.visible = false
		return

	if next_id == "":
		_equip_tween = create_tween()
		_equip_tween.tween_property(self, "_equip_tuck", 1.0, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_equip_tween.tween_callback(func() -> void:
			tool_sprite.visible = false
			_equip_tuck = 0.0
		)
	else:
		_equip_tween = create_tween()
		if had_tool:
			_equip_tween.tween_property(self, "_equip_tuck", 1.0, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		else:
			_equip_tuck = 1.0
		_equip_tween.tween_callback(func() -> void:
			tool_sprite.texture = item.icon
			tool_sprite.visible = true
		)
		_equip_tween.tween_property(self, "_equip_tuck", 0.0, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
