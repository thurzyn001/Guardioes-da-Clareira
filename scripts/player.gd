extends CharacterBody2D
## Top-down 8-directional player controller orchestrating movement, stamina,
## tools, animations/states, and camera/particle effects via modular components.

signal stamina_changed(current: float, max_value: float, exhausted: bool)
signal sit_state_changed(is_sitting: bool)

const StaminaComp := preload("res://scripts/player_stamina.gd")
const MovementComp := preload("res://scripts/player_movement.gd")
const ToolCtrlComp := preload("res://scripts/player_tool_controller.gd")
const AnimatorComp := preload("res://scripts/player_animator.gd")
const CameraFXComp := preload("res://scripts/player_camera_fx.gd")
const BackpackRummageComp := preload("res://scripts/player_backpack_rummage.gd")
const BackVisualsComp := preload("res://scripts/player_back_visuals.gd")
const PlacementGridScript := preload("res://scripts/placement_grid.gd")
const WorldChestScript := preload("res://scripts/world_chest.gd")

const SpecialState := AnimatorComp.SpecialState
const FidgetState := AnimatorComp.FidgetState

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
var is_in_cutscene: bool = false
var is_using_chest: bool = false
var _is_acting: bool = false
var _is_crouching: bool = false
var _is_running: bool = false
var _is_sitting: bool = false
var _is_sleeping: bool = false
var _is_teetering: bool = false
var _water_fear_cooldown: float = 0.0
var _water_fear_timer: float = 0.0
var _water_fear_tween: Tween = null
var _mp_sync_timer: float = 0.0

var _stamina_ctrl := StaminaComp.new()
var _movement := MovementComp.new()
var _tools := ToolCtrlComp.new()
var _anim := AnimatorComp.new()
var _fx := CameraFXComp.new()
var _rummage := BackpackRummageComp.new()
var _back_visuals := BackVisualsComp.new()
var _placement_grid: PlacementGrid


func _ready() -> void:
	add_to_group("player")
	add_to_group("players")
	motion_mode = MOTION_MODE_FLOATING

	_stamina_ctrl.setup(max_stamina)
	hitbox.collision_mask |= 16 | 64
	var offhand_pivot := get_node_or_null("OffHandPivot") as Node2D
	var offhand_sprite := get_node_or_null("OffHandPivot/OffHandSprite") as Sprite2D
	_tools.setup(self, tool_pivot, tool_sprite, hitbox, offhand_pivot, offhand_sprite)
	_rummage.setup(self, anim_sprite, tool_pivot, _tools.get_offhand_pivot())
	_back_visuals.setup(self, anim_sprite)
	_placement_grid = PlacementGridScript.new()
	_placement_grid.setup(self)
	add_child(_placement_grid)
	_fx.setup({
		"camera": camera,
		"shadow_sprite": shadow_sprite,
		"dust_particles": dust_particles,
		"breath_particles": breath_particles,
		"dirt_particles": dirt_particles,
		"stamina_bar": stamina_bar,
		"sleep_bubble": sleep_bubble,
	})

	anim_sprite.animation_finished.connect(_on_animation_finished)
	_apply_body_orientation()
	anim_sprite.play("idle_down")
	Inventory.selected_slot_changed.connect(_on_inventory_updated)
	Inventory.inventory_changed.connect(_on_inventory_updated)
	Inventory.equipment_changed.connect(_on_equipment_updated)
	_tools.refresh_equipped_tool(Inventory.get_equipped_item(), true)
	_tools.refresh_offhand_item(Inventory.get_equipment_item_data("off_hand"), true)
	_update_back_visuals(0.0, false)
	_sync_stamina_ui()
	sit_state_changed.emit(_is_sitting)


func _exit_tree() -> void:
	if Inventory.selected_slot_changed.is_connected(_on_inventory_updated):
		Inventory.selected_slot_changed.disconnect(_on_inventory_updated)
	if Inventory.inventory_changed.is_connected(_on_inventory_updated):
		Inventory.inventory_changed.disconnect(_on_inventory_updated)
	if Inventory.equipment_changed.is_connected(_on_equipment_updated):
		Inventory.equipment_changed.disconnect(_on_equipment_updated)


