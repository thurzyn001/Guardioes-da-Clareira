class_name SouthBeachBorder
extends Node2D
## Builds the southern coastal beach boundary extending past the camera edges:
## organic grass-to-sand transition, wet shoreline, craggy left & right sea cliffs,
## variable multi-phase ocean waves (swell -> curl -> surge -> recede) with dedicated
## cliff impact splashes & audio on the Sea ("Mar") bus, breakable coastal resources,
## collectible shells, walkable mini pier with broken boat ([WIP] repair), water-fear
## boundary (no wall bonk), Wilson easter egg, castaway bottle letter, and calm fauna.

const PALM_TEX := preload("res://assets/sprites/palm_tree.png")
const PALM_ALT_TEX := preload("res://assets/sprites/palm_tree_alt.png")
const PALM_LEAF_TEX := preload("res://assets/sprites/falling_palm_leaf.png")
const BEACH_ROCK_TEX := preload("res://assets/sprites/beach_rock.png")
const SEA_CLIFF_LEFT_TEX := preload("res://assets/sprites/sea_cliff_left.png")
const SEA_CLIFF_RIGHT_TEX := preload("res://assets/sprites/sea_cliff_right.png")
const LIGHTHOUSE_TEX := preload("res://assets/sprites/lighthouse.png")
const BROKEN_STAIRS_TEX := preload("res://assets/sprites/broken_stairs.png")
const FLORA_SHEET := preload("res://assets/sprites/beach_flora_sheet.png")
const BOAT_TEX := preload("res://assets/sprites/pier_boat.png")
const PIER_POST_TEX := preload("res://assets/sprites/pier_lantern_post.png")
const WILSON_TEX := preload("res://assets/sprites/wilson.png")
const BOTTLE_TEX := preload("res://assets/sprites/bottle_letter.png")
const OCEAN_STREAM := preload("res://assets/audio/ambient/ocean_waves.wav")

const TREE_SCENE := preload("res://scenes/tree.tscn")
const ROCK_SCENE := preload("res://scenes/rock.tscn")
const GRASS_TUFT_SCENE := preload("res://scenes/grass_tuft.tscn")

const CrabScript := preload("res://scripts/critter_crab.gd")
const FishScript := preload("res://scripts/critter_fish.gd")
const SeagullScript := preload("res://scripts/critter_seagull.gd")
const BeachShellScript := preload("res://scripts/beach_shell.gd")
const BrokenBoatModalScript := preload("res://scripts/broken_boat_modal.gd")
const ReaderModalScript := preload("res://scripts/lore_reader_modal.gd")
const WorldKeyPromptScript := preload("res://scripts/world_key_prompt.gd")
const WorldLayoutScript := preload("res://scripts/world_layout.gd")

const SAND_START_Y: float = WorldLayoutScript.SAND_START_Y
const SHORELINE_Y: float = WorldLayoutScript.SHORELINE_Y
const PIER_HALF_WIDTH: float = 24.0
const PIER_START_Y: float = 438.0
const PIER_END_Y: float = 524.0
const BORDER_HALF_X: float = 820.0

const LEFT_CLIFF_IMPACT := Vector2(-418.0, 504.0)
const RIGHT_CLIFF_IMPACT := Vector2(418.0, 504.0)
# Exact seaward rock collision points along the left cliff (mirrored to +x for right cliff),
# ordered from deepest protruding sea-stacks inward so waves roll & crash naturally across the headland!
const CLIFF_IMPACT_POINTS_LEFT: Array[Vector2] = [
	Vector2(-456.0, 520.0),
	Vector2(-604.0, 514.0),
	Vector2(-524.0, 516.0),
	Vector2(-406.0, 504.0),
	Vector2(-688.0, 512.0),
	Vector2(-384.0, 484.0),
]

const MAX_CRABS: int = 1
const MAX_FISH: int = 3
const MAX_SEAGULLS: int = 1

const BOTTLE_ITEM_ID := "bottle_castaway"
const BOTTLE_TITLE := "Carta na Garrafa"
const BOTTLE_SUBTITLE := "Encontrada na areia molhada da praia"
const BOTTLE_TEXT := """\"Dia 14 à deriva — se alguém achar esta garrafa,
saiba que a maré empurrou meu barco até este porto,
mas o casco rachou nas pedras da costa
e não sobrou vela nem corda pra voltar.

Tentei seguir pro norte, mas o muro e os olhos
no meio dos pinheiros me fizeram recuar.
Se fores consertar o barco um dia, viajante,
junta boa madeira, seiva — e coragem pro mar.\""""

const PALM_SPOTS: Array[Vector2] = [
	Vector2(-326.0, 392.0),
	Vector2(-244.0, 388.0),
	Vector2(-158.0, 410.0),
	Vector2(-76.0, 390.0),
	Vector2(76.0, 392.0),
	Vector2(162.0, 410.0),
	Vector2(248.0, 390.0),
	Vector2(328.0, 394.0),
]

const BEACH_ROCK_SPOTS: Array[Vector2] = [
	Vector2(-298.0, 434.0),
	Vector2(-208.0, 438.0),
	Vector2(-114.0, 432.0),
	Vector2(136.0, 434.0),
	Vector2(304.0, 436.0),
]

const BEACH_GRASS_SPOTS: Array[Vector2] = [
	Vector2(-306.0, 382.0),
	Vector2(-216.0, 380.0),
	Vector2(-124.0, 388.0),
	Vector2(124.0, 386.0),
	Vector2(220.0, 380.0),
	Vector2(310.0, 386.0),
]

const SHELL_SPOTS: Array[Vector2] = [
	Vector2(-276.0, 442.0),
	Vector2(-150.0, 444.0),
	Vector2(96.0, 442.0),
	Vector2(204.0, 436.0),
	Vector2(328.0, 442.0),
]

var _wave_time: float = 0.0
var _waves_layer: Node2D
var _cliff_splash_layer: Node2D
var _active_waves: Array[Dictionary] = []
var _cliff_splashes: Array[Dictionary] = []
var _cliff_foam_boost_left: float = 0.0
var _cliff_foam_boost_right: float = 0.0
var _next_wave_timer: float = 1.4
var _last_wave_interval: float = 1.4
var _wave_rng := RandomNumberGenerator.new()

var _boat_sprite: Sprite2D
var _boat_base_pos := Vector2(46.0, 496.0)
var _boat_prompt: WorldKeyPrompt
var _boat_near: bool = false
var _boat_modal: BrokenBoatModal
var _stairs_node: Node2D
var _stairs_prompt: WorldKeyPrompt
var _stairs_near: bool = false
var _stairs_modal: BrokenBoatModal
var _lighthouse_node: Sprite2D
var _rope_layer: Node2D
var _lantern_halo: Sprite2D
var _sparkle_seeds: Array[Dictionary] = []
var _pier_perch_spots: Array[Vector2] = [
	Vector2(-21.0, 464.0),
	Vector2(21.0, 464.0),
	Vector2(-21.0, 514.0),
	Vector2(21.0, 514.0),
]

var _water_warn_label: Label
var _water_warn_timer: float = 0.0

var _wilson_node: Node2D
var _wilson_prompt: WorldKeyPrompt
var _wilson_speech: Label
var _wilson_near: bool = false
var _wilson_speech_timer: float = 0.0

var _bottle_node: Node2D
var _bottle_glint: Sprite2D
var _bottle_prompt: WorldKeyPrompt
var _bottle_near: bool = false
var _bottle_collected: bool = false
var _bottle_reader_open: bool = false
var _owned_bottle_reader: LoreReaderModal = null

var _ocean_player: AudioStreamPlayer
var _crab_timer: float = 8.0
var _fish_timer: float = 6.0
var _seagull_timer: float = 12.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_to_group("south_beach_border")
	y_sort_enabled = true
	_wave_rng.randomize()
	_init_wave_sparkles()
	_build_ocean_backdrop()
	_build_sand_strip()
	_build_waves_layer()
	_build_water_and_pier_colliders()
	_build_sea_cliffs()
	_build_mini_pier()
	if not (MultiplayerManager and MultiplayerManager.is_client()):
		_build_breakable_beach_resources()
	_build_subtle_decor()
	_build_wilson_easter_egg()
	_build_castaway_bottle()
	_build_water_warning_label()
	_build_ocean_audio()

	# Seed 2 staggered waves so the ocean already has natural depth upon arrival
	spawn_wave("medium", "full", 565.0)
	spawn_wave("gentle", "right", 625.0)
	_next_wave_timer = _pick_next_wave_interval()

	if Inventory and not Inventory.important_items_changed.is_connected(_sync_bottle_visibility):
		Inventory.important_items_changed.connect(_sync_bottle_visibility)
	_sync_bottle_visibility()
	_spawn_initial_beach_fauna.call_deferred()


func _exit_tree() -> void:
	if _ocean_player:
		_ocean_player.stop()
		_ocean_player.stream = null
	if Inventory and Inventory.important_items_changed.is_connected(_sync_bottle_visibility):
		Inventory.important_items_changed.disconnect(_sync_bottle_visibility)


func _init_wave_sparkles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90917
	for _i in range(26):
		_sparkle_seeds.append({
			"x": rng.randf_range(-580.0, 580.0),
			"y": rng.randf_range(SHORELINE_Y + 26.0, SHORELINE_Y + 185.0),
			"speed": rng.randf_range(0.8, 1.7),
			"phase": rng.randf_range(0.0, TAU),
			"w": rng.randi_range(4, 8),
		})


func _shore_curve_y(wx: float) -> float:
	return SHORELINE_Y + sin(wx * 0.011) * 4.0 + cos(wx * 0.027) * 2.0


