class_name PlayerBackVisuals
extends RefCounted
## Renders the hero's equipped backpack on the back and a subtle +1..2px animated extension
## of the hero's tiny coral scarf/capelet (walk & run flutter) that works cleanly with or
## without a backpack while overlapping only a few top pixels of the backpack.

const CANVAS_SIZE := 24
const PALETTE := {
	"O": Color(0.271, 0.180, 0.235, 1.0), # #452E3C hero outline
	"C": Color(1.000, 0.541, 0.502, 1.0), # #FF8A80 hero scarf/capelet coral
	"L": Color(1.000, 0.690, 0.651, 1.0), # #FFB0A6 coral highlight
	"S": Color(0.878, 0.396, 0.369, 1.0), # #E0655E coral shadow
	"b": Color(0.722, 0.451, 0.267, 1.0), # #B87344 backpack leather
	"h": Color(0.851, 0.604, 0.376, 1.0), # #D99A60 leather highlight
	"d": Color(0.541, 0.306, 0.176, 1.0), # #8A4E2D leather shadow
	"g": Color(0.424, 0.651, 0.353, 1.0), # #6CA65A green bedroll
	"G": Color(0.584, 0.788, 0.482, 1.0), # #95C97B bedroll highlight
	"k": Color(0.949, 0.792, 0.322, 1.0), # #F2CA52 gold clasp
}

static var _textures_ready: bool = false
static var _cape_frames: Dictionary = {} # dir_name -> { "idle": [...], "walk": [...], "run": [...] }
static var _backpack_textures: Dictionary = {} # dir_name -> Texture2D


static func clear_shared_caches() -> void:
	_cape_frames.clear()
	_backpack_textures.clear()
	_textures_ready = false

var _owner: Node2D
var _anim_sprite: AnimatedSprite2D
var _cape_sprite: Sprite2D
var _backpack_sprite: Sprite2D

var _anim_time: float = 0.0
var _current_state: String = "idle"
var _current_frame: int = 0
var _current_dir: String = "down"


func setup(owner_node: Node2D, anim_sprite: AnimatedSprite2D) -> void:
	_owner = owner_node
	_anim_sprite = anim_sprite
	_ensure_textures()

	_backpack_sprite = Sprite2D.new()
	_backpack_sprite.name = "HeroBackpackSprite"
	_backpack_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_backpack_sprite.centered = true
	_backpack_sprite.position = Vector2(0.0, -4.0)
	_backpack_sprite.visible = false
	_owner.add_child(_backpack_sprite)

	_cape_sprite = Sprite2D.new()
	_cape_sprite.name = "HeroCapeSprite"
	_cape_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cape_sprite.centered = true
	_cape_sprite.position = Vector2(0.0, -4.0)
	_owner.add_child(_cape_sprite)


func is_backpack_visible() -> bool:
	return _backpack_sprite != null and _backpack_sprite.visible


func is_cape_visible() -> bool:
	return _cape_sprite != null and _cape_sprite.visible


func get_cape_anim_state() -> String:
	return _current_state


func get_cape_frame_index() -> int:
	return _current_frame