func _input(event: InputEvent) -> void:
	var has_user_activity := false
	if event is InputEventKey or event is InputEventMouseButton:
		has_user_activity = true
	elif event is InputEventMouseMotion and event.relative.length_squared() > 1.0:
		has_user_activity = true
	if has_user_activity:
		_anim.idle_timer = 0.0
		if _is_sitting and not _is_sleeping:
			_anim.sit_timer = 0.0


func _unhandled_input(event: InputEvent) -> void:
	var mp_blocked := MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()
	if Inventory.is_inventory_open or is_reading_sign or is_in_cutscene or is_using_chest or mp_blocked or get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed and event.ctrl_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_fx.adjust_zoom(zoom_step, min_zoom, max_zoom)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_fx.adjust_zoom(-zoom_step, min_zoom, max_zoom)
			return
	if _anim.special_state == SpecialState.BONK_FALL:
		return
	if event.is_action_pressed("sit"):
		_anim.idle_timer = 0.0
		_cancel_fidget()
		if _anim.special_state != SpecialState.NONE:
			_cancel_special_wake_state()
		toggle_sit()
		return
	if event.is_action_pressed("jump"):
		_anim.idle_timer = 0.0
		_cancel_fidget()
		if _anim.special_state != SpecialState.NONE:
			_cancel_special_wake_state()
		if _can_jump():
			_start_jump()
		elif _stamina_ctrl.is_exhausted and _movement.is_grounded_tight() and not _is_acting:
			stamina_bar.trigger_exhausted_flash()
		return
	if event.is_action_pressed("interact") and not _is_acting:
		_anim.idle_timer = 0.0
		_cancel_fidget()
		if _anim.special_state != SpecialState.NONE:
			_cancel_special_wake_state()
		if _stamina_ctrl.is_exhausted:
			stamina_bar.trigger_exhausted_flash()
			return
		set_sitting(false)
		var equipped := Inventory.get_equipped_item()
		if equipped != null and not equipped.placeable_kind.is_empty():
			var target_pos := get_global_mouse_position() if event is InputEventMouseButton else (global_position + Vector2(0.0, 22.0))
			if equipped.placeable_kind == "chest":
				if MultiplayerManager and MultiplayerManager.is_multiplayer_active():
					var snapped := PlacementGridScript.snap_to_cell_center(target_pos)
					var world_objs := get_parent().get_node_or_null("WorldObjects") as Node2D
					if world_objs == null:
						world_objs = get_parent() as Node2D
					if world_objs and PlacementGridScript.can_place_at(world_objs, self, snapped, "chest"):
						MultiplayerManager.request_place_chest(snapped, Inventory.selected_hotbar_index)
					else:
						AudioManager.play_sfx("clink_immune", 0.08, -8.0)
				elif try_place_equipped_chest(target_pos) == null:
					AudioManager.play_sfx("clink_immune", 0.08, -8.0)
			get_viewport().set_input_as_handled()
			return
		_start_action()


func try_place_equipped_chest(target_pos: Vector2) -> Node2D:
	var equipped := Inventory.get_equipped_item()
	if equipped == null or equipped.placeable_kind != "chest":
		return null
	var world_objs := get_parent().get_node_or_null("WorldObjects") as Node2D
	if world_objs == null:
		world_objs = get_parent() as Node2D
	var placed: Node2D = WorldChestScript.try_place_at(world_objs, self, target_pos)
	if placed != null:
		Inventory.remove_from_slot(Inventory.selected_hotbar_index, 1)
	return placed


func toggle_sit() -> void:
	var mp_blocked := MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()
	if Inventory.is_inventory_open or get_tree().paused or mp_blocked or _is_acting:
		return
	if _movement.is_airborne() or _anim.special_state != SpecialState.NONE:
		return
	if not _is_sitting and (_is_teetering or _movement.is_on_rock_edge(self)):
		return
	set_sitting(not _is_sitting)