func _build_ocean_backdrop() -> void:
	var shallow := ColorRect.new()
	shallow.position = Vector2(-BORDER_HALF_X - 80.0, SHORELINE_Y - 6.0)
	shallow.size = Vector2((BORDER_HALF_X + 80.0) * 2.0, 58.0)
	shallow.color = Color(0.22, 0.70, 0.78, 1.0)
	shallow.z_index = -9
	add_child(shallow)

	var mid_sea := ColorRect.new()
	mid_sea.position = Vector2(-BORDER_HALF_X - 80.0, SHORELINE_Y + 50.0)
	mid_sea.size = Vector2((BORDER_HALF_X + 80.0) * 2.0, 74.0)
	mid_sea.color = Color(0.14, 0.54, 0.70, 1.0)
	mid_sea.z_index = -9
	add_child(mid_sea)

	var deep_sea := ColorRect.new()
	deep_sea.position = Vector2(-BORDER_HALF_X - 80.0, SHORELINE_Y + 122.0)
	deep_sea.size = Vector2((BORDER_HALF_X + 80.0) * 2.0, 260.0)
	deep_sea.color = Color(0.09, 0.38, 0.56, 1.0)
	deep_sea.z_index = -9
	add_child(deep_sea)


func _build_sand_strip() -> void:
	var tw := 256
	var th := 112
	var img := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 202655

	var sand_hi := Color(0.96, 0.88, 0.66, 1.0)
	var sand_mid := Color(0.91, 0.80, 0.55, 1.0)
	var sand_warm := Color(0.86, 0.73, 0.48, 1.0)
	var wet_sand := Color(0.75, 0.60, 0.39, 1.0)
	var wet_dark := Color(0.66, 0.51, 0.33, 1.0)

	for x in range(tw):
		var u := float(x) / float(tw)
		var top_edge := 10.0 + sin(u * TAU * 2.0) * 3.5 + cos(u * TAU * 3.0) * 2.0
		var shore_edge := 98.0 + sin(u * TAU * 1.0) * 3.5 + cos(u * TAU * 3.0) * 1.8
		var wet_start := shore_edge - 16.0
		for y in range(th):
			var fy := float(y)
			if fy < top_edge - 4.0 or fy > shore_edge + 1.0:
				continue
			if fy < top_edge + 5.0:
				var blend := clampf((fy - (top_edge - 4.0)) / 9.0, 0.0, 1.0)
				var bayer := ((x & 1) + ((y & 1) * 2)) / 4.0
				if blend < bayer + rng.randf_range(-0.12, 0.12):
					continue

			var col := sand_mid
			if fy >= wet_start:
				var wet_t := clampf((fy - wet_start) / 16.0, 0.0, 1.0)
				col = wet_sand if wet_t < 0.55 else wet_dark
				if rng.randf() < 0.08:
					col = sand_warm
			else:
				var r := rng.randf()
				if r < 0.14:
					col = sand_hi
				elif r < 0.28:
					col = sand_warm
			img.set_pixel(x, y, col)

	var sand_tex := ImageTexture.create_from_image(img)
	var start_x := -896.0
	while start_x < 896.0:
		var seg := Sprite2D.new()
		seg.texture = sand_tex
		seg.centered = false
		seg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		seg.position = Vector2(start_x, SAND_START_Y - 12.0)
		seg.z_index = -8
		add_child(seg)
		start_x += float(tw)

	# Sandy footpath leading to the Mini Pier
	var path_w := 44
	var path_h := 96
	var pimg := Image.create(path_w, path_h, false, Image.FORMAT_RGBA8)
	pimg.fill(Color(0, 0, 0, 0))
	rng.seed = 44519
	for y in range(path_h):
		var v := float(y) / float(path_h)
		var half_w := lerpf(11.0, 16.0, v)
		var wobble := sin(v * PI * 1.6) * 2.5
		for x in range(path_w):
			var dx := absf(float(x) - (path_w * 0.5 + wobble))
			if dx <= half_w:
				var col := Color(0.84, 0.72, 0.49, 0.82)
				if rng.randf() < 0.12:
					col = Color(0.75, 0.62, 0.42, 0.82)
				if v < 0.22:
					col.a *= v / 0.22
				pimg.set_pixel(x, y, col)
	var path_spr := Sprite2D.new()
	path_spr.texture = ImageTexture.create_from_image(pimg)
	path_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	path_spr.position = Vector2(0.0, 396.0)
	path_spr.z_index = -7
	add_child(path_spr)


func _build_waves_layer() -> void:
	_waves_layer = Node2D.new()
	_waves_layer.name = "OceanWavesLayer"
	_waves_layer.z_index = -7
	_waves_layer.draw.connect(_draw_ocean_waves)
	add_child(_waves_layer)

	_cliff_splash_layer = Node2D.new()
	_cliff_splash_layer.name = "CliffSplashLayer"
	_cliff_splash_layer.z_index = 6
	_cliff_splash_layer.draw.connect(_draw_cliff_splashes)
	add_child(_cliff_splash_layer)


func _build_sea_cliffs() -> void:
	# Monolithic seamless left coastal cliff headland (400x230 -> world x=-772..-372, y=316..546, zero seams!)
	var left_cliff := StaticBody2D.new()
	left_cliff.name = "SeaCliffLeft"
	left_cliff.collision_layer = 1
	left_cliff.collision_mask = 0
	left_cliff.position = Vector2(-464.0, 388.0)
	left_cliff.add_to_group("sea_cliffs")
	add_child(left_cliff)

	var l_spr := Sprite2D.new()
	l_spr.texture = SEA_CLIFF_LEFT_TEX
	l_spr.centered = false
	l_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	l_spr.position = Vector2(-308.0, -72.0) # World top-left = (-772, 316)
	left_cliff.add_child(l_spr)

	# Stepped colliders hugging the inaccessible cliff headland, lighthouse plateau, and broken stairs
	_add_collider(left_cliff, Vector2(-125.0, 44.0), Vector2(366.0, 206.0)) # Main plateau & sea cliff (-772..-406, 329..535)
	_add_collider(left_cliff, Vector2(66.0, 34.0), Vector2(24.0, 56.0))     # Upper-east diagonal slope (-410..-386, 394..450)
	_add_collider(left_cliff, Vector2(74.0, 74.0), Vector2(36.0, 84.0))     # Lower-east cliff base & broken stairs (-408..-372, 420..504)

	# Grand Coastal Lighthouse anchored solidly on the left cliff plateau (104x168; base at -468, 400; spire to y=237)
	_lighthouse_node = Sprite2D.new()
	_lighthouse_node.name = "CoastalLighthouse"
	_lighthouse_node.texture = LIGHTHOUSE_TEX
	_lighthouse_node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_lighthouse_node.position = Vector2(-468.0, 400.0)
	_lighthouse_node.offset = Vector2(2.0, -80.0)
	add_child(_lighthouse_node)

	# Physically connected broken cliffside staircase linking the beach sand (-369, 434) directly up to the lighthouse porch (-434, 386)
	_stairs_node = Node2D.new()
	_stairs_node.name = "LighthouseBrokenStairs"
	_stairs_node.position = Vector2(-369.0, 434.0)
	_stairs_node.add_to_group("lighthouse_stairs")
	add_child(_stairs_node)

	var stairs_spr := Sprite2D.new()
	stairs_spr.texture = BROKEN_STAIRS_TEX
	stairs_spr.centered = false
	stairs_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stairs_spr.position = Vector2(-72.0, -58.0) # World top-left = (-438, 374), locking top step into lighthouse stone porch!
	_stairs_node.add_child(stairs_spr)

	_stairs_prompt = WorldKeyPromptScript.new()
	_stairs_prompt.set_anchor_pos(Vector2(-10.0, -34.0))
	_stairs_node.add_child(_stairs_prompt)

	_stairs_modal = BrokenBoatModalScript.new()
	_stairs_modal.configure(
		"Acesso ao Farol (Quebrado)",
		"A escada que leva até a porta do farol cedeu com a maresia. No futuro, após consertar o acesso, será possível entrar no farol.",
		BROKEN_STAIRS_TEX,
		[
			{"item_id": "wood", "label": "Madeira", "qty": 24, "wip": false},
			{"item_id": "stone", "label": "Pedra (apoio da base)", "qty": 18, "wip": false},
			{"item_id": "", "label": "Corda Náutica", "qty": 4, "wip": true},
			{"item_id": "", "label": "Pregos de Ferro", "qty": 16, "wip": true},
			{"item_id": "", "label": "Chave do Farol", "qty": 1, "wip": true},
		]
	)
	add_child(_stairs_modal)

	# Monolithic seamless right coastal cliff headland (400x230 -> world x=+372..+772, y=316..546, zero seams!)
	var right_cliff := StaticBody2D.new()
	right_cliff.name = "SeaCliffRight"
	right_cliff.collision_layer = 1
	right_cliff.collision_mask = 0
	right_cliff.position = Vector2(464.0, 388.0)
	right_cliff.add_to_group("sea_cliffs")
	add_child(right_cliff)

	var r_spr := Sprite2D.new()
	r_spr.texture = SEA_CLIFF_RIGHT_TEX
	r_spr.centered = false
	r_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r_spr.position = Vector2(-92.0, -72.0) # World top-left = (+372, 316)
	right_cliff.add_child(r_spr)

	_add_collider(right_cliff, Vector2(125.0, 44.0), Vector2(366.0, 206.0)) # Main plateau & sea cliff (+406..+772, 329..535)
	_add_collider(right_cliff, Vector2(-66.0, 34.0), Vector2(24.0, 56.0))   # Upper-west diagonal slope (+386..+410, 394..450)
	_add_collider(right_cliff, Vector2(-74.0, 74.0), Vector2(36.0, 84.0))   # Lower-west cliff base (+372..+408, 420..504)