func update(delta: float, ctx: Dictionary) -> void:
	if _cape_sprite == null or _backpack_sprite == null:
		return

	var dir_name := String(ctx.get("dir_name", "down"))
	var flip_h := bool(ctx.get("flip_h", false))
	var z_height := float(ctx.get("z_height", 0.0))
	var is_moving := bool(ctx.get("is_moving", false))
	var is_running := bool(ctx.get("is_running", false))
	var is_crouching := bool(ctx.get("is_crouching", false))
	var is_sitting := bool(ctx.get("is_sitting", false))
	var is_sleeping := bool(ctx.get("is_sleeping", false))
	var is_rummaging := bool(ctx.get("is_rummaging", false))
	var hide_all := bool(ctx.get("hide_all", false))
	var has_backpack := bool(ctx.get("has_backpack", false))

	if hide_all or is_sleeping:
		_cape_sprite.visible = false
		_backpack_sprite.visible = false
		return

	_current_dir = dir_name
	var next_state := "idle"
	if is_running and is_moving:
		next_state = "run"
	elif is_moving:
		next_state = "walk"
	if next_state != _current_state:
		_current_state = next_state
		_anim_time = 0.0

	var dir_cape_dict: Dictionary = _cape_frames.get(dir_name, {})
	var frames: Array = dir_cape_dict.get(_current_state, [])

	# Sync directly with the hero's walk/run sprite frame when available so the tiny scarf tail
	# stays pixel-locked to the built-in scarf collar in player_sheet.png.
	var anim_name := String(_anim_sprite.animation) if _anim_sprite else ""
	if not frames.is_empty():
		if (_current_state == "walk" and anim_name.begins_with("walk_")) or (_current_state == "run" and anim_name.begins_with("run_")):
			_current_frame = _anim_sprite.frame % frames.size()
		else:
			var fps := 10.0 if _current_state == "run" else (7.0 if _current_state == "walk" else 2.0)
			_anim_time += delta * fps
			_current_frame = int(floor(_anim_time)) % frames.size()
	else:
		_current_frame = 0

	var base_y := -4.0 - z_height
	var posture_y := 2.0 if (is_crouching or is_rummaging) else (1.5 if is_sitting else 0.0)
	var sprite_pos := Vector2(0.0, base_y + posture_y)
	var sprite_scale := _anim_sprite.scale if _anim_sprite else Vector2.ONE

	# Backpack layer (only when equipped and not currently placed on the ground for rummaging)
	var show_bp := has_backpack and not is_rummaging
	_backpack_sprite.visible = show_bp
	if show_bp:
		_backpack_sprite.texture = _backpack_textures.get(dir_name, _backpack_textures["down"])
		_backpack_sprite.flip_h = flip_h
		_backpack_sprite.position = sprite_pos
		_backpack_sprite.scale = sprite_scale

	# Tiny scarf/capelet extension (+1..2px longer than original, animated in walk & run)
	var active_tex: Texture2D = frames[_current_frame] if not frames.is_empty() else null
	_cape_sprite.visible = active_tex != null
	if active_tex != null:
		_cape_sprite.texture = active_tex
		_cape_sprite.flip_h = flip_h
		_cape_sprite.position = sprite_pos
		_cape_sprite.scale = sprite_scale

	# Clean pixel depth order relative to AnimatedSprite2D (z_index = 0):
	# - Facing up / up_side / side: backpack sits snugly on the back (z=1) and the tiny scarf tail
	#   sits at z=2, naturally overlapping only a few top pixels of the backpack without hiding it.
	# - Facing down / down_side: backpack peeks behind shoulders (z=-1) and any side scarf tail
	#   trails behind at z=-1/-2.
	match dir_name:
		"up", "up_side", "side":
			_backpack_sprite.z_index = 1
			_cape_sprite.z_index = 2
		_:
			_backpack_sprite.z_index = -1
			_cape_sprite.z_index = -1