func set_sitting(active: bool) -> void:
	if active and (_movement.is_airborne() or _is_acting or _is_teetering or _movement.is_on_rock_edge(self)):
		return
	if _is_sitting == active:
		return
	_is_sitting = active
	if _is_sitting:
		_is_crouching = false
		_is_running = false
		_is_teetering = false
		_is_sleeping = false
		_anim.sit_timer = 0.0
		_anim.sleep_timer = 0.0
		_stamina_ctrl.regen_delay_timer = minf(_stamina_ctrl.regen_delay_timer, 0.12)
	else:
		_set_sleeping(false)
		_anim.sit_timer = 0.0
		_anim.sleep_timer = 0.0
	_apply_body_orientation()
	sit_state_changed.emit(_is_sitting)


func _set_sleeping(active: bool) -> void:
	if _is_sleeping == active:
		return
	_is_sleeping = active
	_anim.sleep_timer = 0.0
	sleep_bubble.set_sleeping(_is_sleeping)


func _cancel_special_wake_state() -> void:
	if _anim.special_state == SpecialState.SLEEP_FALL or _anim.special_state == SpecialState.DUST_OFF:
		_anim.special_state = SpecialState.NONE
		_anim.special_timer = 0.0
		_apply_body_orientation()


func _physics_process(delta: float) -> void:
	_fx.update_camera(delta)
	_movement.tick_timers(delta)
	if _water_fear_cooldown > 0.0:
		_water_fear_cooldown = maxf(0.0, _water_fear_cooldown - delta)
	if _water_fear_timer > 0.0:
		_water_fear_timer = maxf(0.0, _water_fear_timer - delta)

	if _is_acting:
		_anim.action_timer -= delta
		_tools.sync_swing_height(_movement.z_height)
		if _anim.action_timer <= 0.0:
			_is_acting = false

	var mp_menu_open := MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()
	if Inventory.is_inventory_open or is_reading_sign or is_in_cutscene or is_using_chest or mp_menu_open:
		collision_mask = _movement.get_collision_mask()
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
		move_and_slide()
		_update_jump_physics(delta)
		_is_running = false
		_is_crouching = false
		_is_teetering = false
		_anim.special_state = SpecialState.NONE
		_anim.idle_timer = 0.0
		set_sitting(false)
		_update_stamina(delta, false, false, false)
		if not is_in_cutscene:
			_fx.set_particles(false, false, false)
		_cancel_fidget()
		var rummaging := (
			Inventory.is_inventory_open
			and Inventory.has_backpack_equipped()
			and not is_in_cutscene
			and not is_reading_sign
			and not is_using_chest
			and not mp_menu_open
			and not _movement.is_airborne()
		)
		_rummage.update(delta, rummaging, _anim.get_dir_name(), anim_sprite.flip_h)
		if not rummaging and not is_in_cutscene and not _is_acting and not _movement.is_airborne():
			_anim.play_state_anim(anim_sprite, "idle")
		_update_rest_tool_pose(delta, false)
		_update_back_visuals(delta, false, rummaging, is_in_cutscene and String(anim_sprite.animation).begins_with("sleep_"))
		_update_floating_widgets()
		_tick_multiplayer_sync(delta, false, rummaging)
		return

	_rummage.update(delta, false, _anim.get_dir_name(), anim_sprite.flip_h)

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var wants_move := input_dir != Vector2.ZERO
	var airborne := _movement.is_airborne()

	# Cancel wake/dust-off immediately on directional movement or crouch
	if _anim.special_state != SpecialState.NONE:
		if (_anim.special_state == SpecialState.SLEEP_FALL or _anim.special_state == SpecialState.DUST_OFF) and (wants_move or Input.is_action_pressed("crouch")):
			_cancel_special_wake_state()
		else:
			_process_special_state(delta)
			return

	if wants_move or Input.is_action_pressed("crouch") or airborne or _is_acting:
		_anim.idle_timer = 0.0
		_cancel_fidget()
		set_sitting(false)

	var wants_crouch := Input.is_action_pressed("crouch") and not airborne and not _is_acting and not _is_sitting
	_is_crouching = wants_crouch

	var wants_sprint := Input.is_action_pressed("sprint") and wants_move and not _is_crouching and not _is_sitting and not _is_acting
	if wants_sprint and _stamina_ctrl.is_exhausted and Input.is_action_just_pressed("sprint"):
		stamina_bar.trigger_exhausted_flash()
	var wants_run := wants_sprint and not _stamina_ctrl.is_exhausted and _stamina_ctrl.current > 0.0
	_is_running = wants_run and not airborne

	var speed_scale := 1.0
	if _is_acting:
		speed_scale = 0.45
	elif _is_crouching:
		speed_scale = crouch_speed_multiplier
	elif wants_run:
		speed_scale = run_speed_multiplier
	elif _stamina_ctrl.is_exhausted:
		speed_scale = exhausted_speed_multiplier

	collision_mask = _movement.get_collision_mask()
	if wants_move and not _is_sitting:
		velocity = velocity.move_toward(input_dir * move_speed * speed_scale, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	var pre_slide_vel := velocity
	move_and_slide()

	# Stepping/running into ocean water triggers a timid recoil & swim warning instead of a wall bonk
	if wants_move and not airborne and _water_fear_cooldown <= 0.0:
		var water_normal := _movement.check_water_edge_contact(self, input_dir)
		if water_normal != Vector2.ZERO:
			_trigger_water_fear(water_normal, input_dir.normalized())

	# Check face-first sprint collision into any solid obstacle (water barriers are excluded)
	if _is_running and not airborne and _movement.bonk_cooldown <= 0.0 and _water_fear_timer <= 0.0:
		var bonk := _movement.check_sprint_bonk(self, pre_slide_vel, input_dir, move_speed * 1.1)
		if not bonk.is_empty():
			_trigger_bonk(bonk["normal"], input_dir.normalized(), bonk["collider"] as Node)
			return

	_update_jump_physics(delta)
	airborne = _movement.is_airborne()

	if _is_sitting and _movement.is_on_rock_edge(self):
		set_sitting(false)

	var is_moving := wants_move and not _is_sitting and velocity.length_squared() > 4.0
	_update_stamina(delta, _is_running and is_moving, not is_moving or _is_crouching, _is_sitting)

	var teeter_vec := _movement.get_rock_edge_teeter_vector(self, is_moving or _is_sitting or _is_crouching or _is_acting)
	_is_teetering = teeter_vec != Vector2.ZERO
	if _is_teetering:
		_anim.idle_timer = 0.0
		_anim.body_sector = _anim.vector_to_sector(teeter_vec)
		_apply_body_orientation()
	else:
		_anim.update_facing(
			anim_sprite,
			_tools,
			wants_move,
			input_dir,
			global_position,
			get_global_mouse_position(),
			_is_sitting,
			_is_acting or _is_sleeping
		)

	_tools.update_hand_from_cursor(global_position, get_global_mouse_position(), _is_acting or _is_sitting or _anim.special_state != SpecialState.NONE)

	var is_tired_state := _stamina_ctrl.is_tired(_is_sitting, _is_running)

	# Idle -> auto-sit -> sleep (bubbles!) -> sleep fall -> wake & dust off!
	_update_idle_sleep_progression(delta, is_moving, airborne, is_tired_state)
	if _anim.special_state != SpecialState.NONE:
		return

	var fidget_blocked := is_moving or airborne or _is_crouching or _is_sitting or _is_teetering or _is_acting or is_tired_state
	_anim.update_fidgets(delta, fidget_blocked, _tools)

	var emit_dust := (is_moving and not _is_acting and not _is_crouching and not airborne) or _movement.land_dust_timer > 0.0
	var emit_breath := (_stamina_ctrl.is_exhausted or (is_tired_state and not is_moving)) and not _is_sleeping
	_fx.set_particles(emit_dust, emit_breath, false)

	var bob_rate := 16.0 if _is_running else (8.5 if _is_crouching else (11.0 if is_moving else (2.4 if _is_sleeping else (2.8 if _is_sitting else 4.0))))
	_fx.bob_time += delta * bob_rate
	_fx.update_footsteps(delta, is_moving, _is_acting, airborne, _is_running, _is_crouching)

	if not _is_acting:
		_update_rest_tool_pose(delta, is_moving)
		var state := _anim.resolve_locomotion_state({
			"airborne": airborne,
			"z_velocity": _movement.z_velocity,
			"is_sleeping": _is_sleeping,
			"is_sitting": _is_sitting,
			"is_teetering": _is_teetering,
			"is_crouching": _is_crouching,
			"is_moving": is_moving,
			"is_running": _is_running,
			"is_tired": is_tired_state,
		})
		_anim.play_state_anim(anim_sprite, state)

	_update_back_visuals(delta, is_moving)
	_update_floating_widgets()
	_tick_multiplayer_sync(delta, is_moving, false)


func _trigger_bonk(push_normal: Vector2, impact_dir: Vector2, hit_node: Node) -> void:
	_cancel_fidget()
	_is_acting = false
	_anim.action_timer = 0.0
	_anim.special_state = SpecialState.BONK_FALL
	_anim.special_timer = 0.72
	_movement.bonk_cooldown = 1.05
	_is_running = false
	_is_crouching = false
	_is_teetering = false
	_anim.idle_timer = 0.0
	set_sitting(false)

	_anim.body_sector = _anim.vector_to_sector(impact_dir)
	_apply_body_orientation()
	velocity = push_normal * 105.0
	_movement.z_velocity = 64.0
	_movement.z_height = maxf(_movement.z_height, _movement.ground_z + 0.25)
	_movement.land_dust_timer = 0.30
	_fx.set_particles(true, false, false)
	_fx.trigger_camera_shake(2.8, 0.22)
	AudioManager.play_sfx("bonk", 0.06, 3.0)
	if hit_node and is_instance_valid(hit_node) and hit_node is Harvestable:
		if hit_node.resource_kind == "tree":
			hit_node.rustle_leaves(6)
		else:
			hit_node.hit_particles.restart()
			hit_node.hit_particles.emitting = true
			hit_node._play_immune_clink(global_position)
	_anim.play_state_anim(anim_sprite, "bonk", true)


func _trigger_water_fear(push_normal: Vector2, approach_dir: Vector2) -> void:
	_cancel_fidget()
	_is_running = false
	_water_fear_cooldown = 1.65
	_water_fear_timer = 0.36
	_anim.idle_timer = 0.0

	# Face the water briefly while hopping timidly backwards with a nervous shiver
	_anim.body_sector = _anim.vector_to_sector(approach_dir)
	_apply_body_orientation()
	velocity = push_normal * 78.0
	_movement.z_velocity = 54.0
	_movement.z_height = maxf(_movement.z_height, _movement.ground_z + 0.15)
	AudioManager.play_sfx("water_splash", 0.14, -9.0)

	if _water_fear_tween and _water_fear_tween.is_running():
		_water_fear_tween.kill()
	if is_inside_tree():
		_water_fear_tween = create_tween()
		_water_fear_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		_water_fear_tween.tween_property(anim_sprite, "scale", Vector2(0.88, 1.14), 0.06)
		_water_fear_tween.tween_property(anim_sprite, "rotation", -0.11, 0.05)
		_water_fear_tween.tween_property(anim_sprite, "rotation", 0.11, 0.06)
		_water_fear_tween.tween_property(anim_sprite, "rotation", -0.06, 0.05)
		_water_fear_tween.tween_property(anim_sprite, "rotation", 0.0, 0.06)
		_water_fear_tween.parallel().tween_property(anim_sprite, "scale", Vector2.ONE, 0.08)

	var tree := get_tree()
	if tree:
		var beach := tree.get_first_node_in_group("south_beach_border")
		if beach and beach.has_method("show_water_fear_warning"):
			beach.call("show_water_fear_warning", global_position)


func _update_idle_sleep_progression(delta: float, is_moving: bool, airborne: bool, is_tired_state: bool) -> void:
	if is_moving or airborne or _is_crouching or _is_acting or _is_teetering:
		_anim.idle_timer = 0.0
		return

	if not _is_sitting:
		if is_tired_state:
			_anim.idle_timer = 0.0
			return
		_anim.idle_timer += delta
		if _anim.idle_timer >= idle_to_sit_delay:
			_anim.idle_timer = 0.0
			set_sitting(true)
		return

	if not _is_sleeping:
		_anim.sit_timer += delta
		if _anim.sit_timer >= sit_to_sleep_delay:
			_set_sleeping(true)
	else:
		_anim.sleep_timer += delta
		if _anim.sleep_timer >= sleep_to_fall_delay:
			_trigger_sleep_fall()


func _trigger_sleep_fall() -> void:
	_set_sleeping(false)
	_is_sitting = false
	sit_state_changed.emit(false)
	_cancel_fidget()
	_anim.special_state = SpecialState.SLEEP_FALL
	_anim.special_timer = 0.85
	_anim.idle_timer = 0.0
	var flop_sign := -1.0 if anim_sprite.flip_h else 1.0
	velocity = Vector2(flop_sign * 46.0, 12.0)
	_movement.z_velocity = 58.0
	_movement.z_height = maxf(_movement.z_height, _movement.ground_z + 0.2)
	_fx.trigger_camera_shake(2.4, 0.20)
	AudioManager.play_sfx("bonk", 0.16, -2.5)
	AudioManager.play_sfx("land", 0.08, 2.0)
	_movement.land_dust_timer = 0.30
	_fx.set_particles(true, false, true)
	_apply_body_orientation()
	_anim.play_state_anim(anim_sprite, "sleep_fall", true)


func _start_dust_off() -> void:
	_anim.special_state = SpecialState.DUST_OFF
	_anim.special_timer = 1.65
	_anim.dust_second_sfx_done = false
	_movement.land_dust_timer = 0.35
	_fx.set_particles(true, false, true)
	AudioManager.play_sfx("dust_off", 0.08, 0.5)
	_apply_body_orientation()
	_anim.play_state_anim(anim_sprite, "dust_off", true)


func _process_special_state(delta: float) -> void:
	collision_mask = _movement.get_collision_mask()
	velocity = velocity.move_toward(Vector2.ZERO, friction * 0.75 * delta)
	move_and_slide()
	_update_jump_physics(delta)
	_update_stamina(delta, false, true, false)
	_fx.bob_time += delta * 4.0
	_update_rest_tool_pose(delta, false)

	var emit_dirt := false
	if _anim.special_state == SpecialState.DUST_OFF:
		emit_dirt = _anim.special_timer > 0.35
		if not _anim.dust_second_sfx_done and _anim.special_timer <= 0.82:
			_anim.dust_second_sfx_done = true
			AudioManager.play_sfx("dust_off", 0.10, 0.5)
	elif _anim.special_state == SpecialState.SLEEP_FALL:
		emit_dirt = _anim.special_timer < 0.55

	_fx.set_particles(_movement.land_dust_timer > 0.0, false, emit_dirt)
	_update_back_visuals(delta, false, false, true)
	_update_floating_widgets()
	_tick_multiplayer_sync(delta, false, false)

	_anim.special_timer -= delta
	if _anim.special_timer <= 0.0:
		if _anim.special_state == SpecialState.BONK_FALL or _anim.special_state == SpecialState.SLEEP_FALL:
			_start_dust_off()
		elif _anim.special_state == SpecialState.DUST_OFF:
			_anim.special_state = SpecialState.NONE
			dirt_particles.emitting = false
			_anim.idle_timer = 0.0
			_apply_body_orientation()


func _cancel_fidget() -> void:
	_anim.cancel_fidget(_tools)


func _update_floating_widgets() -> void:
	var lowered := _is_sitting or _is_sleeping or _is_crouching
	_fx.update_floating_widgets(anim_sprite, _movement.z_height, lowered, _anim.is_facing_away())


func _apply_body_orientation() -> void:
	_anim.apply_body_orientation(anim_sprite, _tools, _is_sitting or _anim.special_state != SpecialState.NONE)


func _update_rest_tool_pose(delta: float, is_moving: bool) -> void:
	_tools.update_rest_pose(delta, {
		"z_height": _movement.z_height,
		"dir_name": _anim.get_dir_name(),
		"bob_time": _fx.bob_time,
		"slung_on_back": _is_sitting or _anim.special_state != SpecialState.NONE,
		"is_crouching": _is_crouching,
		"is_moving": is_moving,
		"is_running": _is_running,
		"is_playing_tool": _anim.fidget_state == FidgetState.PLAY_TOOL,
	})


func _update_back_visuals(delta: float, is_moving: bool, is_rummaging: bool = false, hide_all: bool = false) -> void:
	_back_visuals.update(delta, {
		"dir_name": _anim.get_dir_name(),
		"flip_h": anim_sprite.flip_h,
		"z_height": _movement.z_height,
		"is_moving": is_moving,
		"is_running": _is_running,
		"is_crouching": _is_crouching,
		"is_sitting": _is_sitting,
		"is_sleeping": _is_sleeping,
		"is_rummaging": is_rummaging,
		"hide_all": hide_all,
		"has_backpack": Inventory.has_backpack_equipped(),
	})


func _can_jump() -> bool:
	return _movement.is_grounded_tight() and not _is_acting and _stamina_ctrl.can_jump() and _anim.special_state == SpecialState.NONE


func _start_jump() -> void:
	set_sitting(false)
	_is_crouching = false
	_is_teetering = false
	_anim.idle_timer = 0.0
	_movement.start_jump(jump_velocity)
	_consume_stamina(jump_stamina_cost)
	AudioManager.play_sfx("jump", 0.10, -4.0)


func _update_jump_physics(delta: float) -> void:
	var landed := _movement.update_jump_physics(self, delta, jump_gravity)
	if landed:
		AudioManager.play_sfx("land", 0.12, -4.0)
	_fx.sync_vertical_visuals(anim_sprite, _movement.z_height, _movement.ground_z)


func _consume_stamina(amount: float) -> void:
	if _stamina_ctrl.consume(amount, stamina_regen_delay):
		_sync_stamina_ui()


func _update_stamina(delta: float, draining: bool, fast_regen: bool, sitting_regen: bool) -> void:
	var changed := _stamina_ctrl.update(delta, draining, fast_regen, sitting_regen, {
		"drain_rate": stamina_drain_rate,
		"regen_delay": stamina_regen_delay,
		"regen_sit": stamina_regen_sit,
		"regen_idle": stamina_regen_idle,
		"regen_move": stamina_regen_move,
		"exhausted_threshold": exhausted_recover_threshold,
	})
	if changed:
		_sync_stamina_ui()


func _sync_stamina_ui() -> void:
	stamina_bar.set_stamina(_stamina_ctrl.current, max_stamina, _stamina_ctrl.is_exhausted)
	stamina_changed.emit(_stamina_ctrl.current, max_stamina, _stamina_ctrl.is_exhausted)


func _start_action() -> void:
	_is_acting = true
	_anim.action_timer = AnimatorComp.ACTION_MAX_DURATION
	_is_teetering = false
	_consume_stamina(action_stamina_cost)

	var aim_dir := _tools.prepare_action_aim(global_position, get_global_mouse_position())
	_anim.body_sector = _anim.vector_to_sector(aim_dir)
	_apply_body_orientation()

	anim_sprite.scale = Vector2.ONE
	_anim.play_state_anim(anim_sprite, "action", true)
	_tools.play_tool_swing(aim_dir, _movement.z_height)
	if MultiplayerManager and MultiplayerManager.is_in_game():
		var eq := Inventory.get_equipped_item()
		MultiplayerManager.send_local_player_swing(aim_dir, _movement.z_height, eq.id if eq else "")
	_apply_hit_on_impact()


func _apply_hit_on_impact() -> void:
	await get_tree().physics_frame
	if not is_inside_tree() or get_tree() == null:
		return
	var equipped := Inventory.get_equipped_item()
	var tool_id := equipped.id if equipped else ""
	var is_mp_client := MultiplayerManager != null and MultiplayerManager.is_client() and MultiplayerManager.is_in_game()
	var hit_any := false
	for body in hitbox.get_overlapping_bodies():
		if body is Harvestable or body is WorldChest:
			if is_mp_client:
				var nid := String(body.get("net_id"))
				if not nid.is_empty():
					MultiplayerManager.request_hit_entity(nid, tool_id, global_position)
					hit_any = true
			else:
				body.take_hit(equipped, global_position)
				hit_any = true
	if equipped != null and equipped.is_tool and equipped.tool_kind == "sword":
		for area in hitbox.get_overlapping_areas():
			if area is GrassTuft:
				if is_mp_client:
					var gnid := String(area.get("net_id"))
					if not gnid.is_empty():
						MultiplayerManager.request_cut_grass(gnid, global_position)
						hit_any = true
				elif area.cut_with_sword(global_position):
					hit_any = true
	if hit_any:
		_consume_stamina(hit_stamina_cost)


func _tick_multiplayer_sync(delta: float, is_moving: bool, is_rummaging: bool) -> void:
	if MultiplayerManager == null or not MultiplayerManager.is_in_game():
		return
	_mp_sync_timer -= delta
	if _mp_sync_timer > 0.0:
		return
	_mp_sync_timer = 0.05
	var flags := 0
	if is_moving:
		flags |= 1
	if _is_running:
		flags |= 2
	if _is_crouching:
		flags |= 4
	if _is_sitting:
		flags |= 8
	if _is_sleeping:
		flags |= 16
	if is_rummaging:
		flags |= 32
	if Inventory.has_backpack_equipped():
		flags |= 64
	if _is_acting:
		flags |= 128
	var eq := Inventory.get_equipped_item()
	MultiplayerManager.send_local_player_state({
		"pos": global_position,
		"z": _movement.z_height,
		"sector": _anim.body_sector,
		"anim": String(anim_sprite.animation) if anim_sprite else "idle_down",
		"flip_h": anim_sprite.flip_h if anim_sprite else false,
		"flags": flags,
		"main_item": eq.id if eq else "",
		"off_item": Inventory.get_equipment_item_id("off_hand"),
	})


func _on_animation_finished() -> void:
	if String(anim_sprite.animation).begins_with("action_"):
		_is_acting = false
		_anim.action_timer = 0.0


func _on_inventory_updated(_arg: Variant = null) -> void:
	_tools.refresh_equipped_tool(Inventory.get_equipped_item(), false)
	_tools.refresh_offhand_item(Inventory.get_equipment_item_data("off_hand"), false)
	if _placement_grid:
		_placement_grid.refresh_now()


func _on_equipment_updated() -> void:
	_tools.refresh_offhand_item(Inventory.get_equipment_item_data("off_hand"), false)
	_update_back_visuals(0.0, false)


func export_save_state() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y],
		"stamina": _stamina_ctrl.current,
		"is_exhausted": _stamina_ctrl.is_exhausted,
		"body_sector": _anim.body_sector,
	}


