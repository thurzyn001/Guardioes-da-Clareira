class_name PlayerBackpackRummage
extends RefCounted
## Handles the cute crouch-and-rummage backpack animation while the player has the inventory open with a backpack equipped.

const BACKPACK_TEX := preload("res://assets/sprites/starter_backpack.png")

var _owner: Node2D
var _anim_sprite: AnimatedSprite2D
var _tool_pivot: Node2D
var _offhand_pivot: Node2D
var _prop_root: Node2D
var _prop_sprite: Sprite2D

var is_rummaging: bool = false
var _time: float = 0.0
var _rustle_timer: float = 0.4


func setup(owner_node: Node2D, anim_sprite: AnimatedSprite2D, tool_pivot: Node2D, offhand_pivot: Node2D = null) -> void:
	_owner = owner_node
	_anim_sprite = anim_sprite
	_tool_pivot = tool_pivot
	_offhand_pivot = offhand_pivot

	_prop_root = Node2D.new()
	_prop_root.name = "BackpackRummageProp"
	_prop_root.visible = false
	_owner.add_child(_prop_root)

	var shadow := Sprite2D.new()
	var sh_img := Image.create(10, 3, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.18, 0.12, 0.16, 0.28))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0.0, 2.0)
	shadow.z_index = -1
	_prop_root.add_child(shadow)

	_prop_sprite = Sprite2D.new()
	_prop_sprite.texture = BACKPACK_TEX
	_prop_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_prop_sprite.scale = Vector2(0.74, 0.74)
	_prop_sprite.position = Vector2(0.0, -3.0)
	_prop_root.add_child(_prop_sprite)


func update(delta: float, should_rummage: bool, dir_name: String, facing_left: bool) -> void:
	if not should_rummage:
		if is_rummaging:
			is_rummaging = false
			_time = 0.0
			if _prop_root:
				_prop_root.visible = false
			if _anim_sprite:
				_anim_sprite.scale = Vector2.ONE
			if _tool_pivot:
				_tool_pivot.visible = true
			if _offhand_pivot:
				_offhand_pivot.visible = true
		return

	if not is_rummaging:
		is_rummaging = true
		_time = 0.0
		_rustle_timer = 0.25
		if _prop_root:
			_prop_root.visible = true
		if _tool_pivot:
			_tool_pivot.visible = false
		if _offhand_pivot:
			_offhand_pivot.visible = false

	_time += delta
	_rustle_timer -= delta
	if _rustle_timer <= 0.0:
		_rustle_timer = randf_range(1.4, 2.5)
		AudioManager.play_sfx("dust_off", 0.24, -19.0)

	# Play crouched idle frame with rhythmic rummaging squash/bob
	var crouch_anim := StringName("crouch_idle_" + dir_name)
	if _anim_sprite:
		if _anim_sprite.animation != crouch_anim or not _anim_sprite.is_playing():
			_anim_sprite.play(crouch_anim)
		var pulse := sin(_time * 8.5)
		_anim_sprite.scale = Vector2(1.0 + pulse * 0.045, 1.0 - pulse * 0.05)

	# Position the open backpack right in front of the crouched player and rock it softly
	if _prop_root and _prop_sprite:
		var side := -1.0 if facing_left else 1.0
		match dir_name:
			"up", "up_side":
				_prop_root.position = Vector2(side * 4.0, -5.0)
				_prop_root.z_index = -1
			"side":
				_prop_root.position = Vector2(side * 8.0, 1.5)
				_prop_root.z_index = 2
			_:
				_prop_root.position = Vector2(side * 5.0, 4.5)
				_prop_root.z_index = 2
		var wiggle := sin(_time * 9.5)
		_prop_sprite.rotation = wiggle * 0.14
		_prop_sprite.scale = Vector2(0.74 + absf(wiggle) * 0.06, 0.74 - absf(wiggle) * 0.05)