static func _ensure_textures() -> void:
	if _textures_ready:
		return
	_textures_ready = true

	# --- CUTE BACKPACK ON BACK (5 base directions; left uses flip_h) ---
	_backpack_textures["up"] = _build_tex([
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		".........OOOOOO.........",
		"........OgGGggGO........",
		"........OhhhhhhO........",
		"........ObbbbbbO........",
		"........ObbkkbbO........",
		"........OddbbddO........",
		".........OOOOOO.........",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
	])

	_backpack_textures["up_side"] = _build_tex([
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........OOOOO...........",
		".......OgGGggO..........",
		".......OhhhhhO..........",
		".......ObkbbbO..........",
		".......ObbbbbO..........",
		".......OddbbdO..........",
		"........OOOOO...........",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
	])

	_backpack_textures["side"] = _build_tex([
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		".......OOOO.............",
		"......OgGggO............",
		"......OhhhhO............",
		"......OkbbbO............",
		"......ObbbbO............",
		"......OddbdO............",
		".......OOOO.............",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
	])

	_backpack_textures["down_side"] = _build_tex([
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		".......OOO..............",
		"......OgGgO.............",
		"......OhhhO.............",
		"......ObbbO.............",
		"......ObbdO.............",
		".......OOO..............",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
	])

	_backpack_textures["down"] = _build_tex([
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		".......OO......OO.......",
		"......OgO......OgO......",
		"......OhO......OhO......",
		"......ObO......ObO......",
		".......OO......OO.......",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
		"........................",
	])

	# --- TINY SCARF / MINI-CAPELET (+1..2px longer than original player_sheet scarf) ---
	# Facing UP (original triangle was y=12..14; now y=12..15 idle/walk, y=12..16 fluttering tip in run!)
	_cape_frames["up"] = {
		"idle": [
			_make_mini_up(0, 12, false),
			_make_mini_up(0, 12, true),
		],
		"walk": [
			_make_mini_up(-1, 12, false),
			_make_mini_up(0, 13, false),
			_make_mini_up(1, 12, false),
			_make_mini_up(0, 13, true),
		],
		"run": [
			_make_mini_up(-1, 12, true),
			_make_mini_up(0, 13, true),
			_make_mini_up(1, 12, true),
			_make_mini_up(0, 13, true),
		],
	}

	# Facing UP_SIDE (original tail was 1px at x=7, y=13 in walk; x=5..7, y=10..12 in run)
	_cape_frames["up_side"] = {
		"idle": [
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 13), Vector2i(7, 13)]),
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 13), Vector2i(7, 13), Vector2i(6, 14)]),
		],
		"walk": [
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 13), Vector2i(5, 13)]),
			_make_mini_tail([Vector2i(8, 13), Vector2i(7, 13), Vector2i(6, 14), Vector2i(7, 14)]),
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 13), Vector2i(5, 14)]),
			_make_mini_tail([Vector2i(8, 13), Vector2i(7, 13), Vector2i(6, 13), Vector2i(5, 14)]),
		],
		"run": [
			_make_mini_tail([Vector2i(7, 11), Vector2i(6, 11), Vector2i(5, 11), Vector2i(4, 12), Vector2i(3, 12)]),
			_make_mini_tail([Vector2i(7, 10), Vector2i(6, 10), Vector2i(5, 11), Vector2i(4, 11), Vector2i(3, 11)]),
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 12), Vector2i(5, 12), Vector2i(4, 13), Vector2i(3, 12)]),
			_make_mini_tail([Vector2i(7, 10), Vector2i(6, 11), Vector2i(5, 11), Vector2i(4, 11), Vector2i(3, 12)]),
		],
	}

	# Facing SIDE (extends original 1px scarf tail by just 1-2px; streams 2px further back in run!)
	_cape_frames["side"] = {
		"idle": [
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 12), Vector2i(6, 13)]),
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 12), Vector2i(5, 13)]),
		],
		"walk": [
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 12), Vector2i(5, 13)]),
			_make_mini_tail([Vector2i(8, 13), Vector2i(7, 13), Vector2i(6, 13), Vector2i(5, 14)]),
			_make_mini_tail([Vector2i(8, 12), Vector2i(7, 12), Vector2i(6, 12), Vector2i(5, 12), Vector2i(4, 13)]),
			_make_mini_tail([Vector2i(8, 13), Vector2i(7, 13), Vector2i(6, 13), Vector2i(5, 13)]),
		],
		"run": [
			_make_mini_tail([Vector2i(7, 11), Vector2i(6, 11), Vector2i(5, 11), Vector2i(4, 11), Vector2i(3, 12)]),
			_make_mini_tail([Vector2i(7, 10), Vector2i(6, 10), Vector2i(5, 10), Vector2i(4, 11), Vector2i(3, 11)]),
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 12), Vector2i(5, 12), Vector2i(4, 12), Vector2i(3, 11)]),
			_make_mini_tail([Vector2i(7, 10), Vector2i(6, 10), Vector2i(5, 11), Vector2i(4, 11), Vector2i(3, 12)]),
		],
	}

	# Facing DOWN_SIDE (tiny trailing ribbon behind neck/shoulder, +1..2px)
	_cape_frames["down_side"] = {
		"idle": [
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 13), Vector2i(6, 14)]),
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 13), Vector2i(5, 14)]),
		],
		"walk": [
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 13), Vector2i(5, 13)]),
			_make_mini_tail([Vector2i(7, 13), Vector2i(6, 14), Vector2i(5, 14)]),
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 13), Vector2i(5, 14)]),
			_make_mini_tail([Vector2i(7, 13), Vector2i(6, 13), Vector2i(5, 14)]),
		],
		"run": [
			_make_mini_tail([Vector2i(6, 11), Vector2i(5, 11), Vector2i(4, 12), Vector2i(3, 12)]),
			_make_mini_tail([Vector2i(6, 11), Vector2i(5, 11), Vector2i(4, 11), Vector2i(3, 12)]),
			_make_mini_tail([Vector2i(6, 12), Vector2i(5, 12), Vector2i(4, 12), Vector2i(3, 13)]),
			_make_mini_tail([Vector2i(6, 11), Vector2i(5, 12), Vector2i(4, 12), Vector2i(3, 12)]),
		],
	}

	# Facing DOWN (no big cape behind legs — only tiny 1..2px scarf tip peeking out when running!)
	_cape_frames["down"] = {
		"idle": [],
		"walk": [],
		"run": [
			_make_mini_tail([Vector2i(7, 12), Vector2i(6, 12), Vector2i(5, 13)]),
			_make_mini_tail([Vector2i(16, 13), Vector2i(17, 13), Vector2i(18, 12)]),
			_make_mini_tail([Vector2i(16, 12), Vector2i(17, 12), Vector2i(18, 13)]),
			_make_mini_tail([Vector2i(16, 13), Vector2i(17, 13), Vector2i(18, 12)]),
		],
	}