func _pick_next_wave_interval() -> float:
	# Irregular natural ocean rhythm: sometimes a quick double set, sometimes a calm lull
	var roll := _wave_rng.randf()
	var interval := 3.0
	if roll < 0.28:
		interval = _wave_rng.randf_range(1.6, 2.5)
	elif roll < 0.72:
		interval = _wave_rng.randf_range(2.8, 4.4)
	else:
		interval = _wave_rng.randf_range(4.6, 6.6)
	_last_wave_interval = interval
	return interval


func spawn_wave(force_strength: String = "", force_span: String = "", start_y: float = 650.0) -> Dictionary:
	var strength := force_strength
	if strength.is_empty():
		var r := _wave_rng.randf()
		strength = "strong" if r < 0.30 else ("medium" if r < 0.72 else "gentle")

	var span_mode := force_span
	if span_mode.is_empty():
		var sr := _wave_rng.randf()
		span_mode = "full" if sr < 0.56 else ("left" if sr < 0.78 else "right")

	var min_x := -BORDER_HALF_X
	var max_x := BORDER_HALF_X
	if span_mode == "left":
		min_x = -BORDER_HALF_X
		max_x = _wave_rng.randf_range(80.0, 260.0)
	elif span_mode == "right":
		min_x = _wave_rng.randf_range(-260.0, -80.0)
		max_x = BORDER_HALF_X

	var speed := 36.0
	var curl_h := 4.0
	var surge_reach := 7.0
	var recede_dist := 14.0
	var curl_dur := 0.55
	var surge_dur := 0.85
	var recede_dur := 1.45
	if strength == "medium":
		speed = _wave_rng.randf_range(42.0, 48.0)
		curl_h = 6.0
		surge_reach = 12.0
		recede_dist = 19.0
		curl_dur = 0.62
		surge_dur = 1.00
		recede_dur = 1.65
	elif strength == "strong":
		speed = _wave_rng.randf_range(48.0, 56.0)
		curl_h = 8.5
		surge_reach = 17.5
		recede_dist = 24.0
		curl_dur = 0.70
		surge_dur = 1.18
		recede_dur = 1.95
	else:
		speed = _wave_rng.randf_range(33.0, 39.0)

	var hits_l: Array[bool] = []
	var hits_r: Array[bool] = []
	for _ci in range(CLIFF_IMPACT_POINTS_LEFT.size()):
		hits_l.append(false)
		hits_r.append(false)

	var wave := {
		"strength": strength,
		"span": span_mode,
		"min_x": min_x,
		"max_x": max_x,
		"y": start_y,
		"base_y": start_y,
		"phase": "swell", # swell -> curl -> surge -> recede
		"phase_t": 0.0,
		"speed": speed,
		"curl_h": curl_h,
		"curl_dur": curl_dur,
		"surge_reach": surge_reach,
		"surge_dur": surge_dur,
		"recede_dist": recede_dist,
		"recede_dur": recede_dur,
		"seed": _wave_rng.randf_range(0.0, TAU),
		"broke_sfx": false,
		"recede_sfx": false,
		"cliff_hit_left": false,
		"cliff_hit_right": false,
		"cliff_hits_left": hits_l,
		"cliff_hits_right": hits_r,
	}
	_active_waves.append(wave)
	return wave


func trigger_cliff_splash(side: String, intensity: float = 1.0, custom_origin: Vector2 = Vector2.INF, play_sfx: bool = true) -> void:
	var origin := custom_origin
	if origin == Vector2.INF:
		origin = LEFT_CLIFF_IMPACT if side == "left" else RIGHT_CLIFF_IMPACT
	var spray_dir_x := 1.0 if side == "left" else -1.0
	var droplets: Array[Dictionary] = []
	var count := int(round(lerpf(6.0, 22.0, clampf(intensity, 0.25, 1.35))))
	for _i in range(count):
		droplets.append({
			"ox": _wave_rng.randf_range(-16.0, 16.0),
			"oy": _wave_rng.randf_range(-4.0, 4.0),
			"vx": spray_dir_x * _wave_rng.randf_range(4.0, 34.0) * clampf(intensity, 0.4, 1.3) + _wave_rng.randf_range(-16.0, 16.0),
			"vy": -_wave_rng.randf_range(24.0, 74.0) * clampf(intensity, 0.35, 1.35),
			"size": 3.0 if (_wave_rng.randf() < 0.34 and intensity >= 0.75) else 2.0,
		})
	var runoff_streaks: Array[Dictionary] = []
	var streak_count := int(round(lerpf(2.0, 5.0, clampf(intensity, 0.3, 1.3))))
	for _s in range(streak_count):
		runoff_streaks.append({
			"ox": _wave_rng.randf_range(-14.0, 14.0),
			"h": _wave_rng.randf_range(6.0, 14.0) * clampf(intensity, 0.4, 1.25),
			"w": 2.0 if _wave_rng.randf() < 0.65 else 3.0,
		})
	_cliff_splashes.append({
		"side": side,
		"origin": origin,
		"intensity": intensity,
		"age": 0.0,
		"duration": lerpf(0.78, 1.48, clampf(intensity, 0.35, 1.3)),
		"droplets": droplets,
		"streaks": runoff_streaks,
	})
	if side == "left":
		_cliff_foam_boost_left = minf(1.0, maxf(_cliff_foam_boost_left, clampf(intensity * 0.85, 0.3, 1.0)))
	else:
		_cliff_foam_boost_right = minf(1.0, maxf(_cliff_foam_boost_right, clampf(intensity * 0.85, 0.3, 1.0)))
	if play_sfx:
		if intensity < 0.55:
			_play_sea_sfx_near("wave_break_soft", origin, 380.0, -14.0)
		else:
			_play_sea_sfx_near("rock_crash", origin, 460.0, lerpf(-9.5, -3.0, clampf(intensity, 0.0, 1.2) / 1.2))


