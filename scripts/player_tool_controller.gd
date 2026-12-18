class_name PlayerToolController
extends RefCounted
## Manages tool equipping, chest-pass hand swapping, rest/back posing, fidget toss, and mid-air swing syncing.

const BASE_TOOL_Y: float = -2.0
const CROUCH_TOOL_Y_OFFSET: float = 3.0
const TOOL_SPRITE_SCALE := Vector2(0.72, 0.72)
const HELD_ITEM_SPRITE_SCALE := Vector2(0.60, 0.60)
const OFFHAND_TOOL_SCALE := Vector2(0.64, 0.64)
const OFFHAND_ITEM_SCALE := Vector2(0.55, 0.55)

var _owner: Node
var _tool_pivot: Node2D
var _tool_sprite: Sprite2D
var _offhand_pivot: Node2D
var _offhand_sprite: Sprite2D
var _hitbox: Area2D

var hand_right: bool = true
var hand_blend: float = 1.0 # +1.0 = right hand, -1.0 = left hand
var equip_tuck: float = 0.0
var offhand_equip_tuck: float = 0.0
var current_tool_id: String = ""
var current_is_tool: bool = false
var current_offhand_id: String = ""
var current_offhand_is_tool: bool = false
var tool_toss_offset: float = 0.0
var tool_toss_spin: float = 0.0

var _hand_swap_tween: Tween
var _equip_tween: Tween
var _offhand_equip_tween: Tween
var _swing_tween: Tween
var _toss_tween: Tween


func setup(p_owner: Node, p_pivot: Node2D, p_sprite: Sprite2D, p_hitbox: Area2D, p_offhand_pivot: Node2D = null, p_offhand_sprite: Sprite2D = null) -> void:
	_owner = p_owner
	_tool_pivot = p_pivot
	_tool_sprite = p_sprite
	_hitbox = p_hitbox
	_offhand_pivot = p_offhand_pivot
	_offhand_sprite = p_offhand_sprite
	if _offhand_pivot == null and _owner is Node2D:
		_offhand_pivot = Node2D.new()
		_offhand_pivot.name = "OffHandPivot"
		_offhand_pivot.position = Vector2(-4.5, BASE_TOOL_Y)
		(_owner as Node2D).add_child(_offhand_pivot)
		_offhand_sprite = Sprite2D.new()
		_offhand_sprite.name = "OffHandSprite"
		_offhand_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_offhand_sprite.scale = OFFHAND_ITEM_SCALE
		_offhand_sprite.offset = Vector2(-3.4, -3.2)
		_offhand_sprite.visible = false
		_offhand_pivot.add_child(_offhand_sprite)


func is_tool_visible() -> bool:
	return _tool_sprite != null and _tool_sprite.visible


func is_offhand_visible() -> bool:
	return _offhand_sprite != null and _offhand_sprite.visible


func get_offhand_pivot() -> Node2D:
	return _offhand_pivot


func apply_z_order(facing_away: bool, slung_on_back: bool) -> void:
	if _tool_pivot:
		if slung_on_back:
			_tool_pivot.z_index = 4 if facing_away else -1
		else:
			_tool_pivot.z_index = -1 if facing_away else 1
	if _offhand_pivot:
		if slung_on_back:
			_offhand_pivot.z_index = 4 if facing_away else -2
		else:
			_offhand_pivot.z_index = -1 if facing_away else 1


func update_hand_from_cursor(player_pos: Vector2, mouse_pos: Vector2, blocked: bool) -> void:
	if blocked:
		return
	var dx := mouse_pos.x - player_pos.x
	if absf(dx) > 10.0:
		var next_right := dx >= 0.0
		if next_right != hand_right:
			_start_hand_swap(next_right)