static func _make_mini_up(sway_x: int, top_y: int, extra_tip: bool) -> Texture2D:
	# Petite scarf/capelet triangle on upper back matching player_sheet's soft un-boxed coral style,
	# extending just 1-2px lower while covering only ~7-9 top pixels of the backpack (leaving the
	# green bedroll sides, leather body, and golden buckle fully visible).
	var img := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGBA8)
	# Row 0 (collar join): 4 px centered
	for x in range(10, 14):
		img.set_pixel(x, top_y, PALETTE["L"] if (x == 11 or x == 12) else PALETTE["C"])
	# Row 1: 2-3 px tapering down
	var mid_x := clampi(11 + sway_x, 10, 12)
	img.set_pixel(mid_x, top_y + 1, PALETTE["C"])
	img.set_pixel(mid_x + 1, top_y + 1, PALETTE["S"])
	# Row 2 (+1..2px fluttering tip)
	var tip_x := clampi(11 + sway_x, 10, 13)
	img.set_pixel(tip_x, top_y + 2, PALETTE["S"])
	if extra_tip:
		img.set_pixel(clampi(tip_x + (1 if sway_x >= 0 else -1), 10, 13), top_y + 2, PALETTE["S"])
		img.set_pixel(tip_x, top_y + 3, PALETTE["S"])
	return ImageTexture.create_from_image(img)


static func _make_mini_tail(pixels: Array[Vector2i]) -> Texture2D:
	var img := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGBA8)
	for i in range(pixels.size()):
		var p: Vector2i = pixels[i]
		if p.x >= 1 and p.x < CANVAS_SIZE - 1 and p.y >= 1 and p.y < CANVAS_SIZE - 1:
			var col_key := "L" if i == 0 else ("S" if i >= pixels.size() - 1 else "C")
			img.set_pixel(p.x, p.y, PALETTE[col_key])
	return _finalize_outlined(img, false)


static func _finalize_outlined(src: Image, skip_top_collar: bool) -> Texture2D:
	var out := src.duplicate() as Image
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y in range(CANVAS_SIZE):
		for x in range(CANVAS_SIZE):
			if src.get_pixel(x, y).a > 0.0:
				continue
			if skip_top_collar and y < 12 and x >= 9 and x <= 14:
				continue
			for d: Vector2i in dirs:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and nx < CANVAS_SIZE and ny >= 0 and ny < CANVAS_SIZE:
					if src.get_pixel(nx, ny).a > 0.0:
						out.set_pixel(x, y, PALETTE["O"])
						break
	return ImageTexture.create_from_image(out)


static func _build_tex(rows: Array[String]) -> Texture2D:
	var img := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(mini(CANVAS_SIZE, rows.size())):
		var line := rows[y]
		for x in range(mini(CANVAS_SIZE, line.length())):
			var ch := line.substr(x, 1)
			if PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	return ImageTexture.create_from_image(img)
