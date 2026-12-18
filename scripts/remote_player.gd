class_name RemotePlayer
extends CharacterBody2D
## Network-interpolated avatar representing another connected player in co-op multiplayer.
## Kept in group "players" / "remote_players" (never "player") so all local HUD, camera,
## inventory, and interaction prompts remain cleanly bound to the local player only.

const PLAYER_FRAMES := preload("res://resources/player_frames.tres")
const SHADOW_TEX := preload("res://assets/sprites/player_shadow.png")
const BackVisualsComp := preload("res://scripts/player_back_visuals.gd")
const SleepBubbleScript := preload("res://scripts/sleep_bubble.gd")

const DIR_NAMES := ["down", "down_right", "right", "up_right", "up", "up_left", "left", "down_left"]

var peer_id: int = 0
var display_name: String = "Jogador"
var slot_index: int = 1
var accent_color: Color = Color(0.56, 0.90, 0.98, 1.0)

# Exposed state flags mirrored for CritterBase fear reaction
var _is_running: bool = false
var _is_crouching: bool = false
var _is_sitting: bool = false
var _is_sleeping: bool = false
var _is_acting: bool = false
var _is_moving: bool = false
var _is_rummaging: bool = false
var _has_backpack: bool = false

var _target_pos: Vector2 = Vector2.ZERO
var _target_z: float = 0.0
var _z_height: float = 0.0
var _body_sector: int = 0
var _has_received_state: bool = false
var _bob_time: float = 0.0
var _main_item_id: String = ""
var _offhand_item_id: String = ""

var _anim_sprite: AnimatedSprite2D
var _shadow_sprite: Sprite2D
var _tool_pivot: Node2D
var _tool_sprite: Sprite2D
var _offhand_pivot: Node2D
var _offhand_sprite: Sprite2D
var _sleep_bubble: Node2D
var _name_label: Label
var _back_visuals: PlayerBackVisuals = BackVisualsComp.new()
var _swing_tween: Tween = null


func setup(p_peer_id: int, p_name: String, p_slot: int, p_color: Color, spawn_pos: Vector2) -> void:
	peer_id = p_peer_id
	display_name = p_name
	slot_index = p_slot
	accent_color = p_color
	global_position = spawn_pos
	_target_pos = spawn_pos
	reset_physics_interpolation()
	name = "RemotePlayer_%d" % peer_id
	if _name_label:
		_name_label.text = display_name
		_name_label.add_theme_color_override("font_color", accent_color)


func _ready() -> void:
	# Layer 2 triggers GrassTuft brush animations while Player's collision_mask (53) ignores layer 2,
	# preventing friends from ever blocking each other in narrow corridors or on the pier.
	collision_layer = 2
	collision_mask = 0
	motion_mode = MOTION_MODE_FLOATING
	add_to_group("players")
	add_to_group("remote_players")
	_build_visuals()
	reset_physics_interpolation()


func _build_visuals() -> void:
	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 5.0
	col.shape = circle
	col.position = Vector2(0.0, 1.0)
	add_child(col)

	_shadow_sprite = Sprite2D.new()
	_shadow_sprite.texture = SHADOW_TEX
	_shadow_sprite.position = Vector2(0.0, 2.0)
	_shadow_sprite.z_index = -1
	_shadow_sprite.visible = false
	add_child(_shadow_sprite)

	_anim_sprite = AnimatedSprite2D.new()
	_anim_sprite.position = Vector2(0.0, -4.0)
	_anim_sprite.sprite_frames = PLAYER_FRAMES
	_anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_anim_sprite.play("idle_down")
	add_child(_anim_sprite)

	_back_visuals.setup(self, _anim_sprite)

	_tool_pivot = Node2D.new()
	_tool_pivot.position = Vector2(4.5, -2.0)
	add_child(_tool_pivot)

	_tool_sprite = Sprite2D.new()
	_tool_sprite.scale = Vector2(0.72, 0.72)
	_tool_sprite.offset = Vector2(4.5, -4.5)
	_tool_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tool_sprite.visible = false
	_tool_pivot.add_child(_tool_sprite)

	_offhand_pivot = Node2D.new()
	_offhand_pivot.position = Vector2(-4.5, -2.0)
	add_child(_offhand_pivot)

	_offhand_sprite = Sprite2D.new()
	_offhand_sprite.scale = Vector2(0.55, 0.55)
	_offhand_sprite.offset = Vector2(-3.1, -3.0)
	_offhand_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_offhand_sprite.visible = false
	_offhand_pivot.add_child(_offhand_sprite)

	_sleep_bubble = SleepBubbleScript.new()
	_sleep_bubble.position = Vector2(3.0, -5.0)
	_sleep_bubble.z_index = 6
	add_child(_sleep_bubble)

	_name_label = Label.new()
	_name_label.text = display_name
	_name_label.position = Vector2(-44.0, -24.0)
	_name_label.custom_minimum_size = Vector2(88.0, 11.0)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_name_label.add_theme_font_size_override("font_size", 7)
	_name_label.add_theme_color_override("font_color", accent_color)
	_name_label.add_theme_color_override("font_outline_color", Color(0.14, 0.09, 0.14, 0.96))
	_name_label.add_theme_constant_override("outline_size", 2)
	_name_label.z_index = 26
	add_child(_name_label)