func _play_sea_sfx_near(sfx_id: String, world_pos: Vector2, max_dist: float, peak_db: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		return
	var d := player.global_position.distance_to(world_pos)
	if d > max_dist:
		return
	var prox := 1.0 - clampf(d / max_dist, 0.0, 1.0)
	var vol := lerpf(-28.0, peak_db, prox * prox)
	AudioManager.play_sfx(sfx_id, 0.12, vol)


func _update_waves_and_splashes(delta: float) -> void:
	_cliff_foam_boost_left = maxf(0.0, _cliff_foam_boost_left - delta * 0.46)
	_cliff_foam_boost_right = maxf(0.0, _cliff_foam_boost_right - delta * 0.46)

	_next_wave_timer -= delta
	if _next_wave_timer <= 0.0 and _active_waves.size() < 4:
		spawn_wave()
		_next_wave_timer = _pick_next_wave_interval()

	var alive_waves: Array[Dictionary] = []
	for w in _active_waves:
		var phase := String(w["phase"])
		var strength := String(w["strength"])
		var min_x := float(w["min_x"])
		var max_x := float(w["max_x"])

		if phase == "swell":
			w["y"] = float(w["y"]) - float(w["speed"]) * delta
			var wy := float(w["y"])
			var seed_v := float(w["seed"])

			# Rolling physical wave collision across every protruding rock zone of BOTH coastal headlands!
			var base_int := 1.22 if strength == "strong" else (0.78 if strength == "medium" else 0.42)
			var hits_l: Array = w["cliff_hits_left"]
			var hits_r: Array = w["cliff_hits_right"]
			for ci in range(CLIFF_IMPACT_POINTS_LEFT.size()):
				var lp: Vector2 = CLIFF_IMPACT_POINTS_LEFT[ci]
				var bend_l := sin(lp.x * 0.015 + seed_v) * 4.0
				if not bool(hits_l[ci]) and min_x <= lp.x + 24.0 and (wy + bend_l) <= lp.y + 4.0:
					hits_l[ci] = true
					var play_audio := not bool(w["cliff_hit_left"])
					w["cliff_hit_left"] = true
					var zone_scale := 1.0 if ci <= 3 else 0.78
					trigger_cliff_splash("left", base_int * zone_scale, lp, play_audio)
				var rp := Vector2(-lp.x, lp.y)
				var bend_r := sin(rp.x * 0.015 + seed_v) * 4.0
				if not bool(hits_r[ci]) and max_x >= rp.x - 24.0 and (wy + bend_r) <= rp.y + 4.0:
					hits_r[ci] = true
					var play_audio_r := not bool(w["cliff_hit_right"])
					w["cliff_hit_right"] = true
					var zone_scale_r := 1.0 if ci <= 3 else 0.78
					trigger_cliff_splash("right", base_int * zone_scale_r, rp, play_audio_r)

			if wy <= SHORELINE_Y + 18.0:
				w["phase"] = "curl"
				w["phase_t"] = 0.0
				w["base_y"] = wy
		elif phase == "curl":
			w["phase_t"] = float(w["phase_t"]) + delta / float(w["curl_dur"])
			var ct := clampf(float(w["phase_t"]), 0.0, 1.0)
			w["y"] = lerpf(float(w["base_y"]), SHORELINE_Y + 2.0, ct)
			if ct >= 0.35 and not bool(w["broke_sfx"]):
				w["broke_sfx"] = true
				var mid_x := clampf((min_x + max_x) * 0.5, -300.0, 300.0)
				var sfx_key := "wave_break_strong" if strength == "strong" else "wave_break_soft"
				var peak := -5.0 if strength == "strong" else (-9.0 if strength == "medium" else -13.0)
				_play_sea_sfx_near(sfx_key, Vector2(mid_x, SHORELINE_Y), 380.0, peak)
			if ct >= 1.0:
				w["phase"] = "surge"
				w["phase_t"] = 0.0
				w["base_y"] = SHORELINE_Y + 2.0
		elif phase == "surge":
			w["phase_t"] = float(w["phase_t"]) + delta / float(w["surge_dur"])
			var st := clampf(float(w["phase_t"]), 0.0, 1.0)
			# Fast initial push up the wet sand, slowing gracefully to a stop at the apex
			var ease_out := 1.0 - pow(1.0 - st, 2.2)
			w["y"] = float(w["base_y"]) - float(w["surge_reach"]) * ease_out
			if st >= 1.0:
				w["phase"] = "recede"
				w["phase_t"] = 0.0
				w["base_y"] = float(w["y"])
		elif phase == "recede":
			w["phase_t"] = float(w["phase_t"]) + delta / float(w["recede_dur"])
			var rt := clampf(float(w["phase_t"]), 0.0, 1.0)
			if rt >= 0.12 and not bool(w["recede_sfx"]):
				w["recede_sfx"] = true
				var mid_x := clampf((min_x + max_x) * 0.5, -300.0, 300.0)
				_play_sea_sfx_near("wave_recede", Vector2(mid_x, SHORELINE_Y), 340.0, -11.0 if strength == "strong" else -15.0)
			# Foam slides back down into the sea while thinning and fading
			w["y"] = float(w["base_y"]) + float(w["recede_dist"]) * (rt * rt)
			if rt >= 1.0:
				continue

		alive_waves.append(w)
	_active_waves = alive_waves

	var alive_splashes: Array[Dictionary] = []
	for sp in _cliff_splashes:
		sp["age"] = float(sp["age"]) + delta
		if float(sp["age"]) < float(sp["duration"]):
			alive_splashes.append(sp)
	_cliff_splashes = alive_splashes


func _draw_ocean_waves() -> void:
	var step_x := 10.0

	for w in _active_waves:
		var phase := String(w["phase"])
		var strength := String(w["strength"])
		var min_x := float(w["min_x"])
		var max_x := float(w["max_x"])
		var base_y := float(w["y"])
		var phase_t := clampf(float(w["phase_t"]), 0.0, 1.0)
		var seed_v := float(w["seed"])
		var curl_h := float(w["curl_h"])

		var draw_min_x := min_x
		var draw_max_x := max_x
		# Keep sandy-shoreline curl/surge/recede wash cleanly inside the open bay between the two cliffs
		if phase != "swell":
			draw_min_x = maxf(draw_min_x, -384.0)
			draw_max_x = minf(draw_max_x, 384.0)

		var x := draw_min_x
		while x < draw_max_x:
			# Soft fade near partial-span wave edges (and near cliff toes during sandy shore wash)
			var edge_a := 1.0
			if min_x > -BORDER_HALF_X + 10.0:
				edge_a = minf(edge_a, clampf((x - min_x) / 70.0, 0.0, 1.0))
			if max_x < BORDER_HALF_X - 10.0:
				edge_a = minf(edge_a, clampf((max_x - x) / 70.0, 0.0, 1.0))
			if phase != "swell":
				edge_a = minf(edge_a, clampf((x - (-384.0)) / 22.0, 0.0, 1.0))
				edge_a = minf(edge_a, clampf((384.0 - x) / 22.0, 0.0, 1.0))
			if edge_a <= 0.05:
				x += step_x
				continue

			var shore_offset := _shore_curve_y(x) - SHORELINE_Y
			var bend := sin(x * 0.015 + seed_v) * 4.0 + cos(x * 0.032 - seed_v) * 1.8
			var wy := floorf(base_y + shore_offset + bend)

			if phase == "swell":
				var depth_t := clampf((650.0 - base_y) / 180.0, 0.0, 1.0)
				var a := clampf(depth_t / 0.18, 0.0, 1.0) * edge_a
				var ridge_col := Color(0.32, 0.78, 0.88, a * (0.65 if strength == "strong" else 0.45))
				var crest_col := Color(0.86, 0.97, 1.0, a * (0.72 if strength == "strong" else 0.42))
				_waves_layer.draw_rect(Rect2(x, wy + 2.0, step_x + 1.0, 4.0), ridge_col)
				_waves_layer.draw_rect(Rect2(x, wy, step_x + 1.0, 2.0), crest_col)

			elif phase == "curl":
				# Rising & curling barrel wave: dark trough shadow under arching turquoise tube + tumbling white crest!
				var arch := sin(phase_t * PI) * curl_h
				var lip_y := floorf(wy - arch)
				var trough_h := maxf(2.0, floorf(arch))
				var a := edge_a
				# Deep concave barrel shadow under the curling lip
				_waves_layer.draw_rect(Rect2(x, lip_y + 3.0, step_x + 1.0, trough_h + 2.0), Color(0.08, 0.34, 0.52, 0.76 * a))
				# Arching turquoise wave face
				_waves_layer.draw_rect(Rect2(x, lip_y + 1.5, step_x + 1.0, 2.5), Color(0.38, 0.86, 0.92, 0.88 * a))
				# Tumbling white foaming crest pitching forward
				var lip_thick := 2.0 + floorf(phase_t * 2.0)
				_waves_layer.draw_rect(Rect2(x, lip_y, step_x + 1.0, lip_thick), Color(0.96, 0.99, 1.0, 0.95 * a))
				# Tiny pixel spray flecks popping forward as the wave breaks
				if phase_t > 0.45 and (int(x) / 10 + int(seed_v * 10.0)) % 3 == 0:
					_waves_layer.draw_rect(Rect2(x + 2.0, lip_y - 2.0, 2.0, 2.0), Color(1.0, 1.0, 1.0, (1.0 - phase_t) * 1.4 * a))

			elif phase == "surge":
				# Continuous translucent water sheet from the foam leading edge all the way back into the ocean (zero dry-sand gap!)
				var a := edge_a * (0.96 - phase_t * 0.08)
				var sheet_bottom := floorf(SHORELINE_Y + shore_offset + 10.0)
				var sheet_h := maxf(4.0, sheet_bottom - (wy + 2.0))
				# Main turquoise wash seamlessly connected to the shallow sea
				_waves_layer.draw_rect(Rect2(x, wy + 2.0, step_x + 1.0, sheet_h), Color(0.24, 0.74, 0.82, 0.88 * a))
				# Bright aerated aqua foam band right behind the crest
				_waves_layer.draw_rect(Rect2(x, wy + 1.5, step_x + 1.0, minf(4.0, sheet_h)), Color(0.64, 0.94, 0.98, 0.86 * a))
				# Crisp white leading foam lip
				_waves_layer.draw_rect(Rect2(x, wy, step_x + 1.0, 2.0), Color(0.96, 0.99, 1.0, 0.96 * a))
				# Subtle lacy bubbles floating inside the continuous water sheet
				if sheet_h >= 7.0 and (int(x) / 10) % 2 == 0:
					_waves_layer.draw_rect(Rect2(x + 2.0, wy + 5.0, 4.0, 1.5), Color(0.94, 0.99, 1.0, 0.50 * a))

			elif phase == "recede":
				# Continuous retreating water sheet shrinking cleanly back into the shoreline without ever detaching
				var fade := pow(maxf(0.0, 1.0 - phase_t), 1.15) * edge_a
				var sheet_bottom := floorf(SHORELINE_Y + shore_offset + 10.0)
				var clamped_wy := minf(wy, sheet_bottom - 3.0)
				var sheet_h := maxf(3.0, sheet_bottom - (clamped_wy + 1.5))
				if fade > 0.05:
					_waves_layer.draw_rect(Rect2(x, clamped_wy + 1.5, step_x + 1.0, sheet_h), Color(0.24, 0.74, 0.82, 0.72 * fade))
					_waves_layer.draw_rect(Rect2(x, clamped_wy + 1.0, step_x + 1.0, minf(2.5, sheet_h)), Color(0.66, 0.94, 0.98, 0.62 * fade))
					var lace_w := maxf(4.0, step_x * (1.0 - phase_t * 0.35))
					_waves_layer.draw_rect(Rect2(x + 1.0, clamped_wy, lace_w, 1.5), Color(0.95, 0.99, 1.0, 0.88 * fade))

			x += step_x

	# Subtle foam rings around pier timber pilings and broken rowboat
	var ring_pulse := 0.5 + 0.5 * sin(_wave_time * 2.4)
	var ring_col := Color(0.92, 0.99, 1.0, 0.36 + 0.28 * ring_pulse)
	for post_pos: Vector2 in [
		Vector2(-22.0, 474.0), Vector2(22.0, 474.0),
		Vector2(-22.0, 502.0), Vector2(22.0, 502.0),
		Vector2(-22.0, 526.0), Vector2(22.0, 526.0),
	]:
		var rw := 8.0 + floorf(ring_pulse * 3.0)
		_waves_layer.draw_rect(Rect2(post_pos.x - rw * 0.5, post_pos.y + 1.0, rw, 2.0), ring_col)

	var boat_wake_w := 26.0 + floorf(ring_pulse * 4.0)
	_waves_layer.draw_rect(
		Rect2(_boat_base_pos.x - boat_wake_w * 0.5, _boat_base_pos.y + 6.0, boat_wake_w, 2.0),
		Color(0.92, 0.99, 1.0, 0.46)
	)

	# Calm sunlit ocean glints
	for sp in _sparkle_seeds:
		var phase := _wave_time * float(sp["speed"]) + float(sp["phase"])
		var alpha := pow(maxf(0.0, sin(phase)), 2.2) * 0.52
		if alpha <= 0.08:
			continue
		_waves_layer.draw_rect(Rect2(floorf(float(sp["x"])), floorf(float(sp["y"])), float(sp["w"]), 1.5), Color(0.88, 0.98, 1.0, alpha))


func _draw_cliff_splashes() -> void:
	# 0. Continuous living surf foam wrapping organically around the cliff waterline & sea-stacks,
	#    dynamically thickening and churning whenever incoming ocean waves crash into each headland!
	var collar_arcs: Array[Dictionary] = [
		{"x": -688.0, "y": 519.0, "w": 22.0},
		{"x": -646.0, "y": 506.0, "w": 18.0},
		{"x": -604.0, "y": 521.0, "w": 24.0},
		{"x": -564.0, "y": 510.0, "w": 18.0},
		{"x": -524.0, "y": 525.0, "w": 22.0},
		{"x": -488.0, "y": 514.0, "w": 16.0},
		{"x": -456.0, "y": 528.0, "w": 26.0},
		{"x": -428.0, "y": 516.0, "w": 16.0},
		{"x": -404.0, "y": 508.0, "w": 24.0},
		{"x": -384.0, "y": 487.0, "w": 15.0},
	]
	for idx in range(collar_arcs.size()):
		var arc: Dictionary = collar_arcs[idx]
		var base_x := float(arc["x"])
		var base_y := float(arc["y"])
		var base_w := float(arc["w"])
		var pulse := 0.5 + 0.5 * sin(_wave_time * 2.1 + float(idx) * 0.95)
		for side_i in range(2):
			var is_left_side := (side_i == 0)
			var boost := _cliff_foam_boost_left if is_left_side else _cliff_foam_boost_right
			var cx := base_x if is_left_side else -base_x
			var fw := base_w + floorf(pulse * 5.0 + boost * 10.0)
			var cy := base_y + floorf((1.0 - pulse) * 1.5 - boost * 2.0)
			var foam_a := clampf(0.42 + 0.28 * pulse + boost * 0.28, 0.0, 0.96)
			var aqua_a := clampf(0.28 + 0.18 * pulse + boost * 0.30, 0.0, 0.85)
			# Soft aerated aqua halo + organic curved foam ribbon hugging the wet rock base
			_cliff_splash_layer.draw_rect(Rect2(floorf(cx - fw * 0.52), cy + 1.0, floorf(fw * 1.04), 2.5 + floorf(boost * 2.5)), Color(0.56, 0.91, 0.96, aqua_a))
			_cliff_splash_layer.draw_rect(Rect2(floorf(cx - fw * 0.36), cy, floorf(fw * 0.72), 1.5 + floorf(boost * 1.0)), Color(0.96, 0.99, 1.0, foam_a))
			_cliff_splash_layer.draw_rect(Rect2(floorf(cx - fw * 0.50), cy - 1.0, 4.0, 1.5), Color(0.95, 0.99, 1.0, foam_a * 0.76))
			_cliff_splash_layer.draw_rect(Rect2(floorf(cx + fw * 0.50 - 4.0), cy - 1.0, 4.0, 1.5), Color(0.95, 0.99, 1.0, foam_a * 0.76))
			# Trailing lacy bubbles fanning out into the sea during post-crash backwash
			if boost > 0.18:
				var drift := floorf((1.0 - boost) * 7.0)
				_cliff_splash_layer.draw_rect(Rect2(floorf(cx - fw * 0.28), cy + 4.0 + drift, floorf(fw * 0.56), 1.5), Color(0.94, 0.99, 1.0, boost * 0.58))

	# 1. Approaching wave crests steepening & curling directly in front of the submerged cliff reefs!
	for w in _active_waves:
		if String(w["phase"]) != "swell":
			continue
		var wy := float(w["y"])
		if wy > 546.0 or wy < 476.0:
			continue
		var strength := String(w["strength"])
		var min_x := float(w["min_x"])
		var max_x := float(w["max_x"])
		var seed_v := float(w["seed"])
		var curl_boost := 1.0 if strength == "strong" else (0.72 if strength == "medium" else 0.42)
		for ci in range(CLIFF_IMPACT_POINTS_LEFT.size()):
			var lp: Vector2 = CLIFF_IMPACT_POINTS_LEFT[ci]
			for side_i in range(2):
				var p := lp if side_i == 0 else Vector2(-lp.x, lp.y)
				if side_i == 0 and min_x > p.x + 24.0:
					continue
				if side_i == 1 and max_x < p.x - 24.0:
					continue
				var dist := (wy + sin(p.x * 0.015 + seed_v) * 4.0) - p.y
				if dist > 0.0 and dist < 24.0:
					var prox := 1.0 - dist / 24.0
					var cw := lerpf(16.0, 34.0 * curl_boost, prox)
					var cy := floorf(p.y + dist)
					_cliff_splash_layer.draw_rect(Rect2(floorf(p.x - cw * 0.5), cy + 2.0, floorf(cw), 3.0), Color(0.10, 0.42, 0.58, 0.58 * prox * curl_boost))
					_cliff_splash_layer.draw_rect(Rect2(floorf(p.x - cw * 0.46), cy, floorf(cw * 0.92), 2.0), Color(0.94, 0.99, 1.0, 0.85 * prox * curl_boost))

	# 2. Multi-stage cliff impact bursts: surging whitewater wall climbing the wet rock face,
	#    ballistic spray plumes arcing high over the crags, and cascading white backwash draining back into the sea!
	for sp in _cliff_splashes:
		var age := float(sp["age"])
		var dur := float(sp["duration"])
		var t := clampf(age / maxf(0.01, dur), 0.0, 1.0)
		var origin: Vector2 = sp["origin"]
		var intensity := float(sp["intensity"])
		var fade := pow(maxf(0.0, 1.0 - t), 1.1)

		# A) Rising & cascading whitewater surge wall climbing directly UP the dark wet cliff face
		var climb_env := sin(clampf(t * 2.1, 0.0, 1.0) * PI * 0.5) * pow(maxf(0.0, 1.0 - maxf(0.0, t - 0.25) / 0.75), 1.2)
		var wall_w := lerpf(18.0, 44.0 * clampf(intensity, 0.5, 1.3), sin(clampf(t * 1.4, 0.0, 1.0) * PI * 0.5))
		var wall_h := maxf(3.0, 20.0 * intensity * climb_env)
		var wall_top := floorf(origin.y - wall_h)
		# Aerated turquoise-white surge sheet clinging to rock face
		_cliff_splash_layer.draw_rect(
			Rect2(floorf(origin.x - wall_w * 0.5), wall_top + 2.0, floorf(wall_w), floorf(wall_h + 4.0)),
			Color(0.68, 0.94, 0.98, 0.78 * fade)
		)
		# Foaming white crest surging upward & expanding outward at base
		_cliff_splash_layer.draw_rect(
			Rect2(floorf(origin.x - wall_w * 0.40), wall_top, floorf(wall_w * 0.80), maxf(2.0, floorf(wall_h * 0.45))),
			Color(1.0, 1.0, 1.0, 0.95 * fade)
		)
		# Expanding circular surf backwash apron sliding back out into the ocean after impact
		var apron_t := clampf((t - 0.14) / 0.86, 0.0, 1.0)
		if apron_t > 0.0:
			var apron_w := lerpf(wall_w * 0.7, wall_w * 1.35, apron_t)
			var apron_y := floorf(origin.y + 2.0 + apron_t * 11.0 * clampf(intensity, 0.5, 1.2))
			var apron_a := (1.0 - apron_t) * 0.72
			_cliff_splash_layer.draw_rect(Rect2(floorf(origin.x - apron_w * 0.5), apron_y, floorf(apron_w), 2.0), Color(0.95, 0.99, 1.0, apron_a))
			_cliff_splash_layer.draw_rect(Rect2(floorf(origin.x - apron_w * 0.36), apron_y - 2.0, floorf(apron_w * 0.72), 2.0), Color(0.60, 0.92, 0.97, apron_a * 0.65))

		# B) Cascading white runoff rivulets draining back DOWN the wet rock face after the peak
		if t > 0.22 and sp.has("streaks"):
			var drain_t := clampf((t - 0.22) / 0.78, 0.0, 1.0)
			var drain_a := sin(drain_t * PI) * 0.66
			var streaks: Array = sp["streaks"]
			for st in streaks:
				var sx := floorf(origin.x + float(st["ox"]))
				var sh := floorf(float(st["h"]) * (1.0 - drain_t * 0.45))
				var sy := floorf(origin.y - float(st["h"]) + drain_t * float(st["h"]) * 0.9)
				_cliff_splash_layer.draw_rect(Rect2(sx, sy, float(st["w"]), maxf(2.0, sh)), Color(0.92, 0.98, 1.0, drain_a))

		# C) Ballistic spray plume & sparkling pixel droplets shooting high up the rock face and falling back
		var grav := 124.0
		var droplets: Array = sp["droplets"]
		for d in droplets:
			var dx := float(d["ox"]) + float(d["vx"]) * age
			var dy := float(d["oy"]) + float(d["vy"]) * age + 0.5 * grav * age * age
			var sz := float(d["size"])
			var px := floorf(origin.x + dx)
			var py := floorf(origin.y + dy)
			_cliff_splash_layer.draw_rect(Rect2(px, py, sz, sz), Color(0.97, 0.99, 1.0, 0.94 * fade))


func _build_water_and_pier_colliders() -> void:
	var body := StaticBody2D.new()
	body.name = "WaterColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("water_barrier")
	add_child(body)

	var side_w := BORDER_HALF_X - PIER_HALF_WIDTH
	_add_collider(body, Vector2((-BORDER_HALF_X - PIER_HALF_WIDTH) * 0.5, SHORELINE_Y + 38.0), Vector2(side_w, 76.0))
	_add_collider(body, Vector2((BORDER_HALF_X + PIER_HALF_WIDTH) * 0.5, SHORELINE_Y + 38.0), Vector2(side_w, 76.0))

	var pier_water_len := PIER_END_Y - SHORELINE_Y + 12.0
	var pier_water_mid_y := (SHORELINE_Y + PIER_END_Y) * 0.5 + 4.0
	_add_collider(body, Vector2(-PIER_HALF_WIDTH - 4.0, pier_water_mid_y), Vector2(8.0, pier_water_len))
	_add_collider(body, Vector2(PIER_HALF_WIDTH + 4.0, pier_water_mid_y), Vector2(8.0, pier_water_len))
	_add_collider(body, Vector2(0.0, PIER_END_Y + 6.0), Vector2(PIER_HALF_WIDTH * 2.0 + 16.0, 12.0))


func _add_collider(body: StaticBody2D, pos: Vector2, size: Vector2) -> void:
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	col.shape = rect
	col.position = pos
	body.add_child(col)


func _build_mini_pier() -> void:
	var pier_w := int(PIER_HALF_WIDTH * 2.0)
	var pier_h := int(PIER_END_Y - PIER_START_Y) + 12
	var img := Image.create(pier_w, pier_h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var wood_dark := Color(0.42, 0.27, 0.18, 1.0)
	var wood_mid := Color(0.60, 0.42, 0.27, 1.0)
	var wood_light := Color(0.74, 0.55, 0.36, 1.0)
	var wood_edge := Color(0.32, 0.20, 0.14, 1.0)
	var nail := Color(0.24, 0.18, 0.18, 1.0)
	var post_cap := Color(0.82, 0.65, 0.44, 1.0)
	var rope := Color(0.86, 0.77, 0.55, 1.0)

	var deck_h := int(PIER_END_Y - PIER_START_Y)
	for px in [3, 41]:
		for y in range(deck_h, pier_h - 1):
			for dx in range(4):
				img.set_pixel(px + dx, y, wood_edge if (dx == 0 or dx == 3) else wood_dark)

	for y in range(0, deck_h):
		for sx in [2, 3, pier_w - 4, pier_w - 3]:
			img.set_pixel(sx, y, wood_dark)
		img.set_pixel(1, y, wood_edge)
		img.set_pixel(pier_w - 2, y, wood_edge)

	var plank_y := 0
	var plank_idx := 0
	while plank_y < deck_h:
		var ph := 5
		for dy in range(ph):
			var py := plank_y + dy
			if py >= deck_h:
				break
			for x in range(3, pier_w - 3):
				var col := wood_mid
				if dy == ph - 1:
					col = wood_edge
				elif dy == 0:
					col = wood_light if (plank_idx % 2 == 0) else wood_mid
				elif (x + plank_idx * 7) % 13 == 0:
					col = wood_dark
				img.set_pixel(x, py, col)
		if plank_y + 2 < deck_h:
			img.set_pixel(5, plank_y + 2, nail)
			img.set_pixel(pier_w - 6, plank_y + 2, nail)
		plank_y += ph
		plank_idx += 1

	for bpos: Vector2i in [
		Vector2i(2, 24), Vector2i(pier_w - 7, 24),
		Vector2i(2, 52), Vector2i(pier_w - 7, 52),
		Vector2i(2, deck_h - 7), Vector2i(pier_w - 7, deck_h - 7),
	]:
		for dy in range(6):
			for dx in range(5):
				var col := wood_edge if (dx == 0 or dx == 4 or dy == 0 or dy == 5) else wood_dark
				if dy == 1 and dx >= 1 and dx <= 3:
					col = post_cap
				elif dy == 3 and dx >= 1 and dx <= 3:
					col = rope
				img.set_pixel(bpos.x + dx, bpos.y + dy, col)

	var pier_spr := Sprite2D.new()
	pier_spr.name = "MiniPierDeck"
	pier_spr.texture = ImageTexture.create_from_image(img)
	pier_spr.centered = false
	pier_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pier_spr.position = Vector2(-PIER_HALF_WIDTH, PIER_START_Y)
	pier_spr.z_index = -4
	add_child(pier_spr)

	_rope_layer = Node2D.new()
	_rope_layer.z_index = -3
	_rope_layer.draw.connect(_draw_mooring_rope)
	add_child(_rope_layer)

	_boat_sprite = Sprite2D.new()
	_boat_sprite.name = "PierRowboat"
	_boat_sprite.texture = BOAT_TEX
	_boat_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_boat_sprite.position = _boat_base_pos
	_boat_sprite.z_index = -3
	add_child(_boat_sprite)

	_boat_prompt = WorldKeyPromptScript.new()
	_boat_prompt.set_anchor_pos(_boat_base_pos + Vector2(0.0, -20.0))
	add_child(_boat_prompt)

	_boat_modal = BrokenBoatModalScript.new()
	add_child(_boat_modal)

	var post_body := StaticBody2D.new()
	post_body.name = "PierLanternPost"
	post_body.collision_layer = 1
	post_body.collision_mask = 0
	post_body.position = Vector2(-28.0, PIER_START_Y + 2.0)
	add_child(post_body)

	var post_col := CollisionShape2D.new()
	var post_shape := CircleShape2D.new()
	post_shape.radius = 4.5
	post_col.shape = post_shape
	post_body.add_child(post_col)

	var post_spr := Sprite2D.new()
	post_spr.texture = PIER_POST_TEX
	post_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	post_spr.position = Vector2(0.0, -13.0)
	post_body.add_child(post_spr)

	_lantern_halo = Sprite2D.new()
	_lantern_halo.texture = _create_warm_glow_texture(40)
	_lantern_halo.position = Vector2(4.0, -16.0)
	_lantern_halo.z_index = 4
	post_body.add_child(_lantern_halo)


func _make_world_prompt(txt: String, min_w: float = 96.0) -> Label:
	var lbl := Label.new()
	lbl.text = txt
	lbl.custom_minimum_size = Vector2(min_w, 12.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	lbl.add_theme_font_size_override("font_size", 7)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.14, 0.98))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.visible = false
	lbl.z_index = 26
	return lbl


func _draw_mooring_rope() -> void:
	if _boat_sprite == null:
		return
	var anchor_a := Vector2(21.0, PIER_START_Y + 55.0)
	var anchor_b := _boat_sprite.position + Vector2(-13.0, -1.0)
	var mid := (anchor_a + anchor_b) * 0.5 + Vector2(0.0, 3.0)
	_rope_layer.draw_line(anchor_a, mid, Color(0.86, 0.77, 0.54, 0.92), 1.0)
	_rope_layer.draw_line(mid, anchor_b, Color(0.86, 0.77, 0.54, 0.92), 1.0)


func _create_warm_glow_texture(size: int) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size - 1, size - 1) * 0.5
	var max_r := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var d := Vector2(x, y).distance_to(center) / max_r
			var a := pow(maxf(0.0, 1.0 - d), 2.2) * 0.48
			img.set_pixel(x, y, Color(1.0, 0.86, 0.45, a))
	return ImageTexture.create_from_image(img)


