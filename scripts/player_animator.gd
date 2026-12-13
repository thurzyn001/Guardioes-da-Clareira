class_name PlayerAnimator
extends RefCounted
## Manages 8-directional facing, idle/sit/sleep/special state progressions, fidgets, and AnimatedSprite2D playback.

const ToolCtrl := preload("res://scripts/player_tool_controller.gd")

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

const DIR_NAMES := ["side", "down_side", "down", "down_side", "side", "up_side", "up", "up_side"]
const DIR_FLIP_H := [false, false, false, true, true, true, false, false]
const ACTION_MAX_DURATION: float = 0.35

var body_sector: int = 2 # 0=E, 1=SE, 2=S(down), 3=SW, 4=W, 5=NW, 6=N(up), 7=NE
var special_state: int = SpecialState.NONE
var special_timer: float = 0.0
var dust_second_sfx_done: bool = false

var fidget_state: int = FidgetState.NONE
var fidget_timer: float = 0.0
var fidget_idle_accum: float = 0.0
var next_fidget_wait: float = 7.5

var idle_timer: float = 0.0
var sit_timer: float = 0.0
var sleep_timer: float = 0.0
var action_timer: float = 0.0


func get_dir_name() -> String:
	return DIR_NAMES[body_sector]


func is_facing_away() -> bool:
	var dir_name := get_dir_name()
	return dir_name == "up" or dir_name == "up_side"


func vector_to_sector(v: Vector2) -> int:
	return wrapi(int(roundi(v.angle() / (PI * 0.25))), 0, 8)


func apply_body_orientation(anim_sprite: AnimatedSprite2D, tool_ctrl: ToolCtrl, slung_on_back: bool) -> void:
	anim_sprite.flip_h = DIR_FLIP_H[body_sector]
	tool_ctrl.apply_z_order(is_facing_away(), slung_on_back)


func play_state_anim(anim_sprite: AnimatedSprite2D, state: String, force_restart: bool = false) -> void:
	var target := StringName("%s_%s" % [state, get_dir_name()])
	if force_restart:
		anim_sprite.stop()
		anim_sprite.frame = 0
		anim_sprite.play(target)
	elif anim_sprite.animation != target or not anim_sprite.is_playing():
		anim_sprite.play(target)


func update_facing(
	anim_sprite: AnimatedSprite2D,
	tool_ctrl: ToolCtrl,
	wants_move: bool,
	input_dir: Vector2,
	player_pos: Vector2,
	mouse_pos: Vector2,
	is_sitting: bool,
	blocked: bool
) -> void:
	if blocked:
		return
	var next_sector := body_sector
	if wants_move and not is_sitting:
		next_sector = vector_to_sector(input_dir)
	else:
		var to_cursor := mouse_pos - player_pos
		if to_cursor.length() > 14.0:
			next_sector = vector_to_sector(to_cursor)
	if next_sector != body_sector or anim_sprite.flip_h != DIR_FLIP_H[body_sector]:
		body_sector = next_sector
		apply_body_orientation(anim_sprite, tool_ctrl, is_sitting or special_state != SpecialState.NONE)


func cancel_fidget(tool_ctrl: ToolCtrl) -> void:
	fidget_idle_accum = 0.0
	if fidget_state == FidgetState.NONE:
		return
	fidget_state = FidgetState.NONE
	fidget_timer = 0.0
	tool_ctrl.cancel_toss()


func update_fidgets(delta: float, blocked: bool, tool_ctrl: ToolCtrl) -> void:
	if blocked or special_state != SpecialState.NONE:
		cancel_fidget(tool_ctrl)
		return
	if fidget_state != FidgetState.NONE:
		fidget_timer -= delta
		if fidget_timer <= 0.0:
			fidget_state = FidgetState.NONE
			tool_ctrl.cancel_toss()
			fidget_idle_accum = 0.0
			next_fidget_wait = randf_range(6.5, 11.5)
		return
	fidget_idle_accum += delta
	if fidget_idle_accum >= next_fidget_wait:
		fidget_idle_accum = 0.0
		var choices: Array[int] = [FidgetState.STRETCH, FidgetState.FOOT_TAP]
		if tool_ctrl.is_tool_visible():
			choices.append(FidgetState.PLAY_TOOL)
			choices.append(FidgetState.PLAY_TOOL) # Extra chance to juggle held tool
		var pick: int = choices[randi() % choices.size()]
		_start_fidget(pick, tool_ctrl)


func _start_fidget(kind: int, tool_ctrl: ToolCtrl) -> void:
	fidget_state = kind
	if kind == FidgetState.STRETCH or kind == FidgetState.FOOT_TAP:
		fidget_timer = 1.25
	elif kind == FidgetState.PLAY_TOOL:
		fidget_timer = 0.85
		tool_ctrl.play_tool_toss()


func resolve_locomotion_state(ctx: Dictionary) -> String:
	if bool(ctx["airborne"]):
		return "jump_up" if float(ctx["z_velocity"]) >= 0.0 else "jump_down"
	if bool(ctx["is_sleeping"]):
		return "sleep"
	if bool(ctx["is_sitting"]):
		return "sit"
	if bool(ctx["is_teetering"]):
		return "teeter"
	if bool(ctx["is_crouching"]):
		return "crouch_walk" if bool(ctx["is_moving"]) else "crouch_idle"
	if bool(ctx["is_running"]) and bool(ctx["is_moving"]):
		return "run"
	if bool(ctx["is_moving"]):
		return "walk"
	if bool(ctx["is_tired"]):
		return "tired"
	if fidget_state == FidgetState.STRETCH:
		return "stretch"
	if fidget_state == FidgetState.FOOT_TAP:
		return "foot_tap"
	if fidget_state == FidgetState.PLAY_TOOL:
		return "play_tool"
	return "idle"