func _start_hand_swap(next_right: bool) -> void:
	hand_right = next_right
	var target_blend := 1.0 if next_right else -1.0
	if _hand_swap_tween:
		_hand_swap_tween.kill()
	if not is_instance_valid(_owner):
		hand_blend = target_blend
		return
	_hand_swap_tween = _owner.create_tween()
	_hand_swap_tween.tween_property(self, "hand_blend", target_blend, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func sync_swing_height(z_height: float) -> void:
	if _tool_pivot:
		_tool_pivot.position.y = BASE_TOOL_Y - z_height
	if _offhand_pivot:
		_offhand_pivot.position.y = BASE_TOOL_Y - z_height


func update_rest_pose(delta: float, ctx: Dictionary) -> void:
	var smooth := minf(1.0, delta * 18.0)
	var z_height := float(ctx["z_height"])
	var dir_name := String(ctx["dir_name"])
	var bob_time := float(ctx["bob_time"])
	var slung_on_back := bool(ctx["slung_on_back"])

	if slung_on_back:
		var facing_away := dir_name == "up" or dir_name == "up_side"
		_tool_pivot.z_index = 4 if facing_away else -1
		var bob_sit := sin(bob_time) * 0.2
		var back_pos := Vector2(-hand_blend * 1.5, BASE_TOOL_Y + 0.5 - z_height + bob_sit)
		_tool_pivot.position = _tool_pivot.position.lerp(back_pos, smooth)
		_tool_pivot.scale = Vector2.ONE
		_tool_sprite.offset = _tool_sprite.offset.lerp(Vector2(0.0, -3.5), smooth)
		var back_rot := -0.72 if hand_blend >= 0.0 else 0.72
		_tool_pivot.rotation = lerp_angle(_tool_pivot.rotation, back_rot, minf(1.0, delta * 14.0))
		_update_offhand_pose(delta, ctx, true)
		return

	var is_crouching := bool(ctx["is_crouching"])
	var is_moving := bool(ctx["is_moving"])
	var is_running := bool(ctx["is_running"])
	var is_playing_tool := bool(ctx["is_playing_tool"])

	var crouch_offset := CROUCH_TOOL_Y_OFFSET if is_crouching else 0.0
	var center_arc := maxf(0.0, 1.0 - absf(hand_blend))
	var reach_x := 4.8 if dir_name == "side" else 4.5

	var target_x := hand_blend * reach_x
	var bob_amp := 0.45 if is_crouching else (0.75 if is_moving else 0.35)
	var bob_y := sin(bob_time) * bob_amp
	var back_y := -0.8 if (dir_name == "up" or dir_name == "up_side") else 0.0
	var chest_pass_y := -center_arc * 1.4
	var equip_y := equip_tuck * 3.5
	var target_y := BASE_TOOL_Y + crouch_offset - z_height + bob_y + back_y + chest_pass_y + equip_y + tool_toss_offset

	_tool_pivot.position.x = lerpf(_tool_pivot.position.x, target_x, smooth)
	if is_playing_tool:
		_tool_pivot.position.y = target_y
	else:
		_tool_pivot.position.y = lerpf(_tool_pivot.position.y, target_y, smooth)
	_tool_pivot.scale = Vector2.ONE

	if current_is_tool:
		_tool_sprite.offset = Vector2(hand_blend * 4.5, -4.5)
		_tool_sprite.scale = TOOL_SPRITE_SCALE
	else:
		_tool_sprite.offset = Vector2(hand_blend * 3.4, -3.2)
		_tool_sprite.scale = HELD_ITEM_SPRITE_SCALE
	_tool_sprite.flip_h = hand_blend < 0.0

	if is_playing_tool:
		_tool_pivot.rotation = hand_blend * 0.16 + tool_toss_spin
	else:
		var sway := sin(bob_time) * (0.14 if is_running else (0.11 if is_moving else 0.04)) * absf(hand_blend)
		var equip_rot := -hand_blend * equip_tuck * 0.55
		var rest_rot := hand_blend * 0.16 + sway + equip_rot
		_tool_pivot.rotation = lerp_angle(_tool_pivot.rotation, rest_rot, minf(1.0, delta * 15.0))

	_update_offhand_pose(delta, ctx, false)


func _update_offhand_pose(delta: float, ctx: Dictionary, slung_on_back: bool) -> void:
	if _offhand_pivot == null or _offhand_sprite == null:
		return
	var smooth := minf(1.0, delta * 18.0)
	var z_height := float(ctx["z_height"])
	var dir_name := String(ctx["dir_name"])
	var bob_time := float(ctx["bob_time"])
	var facing_away := dir_name == "up" or dir_name == "up_side"
	var off_blend := -hand_blend

	if slung_on_back:
		_offhand_pivot.z_index = 4 if facing_away else -2
		var bob_sit := sin(bob_time + PI) * 0.2
		var back_pos := Vector2(off_blend * 2.2, BASE_TOOL_Y + 1.0 - z_height + bob_sit)
		_offhand_pivot.position = _offhand_pivot.position.lerp(back_pos, smooth)
		_offhand_pivot.scale = Vector2.ONE
		_offhand_sprite.offset = _offhand_sprite.offset.lerp(Vector2(0.0, -3.0), smooth)
		var back_rot := -0.62 if off_blend >= 0.0 else 0.62
		_offhand_pivot.rotation = lerp_angle(_offhand_pivot.rotation, back_rot, minf(1.0, delta * 14.0))
		return

	var is_crouching := bool(ctx["is_crouching"])
	var is_moving := bool(ctx["is_moving"])
	var is_running := bool(ctx["is_running"])
	var crouch_offset := CROUCH_TOOL_Y_OFFSET if is_crouching else 0.0
	var center_arc := maxf(0.0, 1.0 - absf(off_blend))
	var reach_x := 4.4 if dir_name == "side" else 4.7
	var target_x := off_blend * reach_x
	var bob_amp := 0.40 if is_crouching else (0.72 if is_moving else 0.30)
	var bob_y := sin(bob_time + PI) * bob_amp
	var back_y := -0.7 if facing_away else 0.3
	var chest_pass_y := center_arc * 1.1
	var equip_y := offhand_equip_tuck * 3.2
	var target_y := BASE_TOOL_Y + crouch_offset - z_height + bob_y + back_y + chest_pass_y + equip_y

	_offhand_pivot.z_index = -1 if facing_away else 1
	_offhand_pivot.position.x = lerpf(_offhand_pivot.position.x, target_x, smooth)
	_offhand_pivot.position.y = lerpf(_offhand_pivot.position.y, target_y, smooth)
	_offhand_pivot.scale = Vector2.ONE

	if current_offhand_is_tool:
		_offhand_sprite.offset = Vector2(off_blend * 4.0, -4.0)
		_offhand_sprite.scale = OFFHAND_TOOL_SCALE
	else:
		_offhand_sprite.offset = Vector2(off_blend * 3.1, -3.0)
		_offhand_sprite.scale = OFFHAND_ITEM_SCALE
	_offhand_sprite.flip_h = off_blend < 0.0

	var sway := sin(bob_time + PI) * (0.14 if is_running else (0.10 if is_moving else 0.03)) * absf(off_blend)
	var equip_rot := -off_blend * offhand_equip_tuck * 0.50
	var rest_rot := off_blend * 0.14 + sway + equip_rot
	_offhand_pivot.rotation = lerp_angle(_offhand_pivot.rotation, rest_rot, minf(1.0, delta * 15.0))


func play_tool_toss() -> void:
	if _toss_tween:
		_toss_tween.kill()
	tool_toss_offset = 0.0
	tool_toss_spin = 0.0
	if not is_instance_valid(_owner):
		return
	var spin_dir := 1.0 if hand_blend >= 0.0 else -1.0
	AudioManager.play_sfx("inv_move", 0.18, -7.0)
	_toss_tween = _owner.create_tween().set_parallel(true)
	_toss_tween.tween_property(self, "tool_toss_offset", -12.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_toss_tween.tween_property(self, "tool_toss_offset", 0.0, 0.30).set_delay(0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_toss_tween.tween_property(self, "tool_toss_spin", TAU * spin_dir, 0.58).set_trans(Tween.TRANS_LINEAR)


func cancel_toss() -> void:
	tool_toss_offset = 0.0
	tool_toss_spin = 0.0
	if _toss_tween:
		_toss_tween.kill()


func prepare_action_aim(player_pos: Vector2, mouse_pos: Vector2) -> Vector2:
	var to_cursor := mouse_pos - player_pos
	var aim_dir := to_cursor.normalized() if to_cursor.length_squared() > 1.0 else (Vector2.RIGHT if hand_right else Vector2.LEFT)
	if absf(to_cursor.x) > 1.0:
		hand_right = to_cursor.x >= 0.0
	if _hand_swap_tween:
		_hand_swap_tween.kill()
	hand_blend = 1.0 if hand_right else -1.0
	_hitbox.rotation = aim_dir.angle()
	return aim_dir


func play_tool_swing(aim_dir: Vector2, z_height: float) -> void:
	if not _tool_sprite.visible:
		return
	if _swing_tween:
		_swing_tween.kill()

	_tool_sprite.offset = Vector2(hand_blend * 4.5, -4.5)
	_tool_sprite.flip_h = not hand_right
	_tool_pivot.position = Vector2(4.8 if hand_right else -4.8, BASE_TOOL_Y - z_height)
	_tool_pivot.scale = Vector2.ONE

	if not is_instance_valid(_owner):
		return

	var aim_angle := aim_dir.angle()
	var target_rot := wrapf((aim_angle + PI * 0.25) if hand_right else (aim_angle + PI * 0.75), -PI, PI)
	var windup_rot := target_rot + (-0.75 if hand_right else 0.75)
	var strike_rot := target_rot + (0.95 if hand_right else -0.95)
	var base_rest := 0.16 * hand_blend
	var rest_rot := strike_rot + angle_difference(strike_rot, base_rest)

	_tool_pivot.rotation = wrapf(_tool_pivot.rotation, -PI, PI)
	_swing_tween = _owner.create_tween()
	_swing_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_swing_tween.tween_property(_tool_pivot, "rotation", windup_rot, 0.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_swing_tween.tween_property(_tool_pivot, "rotation", strike_rot, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_swing_tween.tween_property(_tool_pivot, "rotation", rest_rot, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func refresh_equipped_tool(item: ItemData, instant: bool) -> void:
	var next_id := item.id if (item and item.icon) else ""
	var next_is_tool := item != null and item.is_tool
	if not instant and next_id == current_tool_id:
		return
	var had_tool := current_tool_id != ""
	current_tool_id = next_id
	current_is_tool = next_is_tool

	if _equip_tween:
		_equip_tween.kill()

	if instant or not is_instance_valid(_owner):
		equip_tuck = 0.0
		if next_id != "":
			_tool_sprite.texture = item.icon
			_tool_sprite.scale = TOOL_SPRITE_SCALE if next_is_tool else HELD_ITEM_SPRITE_SCALE
			_tool_sprite.visible = true
		else:
			_tool_sprite.visible = false
		return

	if next_id == "":
		_equip_tween = _owner.create_tween()
		_equip_tween.tween_property(self, "equip_tuck", 1.0, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_equip_tween.tween_callback(func() -> void:
			_tool_sprite.visible = false
			equip_tuck = 0.0
		)
	else:
		_equip_tween = _owner.create_tween()
		if had_tool:
			_equip_tween.tween_property(self, "equip_tuck", 1.0, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		else:
			equip_tuck = 1.0
		_equip_tween.tween_callback(func() -> void:
			_tool_sprite.texture = item.icon
			_tool_sprite.scale = TOOL_SPRITE_SCALE if next_is_tool else HELD_ITEM_SPRITE_SCALE
			_tool_sprite.visible = true
		)
		_equip_tween.tween_property(self, "equip_tuck", 0.0, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func refresh_offhand_item(item: ItemData, instant: bool) -> void:
	if _offhand_sprite == null:
		return
	var next_id := item.id if (item and item.icon) else ""
	var next_is_tool := item != null and item.is_tool
	if not instant and next_id == current_offhand_id:
		return
	var had_item := current_offhand_id != ""
	current_offhand_id = next_id
	current_offhand_is_tool = next_is_tool

	if _offhand_equip_tween:
		_offhand_equip_tween.kill()

	if instant or not is_instance_valid(_owner):
		offhand_equip_tuck = 0.0
		if next_id != "":
			_offhand_sprite.texture = item.icon
			_offhand_sprite.scale = OFFHAND_TOOL_SCALE if next_is_tool else OFFHAND_ITEM_SCALE
			_offhand_sprite.visible = true
		else:
			_offhand_sprite.visible = false
		return

	if next_id == "":
		_offhand_equip_tween = _owner.create_tween()
		_offhand_equip_tween.tween_property(self, "offhand_equip_tuck", 1.0, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_offhand_equip_tween.tween_callback(func() -> void:
			_offhand_sprite.visible = false
			offhand_equip_tuck = 0.0
		)
	else:
		_offhand_equip_tween = _owner.create_tween()
		if had_item:
			_offhand_equip_tween.tween_property(self, "offhand_equip_tuck", 1.0, 0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			_offhand_equip_tween.tween_callback(func() -> void:
				_offhand_sprite.texture = item.icon
				_offhand_sprite.scale = OFFHAND_TOOL_SCALE if next_is_tool else OFFHAND_ITEM_SCALE
				_offhand_sprite.visible = true
			)
		else:
			offhand_equip_tuck = 1.0
			_offhand_sprite.texture = item.icon
			_offhand_sprite.scale = OFFHAND_TOOL_SCALE if next_is_tool else OFFHAND_ITEM_SCALE
			_offhand_sprite.visible = true
		_offhand_equip_tween.tween_property(self, "offhand_equip_tuck", 0.0, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