func _build_breakable_beach_resources() -> void:
	for i in range(PALM_SPOTS.size()):
		_spawn_palm_harvestable(PALM_SPOTS[i], i % 2 == 1)

	for pos in BEACH_ROCK_SPOTS:
		_spawn_beach_rock(pos)

	for pos in BEACH_GRASS_SPOTS:
		_spawn_beach_grass(pos)

	for pos in SHELL_SPOTS:
		_spawn_beach_shell(pos)


func _spawn_palm_harvestable(pos: Vector2, alt_variant: bool) -> Harvestable:
	var palm: Harvestable = TREE_SCENE.instantiate()
	palm.can_hold_lore_letter = false
	palm.custom_leaf_texture = PALM_LEAF_TEX
	palm.set_meta("palm_alt", alt_variant)
	palm.position = pos
	palm.destroyed.connect(_on_beach_palm_destroyed.bind(pos, alt_variant))
	add_child(palm)
	palm.add_to_group("beach_palms")
	if palm.sprite:
		palm.sprite.texture = PALM_ALT_TEX if alt_variant else PALM_TEX
		palm.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		palm.sprite.position = Vector2(0.0, -25.0)
		palm._base_sprite_pos = palm.sprite.position
	if palm.hp_bar_bg:
		palm.hp_bar_bg.position = Vector2(-7.0, -48.0)
	if MultiplayerManager and MultiplayerManager.is_host() and MultiplayerManager.is_in_game():
		MultiplayerManager.notify_host_spawned_harvestable(palm, "tree", true, alt_variant)
	return palm