func import_save_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	var raw_pos: Variant = data.get("position", null)
	if raw_pos is Array and (raw_pos as Array).size() >= 2:
		var px := clampf(float(raw_pos[0]), -465.0, 465.0)
		var py := clampf(float(raw_pos[1]), -445.0, 520.0)
		global_position = Vector2(px, py)
		reset_physics_interpolation()
		if camera:
			camera.reset_smoothing()
			camera.reset_physics_interpolation()
	velocity = Vector2.ZERO
	_is_acting = false
	_is_crouching = false
	_is_running = false
	_is_sitting = false
	_is_sleeping = false
	_is_teetering = false
	is_in_cutscene = false
	is_reading_sign = false
	is_using_chest = false

	_stamina_ctrl.current = clampf(float(data.get("stamina", max_stamina)), 0.0, max_stamina)
	_stamina_ctrl.is_exhausted = bool(data.get("is_exhausted", false))
	_stamina_ctrl.regen_delay_timer = stamina_regen_delay if _stamina_ctrl.current < max_stamina else 0.0
	_sync_stamina_ui()

	_anim.body_sector = int(data.get("body_sector", 0))
	_apply_body_orientation()
	_anim.play_state_anim(anim_sprite, "idle", true)
	_tools.refresh_equipped_tool(Inventory.get_equipped_item(), true)
	_tools.refresh_offhand_item(Inventory.get_equipment_item_data("off_hand"), true)
	_update_back_visuals(0.0, false)
	if _placement_grid:
		_placement_grid.refresh_now()
	sit_state_changed.emit(false)
