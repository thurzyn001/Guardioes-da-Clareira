class_name GrassTuft
extends Area2D
## Frame-by-frame pixel-art grass tuft with idle breeze, brush, swirl animations, and sword cutting.

signal cut(node: GrassTuft)

const GRASS_SHEET := preload("res://assets/sprites/grass_tuft_sheet.png")
const BEACH_GRASS_SHEET := preload("res://assets/sprites/beach_grass_sheet.png")
const PICKUP_SCENE := preload("res://scenes/pickup.tscn")

static var _shared_frames: SpriteFrames = null
static var _beach_frames: SpriteFrames = null


static func clear_shared_caches() -> void:
	_shared_frames = null
	_beach_frames = null

@export var is_beach_variant: bool = false

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D

var net_id: String = ""
var _cooldown: float = 0.0
var _is_cut: bool = false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	collision_layer = 64
	add_to_group("grass_tufts")
	anim_sprite.sprite_frames = _get_or_build_frames()
	anim_sprite.animation_finished.connect(_on_animation_finished)
	anim_sprite.play("idle")
	anim_sprite.frame = randi() % 4
	anim_sprite.speed_scale = randf_range(0.85, 1.15)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta


func _get_or_build_frames() -> SpriteFrames:
	if is_beach_variant:
		if _beach_frames != null:
			return _beach_frames
		_beach_frames = _build_sheet_frames(BEACH_GRASS_SHEET)
		return _beach_frames
	if _shared_frames != null:
		return _shared_frames
	_shared_frames = _build_sheet_frames(GRASS_SHEET)
	return _shared_frames


func _build_sheet_frames(sheet: Texture2D) -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	var cols: Array[AtlasTexture] = []
	for c in range(6):
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(c * 24, 0, 24, 24)
		cols.append(atlas)

	_add_anim(sf, "idle", cols, [0, 1, 0, 2], 4.2, true)
	_add_anim(sf, "brush", cols, [3, 1, 4, 2, 0], 13.0, false)
	_add_anim(sf, "whirl", cols, [3, 5, 4, 5, 3, 5, 4, 0], 14.0, false)
	return sf


func _add_anim(sf: SpriteFrames, anim_name: StringName, cols: Array[AtlasTexture], indices: Array, fps: float, loop: bool) -> void:
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, loop)
	for idx in indices:
		sf.add_frame(anim_name, cols[idx])


func _on_body_entered(body: Node2D) -> void:
	if _cooldown > 0.0:
		return
	_cooldown = 0.35
	anim_sprite.flip_h = body.global_position.x > global_position.x
	anim_sprite.speed_scale = 1.0
	anim_sprite.play("brush")
	AudioManager.play_sfx("grass_swish", 0.14, -7.0)


func gust_sway(dir_x: float, is_swirl: bool = false) -> void:
	if _cooldown > 0.0:
		return
	_cooldown = 0.70
	anim_sprite.flip_h = dir_x < 0.0
	anim_sprite.speed_scale = 1.0
	anim_sprite.play("whirl" if is_swirl else "brush")
	AudioManager.play_sfx("grass_swish", 0.12, -11.0)


func cut_with_sword(hit_origin: Vector2) -> bool:
	if _is_cut or not is_inside_tree():
		return false
	_is_cut = true
	monitoring = false
	monitorable = false
	AudioManager.play_sfx("grass_swish", 0.16, -4.0)

	var container := get_parent()
	var use_mp_host := MultiplayerManager != null and MultiplayerManager.is_host() and MultiplayerManager.is_in_game()
	if container:
		var drop_count := randi_range(1, 2)
		var push_dir := (global_position - hit_origin).normalized()
		if push_dir == Vector2.ZERO:
			push_dir = Vector2.RIGHT
		for i in range(drop_count):
			var drop_pos := global_position + Vector2(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0))
			var dir := push_dir.rotated(randf_range(-0.65, 0.65))
			if use_mp_host:
				MultiplayerManager.spawn_authoritative_pickup("grass", 1, drop_pos, dir)
			else:
				var pickup := PICKUP_SCENE.instantiate()
				pickup.global_position = drop_pos
				pickup.setup("grass", 1, dir)
				container.call_deferred("add_child", pickup)

	if use_mp_host and not net_id.is_empty():
		MultiplayerManager.notify_host_grass_cut(net_id)

	cut.emit(self)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(anim_sprite, "scale", Vector2(1.25, 0.2), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(anim_sprite, "modulate:a", 0.0, 0.14)
	tw.chain().tween_callback(queue_free)
	return true


func apply_network_cut() -> void:
	if _is_cut or not is_inside_tree():
		return
	_is_cut = true
	monitoring = false
	monitorable = false
	AudioManager.play_sfx("grass_swish", 0.16, -4.0)
	cut.emit(self)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(anim_sprite, "scale", Vector2(1.25, 0.2), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(anim_sprite, "modulate:a", 0.0, 0.14)
	tw.chain().tween_callback(queue_free)


func _on_animation_finished() -> void:
	if anim_sprite.animation != "idle":
		anim_sprite.flip_h = false
		anim_sprite.speed_scale = randf_range(0.85, 1.15)
		anim_sprite.play("idle")