func spawn_network_palm(p_net_id: String, pos: Vector2, alt_variant: bool, saved_hp: int = -1) -> Harvestable:
	var palm: Harvestable = TREE_SCENE.instantiate()
	palm.net_id = p_net_id
	palm.can_hold_lore_letter = false
	palm.custom_leaf_texture = PALM_LEAF_TEX
	palm.set_meta("palm_alt", alt_variant)
	palm.position = pos
	add_child(palm)
	palm.add_to_group("beach_palms")
	if palm.sprite:
		palm.sprite.texture = PALM_ALT_TEX if alt_variant else PALM_TEX
		palm.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		palm.sprite.position = Vector2(0.0, -25.0)
		palm._base_sprite_pos = palm.sprite.position
	if palm.hp_bar_bg:
		palm.hp_bar_bg.position = Vector2(-7.0, -48.0)
	if saved_hp > 0:
		palm.set_saved_hp(saved_hp)
	return palm


func _on_beach_palm_destroyed(_node: Harvestable, pos: Vector2, alt_variant: bool) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	var timer := get_tree().create_timer(16.0, false)
	timer.timeout.connect(func() -> void:
		if is_inside_tree():
			_spawn_palm_harvestable(pos, alt_variant)
	)


func _spawn_beach_rock(pos: Vector2) -> Harvestable:
	var rock: Harvestable = ROCK_SCENE.instantiate()
	rock.can_hold_lore_letter = false
	rock.position = pos
	rock.destroyed.connect(_on_beach_rock_destroyed.bind(pos))
	add_child(rock)
	rock.add_to_group("beach_rocks")
	if rock.sprite:
		rock.sprite.texture = BEACH_ROCK_TEX
		rock.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rock.sprite.position = Vector2(0.0, -6.0)
		rock._base_sprite_pos = rock.sprite.position
	if MultiplayerManager and MultiplayerManager.is_host() and MultiplayerManager.is_in_game():
		MultiplayerManager.notify_host_spawned_harvestable(rock, "rock", true, false)
	return rock