func apply_network_state(state: Dictionary) -> void:
	var raw_pos: Variant = state.get("pos", null)
	if raw_pos is Vector2:
		_target_pos = raw_pos
	elif raw_pos is Array and (raw_pos as Array).size() >= 2:
		_target_pos = Vector2(float(raw_pos[0]), float(raw_pos[1]))

	if not _has_received_state or global_position.distance_to(_target_pos) > 96.0:
		global_position = _target_pos
		reset_physics_interpolation()
	_has_received_state = true

	_target_z = maxf(0.0, float(state.get("z", 0.0)))
	_body_sector = clampi(int(state.get("sector", 0)), 0, 7)

	var flags := int(state.get("flags", 0))
	_is_moving = (flags & 1) != 0
	_is_running = (flags & 2) != 0
	_is_crouching = (flags & 4) != 0
	_is_sitting = (flags & 8) != 0
	_is_sleeping = (flags & 16) != 0
	_is_rummaging = (flags & 32) != 0
	_has_backpack = (flags & 64) != 0
	_is_acting = (flags & 128) != 0

	if _sleep_bubble and _sleep_bubble.has_method("set_sleeping"):
		_sleep_bubble.call("set_sleeping", _is_sleeping)

	var anim_name := String(state.get("anim", "idle_down"))
	var flip_h := bool(state.get("flip_h", false))
	if _anim_sprite:
		_anim_sprite.flip_h = flip_h
		if _anim_sprite.sprite_frames and _anim_sprite.sprite_frames.has_animation(anim_name):
			if String(_anim_sprite.animation) != anim_name or not _anim_sprite.is_playing():
				_anim_sprite.play(anim_name)

	var main_id := String(state.get("main_item", ""))
	if main_id != _main_item_id:
		_main_item_id = main_id
		_refresh_item_sprite(_tool_sprite, _main_item_id)

	var off_id := String(state.get("off_item", ""))
	if off_id != _offhand_item_id:
		_offhand_item_id = off_id
		_refresh_item_sprite(_offhand_sprite, _offhand_item_id)


func play_remote_swing(aim_dir: Vector2, z_val: float, tool_id: String) -> void:
	if tool_id != _main_item_id:
		_main_item_id = tool_id
		_refresh_item_sprite(_tool_sprite, _main_item_id)
	if _tool_pivot == null or not _tool_sprite.visible:
		return
	var dir := aim_dir.normalized() if aim_dir != Vector2.ZERO else Vector2.DOWN
	var base_angle := dir.angle()
	if _swing_tween and _swing_tween.is_running():
		_swing_tween.kill()
	_tool_pivot.position = dir * 5.0 + Vector2(0.0, -3.0 - z_val)
	_tool_pivot.rotation = base_angle - 1.05
	_tool_pivot.z_index = 4 if dir.y >= -0.2 else -1
	_swing_tween = create_tween()
	_swing_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_swing_tween.tween_property(_tool_pivot, "rotation", base_angle + 1.10, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_swing_tween.tween_property(_tool_pivot, "rotation", base_angle, 0.10)


func _refresh_item_sprite(spr: Sprite2D, item_id: String) -> void:
	if spr == null:
		return
	if item_id.is_empty():
		spr.texture = null
		spr.visible = false
		return
	var data := Inventory.get_item_data(item_id)
	if data and data.icon:
		spr.texture = data.icon
		spr.visible = true
	else:
		spr.texture = null
		spr.visible = false


func _physics_process(delta: float) -> void:
	var blend := clampf(delta * 16.0, 0.0, 1.0)
	global_position = global_position.lerp(_target_pos, blend)
	_z_height = lerpf(_z_height, _target_z, clampf(delta * 18.0, 0.0, 1.0))

	if _is_moving:
		_bob_time += delta * (12.0 if _is_running else 8.0)
	else:
		_bob_time += delta * 2.4

	if _anim_sprite:
		_anim_sprite.position.y = -4.0 - _z_height
	if _shadow_sprite:
		_shadow_sprite.visible = _z_height > 0.35
		var s := clampf(1.0 - _z_height / 48.0, 0.52, 1.0)
		_shadow_sprite.scale = Vector2(s, s)
	if _name_label:
		_name_label.position.y = -24.0 - _z_height

	var dir_name: String = DIR_NAMES[_body_sector]
	var facing_away := dir_name.begins_with("up")
	var lowered := _is_sitting or _is_sleeping or _is_crouching
	if _sleep_bubble:
		_sleep_bubble.position.y = (-3.0 if lowered else -5.0) - _z_height
		_sleep_bubble.z_index = -1 if facing_away else 6

	if _tool_pivot and not (_swing_tween and _swing_tween.is_running()):
		var bob := sin(_bob_time) * (0.9 if _is_moving else 0.35)
		var hand_x := -4.8 if _anim_sprite.flip_h else 4.8
		_tool_pivot.position = Vector2(hand_x, (-1.0 if lowered else -2.5) - _z_height + bob)
		_tool_pivot.rotation = -0.35 if _anim_sprite.flip_h else 0.35
		_tool_pivot.z_index = -1 if facing_away else 2

	if _offhand_pivot:
		var bob_o := cos(_bob_time) * (0.8 if _is_moving else 0.3)
		var off_x := 4.5 if _anim_sprite.flip_h else -4.5
		_offhand_pivot.position = Vector2(off_x, (-1.0 if lowered else -2.5) - _z_height + bob_o)
		_offhand_pivot.z_index = -1 if facing_away else 2

	var anim_str := String(_anim_sprite.animation) if _anim_sprite else "idle_down"
	var hide_back := anim_str.begins_with("sleep_fall") or anim_str.begins_with("bonk_") or anim_str.begins_with("dust_off")
	_back_visuals.update(delta, {
		"dir_name": dir_name,
		"flip_h": _anim_sprite.flip_h if _anim_sprite else false,
		"z_height": _z_height,
		"is_moving": _is_moving,
		"is_running": _is_running,
		"is_crouching": _is_crouching,
		"is_sitting": _is_sitting,
		"is_sleeping": _is_sleeping,
		"is_rummaging": _is_rummaging,
		"hide_all": hide_back,
		"has_backpack": _has_backpack,
	})