func spawn_network_beach_rock(p_net_id: String, pos: Vector2, saved_hp: int = -1) -> Harvestable:
	var rock: Harvestable = ROCK_SCENE.instantiate()
	rock.net_id = p_net_id
	rock.can_hold_lore_letter = false
	rock.position = pos
	add_child(rock)
	rock.add_to_group("beach_rocks")
	if rock.sprite:
		rock.sprite.texture = BEACH_ROCK_TEX
		rock.sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rock.sprite.position = Vector2(0.0, -6.0)
		rock._base_sprite_pos = rock.sprite.position
	if saved_hp > 0:
		rock.set_saved_hp(saved_hp)
	return rock


func _on_beach_rock_destroyed(_node: Harvestable, pos: Vector2) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	var timer := get_tree().create_timer(15.0, false)
	timer.timeout.connect(func() -> void:
		if is_inside_tree():
			_spawn_beach_rock(pos)
	)


func _spawn_beach_grass(pos: Vector2) -> Node:
	var tuft := GRASS_TUFT_SCENE.instantiate()
	tuft.set("is_beach_variant", true)
	tuft.position = pos
	if tuft.has_signal("cut"):
		tuft.cut.connect(_on_beach_grass_cut.bind(pos))
	add_child(tuft)
	tuft.add_to_group("beach_grass")
	if MultiplayerManager and MultiplayerManager.is_host() and MultiplayerManager.is_in_game():
		MultiplayerManager.notify_host_spawned_grass(tuft, true)
	return tuft


func spawn_network_beach_grass(p_net_id: String, pos: Vector2) -> Node:
	var tuft := GRASS_TUFT_SCENE.instantiate()
	tuft.set("net_id", p_net_id)
	tuft.set("is_beach_variant", true)
	tuft.position = pos
	add_child(tuft)
	tuft.add_to_group("beach_grass")
	return tuft


func _on_beach_grass_cut(_node: Node, pos: Vector2) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	var timer := get_tree().create_timer(14.0, false)
	timer.timeout.connect(func() -> void:
		if is_inside_tree():
			_spawn_beach_grass(pos)
	)


func _spawn_beach_shell(pos: Vector2) -> Node2D:
	var shell: Node2D = BeachShellScript.new()
	shell.position = pos
	if shell.has_signal("collected"):
		shell.connect("collected", _on_beach_shell_collected.bind(pos))
	add_child(shell)
	if MultiplayerManager and MultiplayerManager.is_host() and MultiplayerManager.is_in_game():
		MultiplayerManager.notify_host_spawned_shell(shell)
	return shell


func spawn_network_shell(p_net_id: String, pos: Vector2) -> Node2D:
	var shell: Node2D = BeachShellScript.new()
	shell.set("net_id", p_net_id)
	shell.position = pos
	add_child(shell)
	return shell


func _on_beach_shell_collected(_node: Node, pos: Vector2) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if MultiplayerManager and MultiplayerManager.is_client():
		return
	var timer := get_tree().create_timer(22.0, false)
	timer.timeout.connect(func() -> void:
		if is_inside_tree():
			_spawn_beach_shell(pos)
	)


func _build_subtle_decor() -> void:
	var decor_spots := [
		{"pos": Vector2(-194.0, 444.0), "col": 3},
		{"pos": Vector2(158.0, 444.0), "col": 3},
		{"pos": Vector2(-56.0, 382.0), "col": 1},
		{"pos": Vector2(56.0, 382.0), "col": 1},
	]
	for d in decor_spots:
		var at := AtlasTexture.new()
		at.atlas = FLORA_SHEET
		at.region = Rect2(int(d["col"]) * 16, 0, 16, 16)
		var spr := Sprite2D.new()
		spr.texture = at
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.position = d["pos"]
		spr.z_index = -6
		add_child(spr)


func _pick_random_beach_spot(min_y: float, max_y: float, avoid_points: Array[Vector2], min_avoid_dist: float = 28.0) -> Vector2:
	var all_obstacles: Array[Vector2] = []
	all_obstacles.append_array(PALM_SPOTS)
	all_obstacles.append_array(BEACH_ROCK_SPOTS)
	all_obstacles.append_array(SHELL_SPOTS)
	for _attempt in range(48):
		var rx := _wave_rng.randf_range(-330.0, 330.0)
		if absf(rx) < 52.0:
			continue
		var ry := _wave_rng.randf_range(min_y, max_y)
		var cand := Vector2(rx, ry)
		var clear := true
		for obs in all_obstacles:
			if cand.distance_to(obs) < 26.0:
				clear = false
				break
		if not clear:
			continue
		for av in avoid_points:
			if cand.distance_to(av) < min_avoid_dist:
				clear = false
				break
		if clear:
			return cand
	return Vector2(-240.0 if avoid_points.is_empty() else 240.0, (min_y + max_y) * 0.5)


func _build_wilson_easter_egg() -> void:
	_wilson_node = Node2D.new()
	_wilson_node.name = "WilsonEasterEgg"
	_wilson_node.position = _pick_random_beach_spot(406.0, 438.0, [], 28.0)
	_wilson_node.add_to_group("wilson_easter_egg")
	add_child(_wilson_node)

	var shadow := Sprite2D.new()
	var sh_img := Image.create(10, 4, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.24, 0.16, 0.12, 0.28))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0.0, 2.0)
	shadow.z_index = -1
	_wilson_node.add_child(shadow)

	var spr := Sprite2D.new()
	spr.texture = WILSON_TEX
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.scale = Vector2(0.88, 0.88)
	spr.position = Vector2(0.0, -4.0)
	_wilson_node.add_child(spr)

	_wilson_prompt = WorldKeyPromptScript.new()
	_wilson_prompt.set_anchor_pos(Vector2(0.0, -18.0))
	_wilson_node.add_child(_wilson_prompt)

	_wilson_speech = _make_world_prompt("\"Wiiiilsoooon!!\" ...Por que há uma mão pintada nesta bola?", 210.0)
	_wilson_speech.position = Vector2(-105.0, -34.0)
	_wilson_speech.add_theme_color_override("font_color", Color(1.0, 0.90, 0.72, 1.0))
	_wilson_node.add_child(_wilson_speech)


func inspect_wilson() -> void:
	if _wilson_speech == null:
		return
	_wilson_speech.visible = true
	_wilson_speech_timer = 4.2
	AudioManager.play_sfx("speech_blip", 0.08, -6.0)


func _build_castaway_bottle() -> void:
	_bottle_node = Node2D.new()
	_bottle_node.name = "CastawayBottle"
	var avoid: Array[Vector2] = []
	if _wilson_node:
		avoid.append(_wilson_node.position)
	_bottle_node.position = _pick_random_beach_spot(432.0, 446.0, avoid, 110.0)
	_bottle_node.add_to_group("bottle_letters")
	add_child(_bottle_node)

	var shadow := Sprite2D.new()
	var sh_img := Image.create(12, 4, false, Image.FORMAT_RGBA8)
	sh_img.fill(Color(0.24, 0.16, 0.12, 0.26))
	shadow.texture = ImageTexture.create_from_image(sh_img)
	shadow.position = Vector2(0.0, 2.0)
	shadow.z_index = -1
	_bottle_node.add_child(shadow)

	var spr := Sprite2D.new()
	spr.texture = BOTTLE_TEX
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.position = Vector2(0.0, -3.0)
	_bottle_node.add_child(spr)

	_bottle_glint = Sprite2D.new()
	var g_img := Image.create(3, 3, false, Image.FORMAT_RGBA8)
	g_img.fill(Color(0.84, 1.0, 0.96, 0.95))
	g_img.set_pixel(0, 0, Color(0, 0, 0, 0))
	g_img.set_pixel(2, 0, Color(0, 0, 0, 0))
	g_img.set_pixel(0, 2, Color(0, 0, 0, 0))
	g_img.set_pixel(2, 2, Color(0, 0, 0, 0))
	_bottle_glint.texture = ImageTexture.create_from_image(g_img)
	_bottle_glint.position = Vector2(4.0, -7.0)
	_bottle_node.add_child(_bottle_glint)

	_bottle_prompt = WorldKeyPromptScript.new()
	_bottle_prompt.set_anchor_pos(Vector2(0.0, -18.0))
	_bottle_node.add_child(_bottle_prompt)


func _sync_bottle_visibility() -> void:
	if _bottle_node == null or not is_instance_valid(_bottle_node):
		return
	var already_owned := Inventory != null and Inventory.has_important_item(BOTTLE_ITEM_ID)
	_bottle_collected = already_owned
	_bottle_node.visible = not already_owned


func open_castaway_bottle() -> void:
	if _bottle_collected or _bottle_reader_open:
		return
	_bottle_reader_open = true
	_bottle_collected = true
	if _bottle_node:
		_bottle_node.visible = false
	if _bottle_prompt:
		_bottle_prompt.visible = false

	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = true

	var entry := {
		"id": BOTTLE_ITEM_ID,
		"item_id": "lore_letter",
		"category": "bottle_letter",
		"title": BOTTLE_TITLE,
		"subtitle": BOTTLE_SUBTITLE,
		"body": BOTTLE_TEXT,
		"icon_path": "res://assets/sprites/bottle_letter.png",
		"readable": true,
	}
	Inventory.add_important_item(entry)
	if MultiplayerManager and MultiplayerManager.is_in_game():
		MultiplayerManager.notify_bottle_collected(entry)

	var reader: LoreReaderModal = get_tree().get_first_node_in_group("lore_reader_modal") as LoreReaderModal
	if reader == null or not is_instance_valid(reader):
		if _owned_bottle_reader == null or not is_instance_valid(_owned_bottle_reader):
			_owned_bottle_reader = ReaderModalScript.new()
			add_child(_owned_bottle_reader)
		reader = _owned_bottle_reader
	reader.open_single(entry, false, _close_castaway_bottle)


func _close_castaway_bottle() -> void:
	_bottle_reader_open = false
	var player := get_tree().get_first_node_in_group("player")
	if player and "is_reading_sign" in player:
		player.is_reading_sign = false


func apply_network_bottle_state(info: Dictionary) -> void:
	var raw_pos: Variant = info.get("pos", null)
	if _bottle_node and is_instance_valid(_bottle_node) and raw_pos is Array and (raw_pos as Array).size() >= 2:
		_bottle_node.position = Vector2(float(raw_pos[0]), float(raw_pos[1]))
	if bool(info.get("collected", false)):
		_bottle_collected = true
		if _bottle_node and is_instance_valid(_bottle_node):
			_bottle_node.visible = false
		if _bottle_prompt and is_instance_valid(_bottle_prompt):
			_bottle_prompt.visible = false


func _build_water_warning_label() -> void:
	_water_warn_label = Label.new()
	_water_warn_label.name = "WaterFearLabel"
	_water_warn_label.text = "Melhor não entrar... eu não sei nadar!"
	_water_warn_label.custom_minimum_size = Vector2(210.0, 14.0)
	_water_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_water_warn_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_water_warn_label.add_theme_font_size_override("font_size", 7)
	_water_warn_label.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0, 1.0))
	_water_warn_label.add_theme_color_override("font_outline_color", Color(0.10, 0.12, 0.18, 0.96))
	_water_warn_label.add_theme_constant_override("outline_size", 2)
	_water_warn_label.visible = false
	_water_warn_label.z_index = 28
	add_child(_water_warn_label)


func show_water_fear_warning(player_world_pos: Vector2) -> void:
	if _water_warn_label == null:
		return
	_water_warn_label.global_position = Vector2(player_world_pos.x - 105.0, player_world_pos.y - 34.0)
	_water_warn_label.visible = true
	_water_warn_timer = 2.6


func _build_ocean_audio() -> void:
	_ocean_player = AudioStreamPlayer.new()
	_ocean_player.bus = &"Sea"
	var wav := OCEAN_STREAM as AudioStreamWAV
	if wav:
		var dup := wav.duplicate() as AudioStreamWAV
		dup.loop_mode = AudioStreamWAV.LOOP_FORWARD
		dup.loop_begin = 0
		dup.loop_end = int(roundf(dup.get_length() * float(dup.mix_rate)))
		_ocean_player.stream = dup
	else:
		_ocean_player.stream = OCEAN_STREAM
	_ocean_player.volume_db = -60.0
	add_child(_ocean_player)
	_ocean_player.finished.connect(func() -> void:
		if is_inside_tree() and _ocean_player and AudioManager.is_audio_output_active():
			_ocean_player.play()
	)
	if AudioManager.is_audio_output_active():
		_ocean_player.play()


func _spawn_initial_beach_fauna() -> void:
	if not is_inside_tree():
		return
	_try_spawn_crab()
	for _i in range(2):
		_try_spawn_fish()


func _try_spawn_crab() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if get_tree().get_nodes_in_group("beach_crabs").size() >= MAX_CRABS:
		return
	var cx := randf_range(-320.0, 320.0)
	if absf(cx) < 44.0:
		cx = -62.0 if cx < 0.0 else 62.0
	var cy := randf_range(402.0, 444.0)
	var crab: Node2D = CrabScript.new()
	crab.call("setup", Vector2(cx, cy))
	add_child(crab)


func _try_spawn_fish() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if get_tree().get_nodes_in_group("beach_fish").size() >= MAX_FISH:
		return
	var fx := randf_range(-150.0, 150.0) if randf() < 0.65 else randf_range(-360.0, 360.0)
	var fy := randf_range(478.0, 548.0)
	var fish: Node2D = FishScript.new()
	fish.call("setup", Vector2(fx, fy), randf() < 0.45)
	add_child(fish)


func _try_spawn_seagull() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if get_tree().get_nodes_in_group("beach_seagulls").size() >= MAX_SEAGULLS:
		return
	var go_right := randf() < 0.5
	var start_x := -420.0 if go_right else 420.0
	var end_x := 420.0 if go_right else -420.0
	var start_pos := Vector2(start_x, randf_range(395.0, 520.0))
	var end_pos := Vector2(end_x, randf_range(395.0, 535.0))
	var perch_pos := Vector2.INF
	if randf() < 0.50 and not _pier_perch_spots.is_empty():
		perch_pos = _pier_perch_spots[randi() % _pier_perch_spots.size()] + Vector2(0.0, -6.0)
	var gull: Node2D = SeagullScript.new()
	gull.call("setup_glide", start_pos, end_pos, perch_pos)
	add_child(gull)


func _unhandled_input(event: InputEvent) -> void:
	if Inventory.is_inventory_open or get_tree().paused or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()):
		return
	var player := get_tree().get_first_node_in_group("player")
	if player and (player.get("is_reading_sign") == true or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true):
		return

	var clicked := event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	var mouse_pos := get_global_mouse_position() if clicked else Vector2.INF

	if _boat_near:
		if (clicked and mouse_pos.distance_to(_boat_sprite.global_position) <= 22.0) or event.is_action_pressed("interact"):
			if _boat_modal:
				_boat_modal.open_modal()
			get_viewport().set_input_as_handled()
			return

	if _stairs_near:
		if (clicked and mouse_pos.distance_to(_stairs_node.global_position + Vector2(-24.0, -24.0)) <= 44.0) or event.is_action_pressed("interact"):
			if _stairs_modal:
				_stairs_modal.open_modal()
			get_viewport().set_input_as_handled()
			return

	if _bottle_near and not _bottle_collected:
		if (clicked and mouse_pos.distance_to(_bottle_node.global_position) <= 16.0) or event.is_action_pressed("interact"):
			open_castaway_bottle()
			get_viewport().set_input_as_handled()
			return

	if _wilson_near:
		if (clicked and mouse_pos.distance_to(_wilson_node.global_position) <= 15.0) or event.is_action_pressed("interact"):
			inspect_wilson()
			get_viewport().set_input_as_handled()
			return


func _process(delta: float) -> void:
	_wave_time += delta
	_update_waves_and_splashes(delta)
	if _waves_layer:
		_waves_layer.queue_redraw()
	if _cliff_splash_layer:
		_cliff_splash_layer.queue_redraw()

	if _boat_sprite:
		_boat_sprite.position = _boat_base_pos + Vector2(sin(_wave_time * 1.1) * 1.1, sin(_wave_time * 1.9) * 1.6)
		_boat_sprite.rotation = 0.08 + sin(_wave_time * 1.5 + 0.6) * 0.045
	if _rope_layer:
		_rope_layer.queue_redraw()

	if _lantern_halo:
		_lantern_halo.modulate.a = clampf(0.84 + 0.14 * sin(_wave_time * 6.5), 0.68, 1.0)

	if _bottle_glint and not _bottle_collected:
		_bottle_glint.modulate.a = 0.35 + 0.65 * sin(_wave_time * 3.8)

	if _water_warn_timer > 0.0:
		_water_warn_timer = maxf(0.0, _water_warn_timer - delta)
		if _water_warn_timer <= 0.0 and _water_warn_label:
			_water_warn_label.visible = false

	if _wilson_speech_timer > 0.0:
		_wilson_speech_timer = maxf(0.0, _wilson_speech_timer - delta)
		if _wilson_speech_timer <= 0.0 and _wilson_speech:
			_wilson_speech.visible = false

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and is_instance_valid(player):
		if _ocean_player:
			var dist_to_shore := maxf(0.0, SHORELINE_Y - player.global_position.y)
			if dist_to_shore < 310.0:
				var prox := 1.0 - clampf(dist_to_shore / 310.0, 0.0, 1.0)
				_ocean_player.volume_db = lerpf(-48.0, -14.0, prox * prox)
			else:
				_ocean_player.volume_db = -60.0

		var blocked: bool = (
			Inventory.is_inventory_open
			or get_tree().paused
			or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking())
			or player.get("is_reading_sign") == true
			or player.get("is_in_cutscene") == true
			or player.get("is_using_chest") == true
		)

		_boat_near = not blocked and player.global_position.distance_to(_boat_base_pos) <= 52.0
		if _boat_prompt:
			_boat_prompt.visible = _boat_near

		_stairs_near = not blocked and _stairs_node != null and player.global_position.distance_to(_stairs_node.global_position + Vector2(-8.0, -4.0)) <= 48.0
		if _stairs_prompt:
			_stairs_prompt.visible = _stairs_near

		_bottle_near = not blocked and not _bottle_collected and _bottle_node != null and player.global_position.distance_to(_bottle_node.global_position) <= 36.0
		if _bottle_prompt:
			_bottle_prompt.visible = _bottle_near

		_wilson_near = not blocked and _wilson_node != null and player.global_position.distance_to(_wilson_node.global_position) <= 34.0
		if _wilson_prompt:
			_wilson_prompt.visible = _wilson_near and _wilson_speech_timer <= 0.0

	_crab_timer -= delta
	if _crab_timer <= 0.0:
		_try_spawn_crab()
		_crab_timer = randf_range(16.0, 26.0)

	_fish_timer -= delta
	if _fish_timer <= 0.0:
		_try_spawn_fish()
		_fish_timer = randf_range(12.0, 18.0)

	_seagull_timer -= delta
	if _seagull_timer <= 0.0:
		_try_spawn_seagull()
		_seagull_timer = randf_range(18.0, 28.0)
