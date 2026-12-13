class_name DeepForestBorder
extends Node2D
## Builds the northern Deep Forest boundary extending past the camera edges:
## tall dark pines cleanly behind a mossy stone ward wall with flickering lights,
## rare peeking yellow eyes, dirt entrance trail, buzzing lantern posts, and lore sign.

const PINE_TEX := preload("res://assets/sprites/deep_pine.png")
const PINE_ALT_TEX := preload("res://assets/sprites/deep_pine_alt.png")
const WALL_TEX := preload("res://assets/sprites/moss_wall.png")
const PILLAR_TEX := preload("res://assets/sprites/moss_pillar.png")
const POST_TEX := preload("res://assets/sprites/lantern_post.png")
const BUZZ_STREAM := preload("res://assets/audio/ambient/lantern_buzz.wav")

const WALL_Y: float = -454.0
const GATE_HALF_GAP: float = 24.0
const BORDER_HALF_X: float = 768.0

var _lantern_positions: Array[Vector2] = []
var _lantern_halos: Array[Sprite2D] = []
var _halo_tex: Texture2D
var _buzz_player: AudioStreamPlayer
var _eyes_node: Node2D
var _eye_pairs: Array[Dictionary] = []
var _flicker_time: float = 0.0
var _threshold_warn_label: Label
var _warn_cooldown: float = 0.0


func _ready() -> void:
	y_sort_enabled = true
	_halo_tex = _create_glow_texture(44)
	_build_dark_forest_ground()
	_build_entrance_path()
	_build_mossy_walls_and_lights()
	_build_deep_pines()
	_build_lore_signs()
	_build_yellow_eyes()
	_build_buzz_audio()
	_build_threshold_warning()


func _exit_tree() -> void:
	if _buzz_player:
		_buzz_player.stop()
		_buzz_player.stream = null


func _create_glow_texture(size: int) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size - 1, size - 1) * 0.5
	var max_r := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var d := Vector2(x, y).distance_to(center) / max_r
			var a := pow(maxf(0.0, 1.0 - d), 2.1) * 0.55
			img.set_pixel(x, y, Color(1.0, 0.80, 0.34, a))
	return ImageTexture.create_from_image(img)


func _build_dark_forest_ground() -> void:
	# Deep pine shadow backdrop extending beyond all top & side camera bounds
	var dark_bg := ColorRect.new()
	dark_bg.position = Vector2(-820.0, -700.0)
	dark_bg.size = Vector2(1640.0, 248.0)
	dark_bg.color = Color(0.06, 0.11, 0.09, 1.0)
	dark_bg.z_index = -9
	add_child(dark_bg)

	var grad := Gradient.new()
	grad.set_color(0, Color(0.06, 0.11, 0.09, 0.92))
	grad.set_color(1, Color(0.06, 0.11, 0.09, 0.0))
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.0, 0.0)
	grad_tex.fill_to = Vector2(0.0, 1.0)
	grad_tex.width = 16
	grad_tex.height = 18

	var fade := Sprite2D.new()
	fade.texture = grad_tex
	fade.position = Vector2(0.0, WALL_Y + 7.0)
	fade.scale = Vector2(105.0, 1.0)
	fade.z_index = -9
	add_child(fade)


func _build_entrance_path() -> void:
	var w := 46
	var h := 162
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40499

	for y in range(h):
		var u := float(y) / float(h)
		var curve := sin(u * PI * 1.4) * 3.5
		var half_w := lerpf(13.0, 10.5, u)
		for x in range(w):
			var dx := absf(float(x) - (w * 0.5 + curve))
			if dx <= half_w:
				var col := Color(0.62, 0.45, 0.32, 0.92)
				if dx > half_w - 2.0:
					col = Color(0.50, 0.38, 0.27, 0.65)
				elif rng.randf() < 0.09:
					col = Color(0.54, 0.56, 0.60, 0.95)
				elif rng.randf() < 0.12:
					col = Color(0.69, 0.51, 0.36, 0.92)
				if u > 0.85:
					col.a *= 1.0 - ((u - 0.85) / 0.15)
				img.set_pixel(x, y, col)

	var path_sprite := Sprite2D.new()
	path_sprite.texture = ImageTexture.create_from_image(img)
	path_sprite.position = Vector2(0.0, -402.0)
	path_sprite.z_index = -8
	add_child(path_sprite)


func _build_mossy_walls_and_lights() -> void:
	var wall_body := StaticBody2D.new()
	wall_body.name = "MossWallColliders"
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	add_child(wall_body)

	_add_wall_collider(wall_body, Vector2((-BORDER_HALF_X - GATE_HALF_GAP) * 0.5, WALL_Y - 2.0), Vector2(BORDER_HALF_X - GATE_HALF_GAP, 14.0))
	_add_wall_collider(wall_body, Vector2((BORDER_HALF_X + GATE_HALF_GAP) * 0.5, WALL_Y - 2.0), Vector2(BORDER_HALF_X - GATE_HALF_GAP, 14.0))
	# Mantém o portão do muro aberto (entrada para a floresta profunda) sem fechar
	# toda a entrada. O buraco na lateral que deixava o jogador entrar e andar
	# livremente atrás do muro é tampado por colisores logo atrás do muro nas
	# laterais do portão; o centro (o portão) fica livre para entrar.
	# Tampas atrás do muro nas laterais do portão: bloqueiam completamente
	# as laterais atrás do muro, formando um canal estreito pelo caminho de
	# terra. Começam logo atrás do muro (sem vão entre muro e tampa) para o
	# player não escorregar para os lados atrás dele. O player só pode seguir
	# pelo caminho até onde o aviso de luz dispara.
	_add_wall_collider(wall_body, Vector2(-396.0, WALL_Y - 22.0), Vector2(744.0, 44.0))  # tampa esquerda: x -768 a -24, y -454 a -498
	_add_wall_collider(wall_body, Vector2(396.0, WALL_Y - 22.0), Vector2(744.0, 44.0))    # tampa direita: x 24 a 768, y -454 a -498

	# Tile mossy wall all the way past the horizontal camera limits
	var x_left := -GATE_HALF_GAP - 16.0
	while x_left >= -BORDER_HALF_X:
		var seg := Sprite2D.new()
		seg.texture = WALL_TEX
		seg.position = Vector2(x_left, WALL_Y)
		seg.offset = Vector2(0.0, -6.0)
		add_child(seg)
		x_left -= 32.0

	var x_right := GATE_HALF_GAP + 16.0
	while x_right <= BORDER_HALF_X:
		var seg := Sprite2D.new()
		seg.texture = WALL_TEX
		seg.position = Vector2(x_right, WALL_Y)
		seg.offset = Vector2(0.0, -6.0)
		add_child(seg)
		x_right += 32.0

	for side in [-1.0, 1.0]:
		var pil := Sprite2D.new()
		pil.texture = PILLAR_TEX
		pil.position = Vector2(side * (GATE_HALF_GAP + 2.0), WALL_Y + 2.0)
		pil.offset = Vector2(0.0, -9.0)
		add_child(pil)

	# Main entrance lamp + ward lights spaced all along the extended mossy border
	_add_lantern_post(Vector2(-24.0, WALL_Y + 14.0), 1.15)
	for lx in [-720.0, -616.0, -512.0, -408.0, -304.0, -200.0, -96.0, 96.0, 200.0, 304.0, 408.0, 512.0, 616.0, 720.0]:
		_add_lantern_post(Vector2(lx, WALL_Y + 4.0), 0.92)


func _add_wall_collider(parent: StaticBody2D, pos: Vector2, rect_size: Vector2) -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	col.shape = shape
	col.position = pos
	parent.add_child(col)


func _add_lantern_post(pos: Vector2, light_scale: float) -> void:
	var post := Sprite2D.new()
	post.texture = POST_TEX
	post.position = pos
	post.offset = Vector2(0.0, -14.0)
	add_child(post)

	var post_col_body := StaticBody2D.new()
	post_col_body.collision_layer = 1
	post_col_body.collision_mask = 0
	var c := CollisionShape2D.new()
	var s := CircleShape2D.new()
	s.radius = 4.0
	c.shape = s
	c.position = pos
	post_col_body.add_child(c)
	add_child(post_col_body)

	var halo := Sprite2D.new()
	halo.texture = _halo_tex
	halo.position = pos + Vector2(0.0, -26.0)
	halo.scale = Vector2.ONE * light_scale
	halo.z_index = 18
	add_child(halo)
	_lantern_halos.append(halo)
	_lantern_positions.append(pos + Vector2(0.0, -12.0))


func _build_deep_pines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001

	# Deep far horizon rows up to y = -590 so top camera edge never reveals blank ground
	var horizon_rows := [-575.0, -540.0, -506.0]
	for r_idx in range(horizon_rows.size()):
		var base_y: float = horizon_rows[r_idx]
		var x := -BORDER_HALF_X - 30.0
		while x <= BORDER_HALF_X + 30.0:
			var pine_bg := Sprite2D.new()
			pine_bg.texture = PINE_ALT_TEX
			pine_bg.position = Vector2(x + rng.randf_range(-4.0, 4.0), base_y + rng.randf_range(-6.0, 6.0))
			pine_bg.offset = Vector2(0.0, -26.0)
			pine_bg.flip_h = rng.randf() < 0.5
			pine_bg.z_index = -5 + r_idx
			add_child(pine_bg)
			x += 22.0

	# Nearest pine line strictly NORTH of the mossy wall (trunk foot <= -468, z_index = -2 behind wall & lights!)
	var x := -BORDER_HALF_X - 24.0
	while x <= BORDER_HALF_X + 24.0:
		var pine := Sprite2D.new()
		pine.texture = PINE_TEX if rng.randf() < 0.72 else PINE_ALT_TEX
		var y_pos := rng.randf_range(-482.0, -468.0)
		if absf(x) < 24.0:
			y_pos = -504.0
		pine.position = Vector2(x + rng.randf_range(-3.0, 3.0), y_pos)
		pine.offset = Vector2(0.0, -22.0 if pine.texture == PINE_TEX else -26.0)
		pine.flip_h = rng.randf() < 0.5
		pine.z_index = -2
		add_child(pine)
		x += 20.0

	# Framing pines tucked cleanly behind gate pillars
	for fx in [-56.0, -38.0, 38.0, 56.0]:
		var gate_pine := Sprite2D.new()
		gate_pine.texture = PINE_TEX
		gate_pine.position = Vector2(fx, -470.0)
		gate_pine.offset = Vector2(0.0, -22.0)
		gate_pine.z_index = -2
		add_child(gate_pine)


func _build_lore_signs() -> void:
	var north_sign := LoreSign.new()
	north_sign.setup("north_gate", "Placa do Portao:", LoreSign.POEM_TEXT)
	north_sign.position = Vector2(22.0, WALL_Y + 18.0)
	add_child(north_sign)

	var west_sign := LoreSign.new()
	west_sign.setup(
		"west_watch",
		"Registro do Vigia:",
		"\"Os postes do muro consomem resina dos pinheiros da clareira.\nEnquanto o zumbido ambar soar, o que vive no norte nao cruza a pedra.\n\nO ultimo vigia partiu pela trilha levando apenas uma tocha fraca.\nDeixou suas ferramentas de pedra para quem despertasse aqui depois.\""
	)
	west_sign.position = Vector2(-310.0, -170.0)
	add_child(west_sign)

	var east_sign := LoreSign.new()
	east_sign.setup(
		"east_pact",
		"Marco Entalhado:",
		"\"Passos apressados assustam os esquilos e guaxinins da clareira;\nquem caminha devagar ou agacha ve a floresta viva de perto.\n\nJunte madeira e pedra antes que a neblina desca do norte.\nToda lanterna erguida amplia o refugio onde podemos descansar.\""
	)
	east_sign.position = Vector2(315.0, -135.0)
	add_child(east_sign)

	var south_sign := LoreSign.new()
	south_sign.setup(
		"south_camp",
		"Bilhete Desbotado:",
		"\"Se voce acordou sem lembrar o proprio nome, nao tema:\na clareira sempre acolhe quem chega cansado.\n\nCorte madeira, quebre rochas e leia os avisos deixados no caminho.\nAlem do muro ficam os Santuarios Apagados — mas so va quando tiver luz.\""
	)
	south_sign.position = Vector2(-48.0, 295.0)
	add_child(south_sign)


func _build_yellow_eyes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77712
	_eyes_node = Node2D.new()
	_eyes_node.z_index = -1 # Peek between the dark pines, still behind the stone wall & lights
	_eyes_node.draw.connect(_draw_yellow_eyes)
	add_child(_eyes_node)

	# Rare creepy eye pairs spaced far apart, staying hidden most of the time!
	var rare_spots := [
		Vector2(10.0, -504.0),
		Vector2(-240.0, -496.0),
		Vector2(265.0, -500.0),
		Vector2(-520.0, -502.0),
		Vector2(540.0, -498.0),
	]
	for p in rare_spots:
		_eye_pairs.append({
			"pos": p,
			"active": false,
			"phase_timer": rng.randf_range(3.0, 12.0),
			"blink_dur": 0.0,
			"blink_timer": rng.randf_range(1.2, 2.8),
			"look_offset": Vector2.ZERO,
		})


func _draw_yellow_eyes() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	for pair in _eye_pairs:
		if not pair["active"] or float(pair["blink_dur"]) > 0.0:
			continue
		var p: Vector2 = pair["pos"] + pair["look_offset"]
		var glow := 0.72
		if player and is_instance_valid(player):
			var dist := player.global_position.distance_to(p)
			if dist < 210.0:
				glow = lerpf(1.0, 0.72, clampf((dist - 50.0) / 160.0, 0.0, 1.0))
		var halo_col := Color(1.0, 0.80, 0.25, 0.28 * glow)
		var eye_col := Color(1.0, 0.90, 0.36, 0.95 * glow)
		_eyes_node.draw_rect(Rect2(p.x - 3.5, p.y - 1.5, 3.0, 3.0), halo_col)
		_eyes_node.draw_rect(Rect2(p.x + 1.5, p.y - 1.5, 3.0, 3.0), halo_col)
		_eyes_node.draw_rect(Rect2(p.x - 3.0, p.y - 1.0, 1.5, 1.5), eye_col)
		_eyes_node.draw_rect(Rect2(p.x + 2.0, p.y - 1.0, 1.5, 1.5), eye_col)


func _build_buzz_audio() -> void:
	_buzz_player = AudioStreamPlayer.new()
	_buzz_player.bus = &"SFX"
	var wav := BUZZ_STREAM as AudioStreamWAV
	if wav:
		var dup := wav.duplicate() as AudioStreamWAV
		dup.loop_mode = AudioStreamWAV.LOOP_FORWARD
		dup.loop_begin = 0
		dup.loop_end = int(roundf(dup.get_length() * float(dup.mix_rate)))
		_buzz_player.stream = dup
	else:
		_buzz_player.stream = BUZZ_STREAM
	_buzz_player.volume_db = -60.0
	add_child(_buzz_player)
	_buzz_player.finished.connect(func() -> void:
		if is_inside_tree() and _buzz_player:
			_buzz_player.play()
	)
	_buzz_player.play()


func _build_threshold_warning() -> void:
	_threshold_warn_label = Label.new()
	_threshold_warn_label.text = "Esta escuro demais... perigoso entrar sem uma fonte de luz."
	_threshold_warn_label.position = Vector2(-115.0, -502.0)
	_threshold_warn_label.custom_minimum_size = Vector2(230.0, 14.0)
	_threshold_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_threshold_warn_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_threshold_warn_label.add_theme_font_size_override("font_size", 7)
	_threshold_warn_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.62, 1.0))
	_threshold_warn_label.add_theme_color_override("font_outline_color", Color(0.10, 0.08, 0.12, 0.96))
	_threshold_warn_label.add_theme_constant_override("outline_size", 2)
	_threshold_warn_label.visible = false
	_threshold_warn_label.z_index = 26
	add_child(_threshold_warn_label)


func _process(delta: float) -> void:
	_flicker_time += delta
	for i in range(_lantern_halos.size()):
		var halo := _lantern_halos[i]
		var wave := 0.88 + 0.12 * sin(_flicker_time * 9.0 + float(i) * 1.7) + 0.05 * sin(_flicker_time * 23.0 + float(i))
		halo.modulate.a = clampf(wave, 0.65, 1.0)

	# Rare peek/hide cycle for yellow eyes
	var player := get_tree().get_first_node_in_group("player") as Node2D
	for pair in _eye_pairs:
		pair["phase_timer"] = float(pair["phase_timer"]) - delta
		if float(pair["phase_timer"]) <= 0.0:
			pair["active"] = not bool(pair["active"])
			if pair["active"]:
				pair["phase_timer"] = randf_range(2.6, 4.6)
				pair["blink_dur"] = 0.0
			else:
				pair["phase_timer"] = randf_range(9.0, 18.0)

		if pair["active"]:
			if float(pair["blink_dur"]) > 0.0:
				pair["blink_dur"] = maxf(0.0, float(pair["blink_dur"]) - delta)
			else:
				pair["blink_timer"] = float(pair["blink_timer"]) - delta
				if float(pair["blink_timer"]) <= 0.0:
					pair["blink_dur"] = randf_range(0.12, 0.22)
					pair["blink_timer"] = randf_range(1.2, 2.8)
			if player and is_instance_valid(player):
				var dvec := (player.global_position - (pair["pos"] as Vector2))
				if dvec.length() < 200.0:
					pair["look_offset"] = dvec.normalized() * 0.8
				else:
					pair["look_offset"] = Vector2.ZERO
	_eyes_node.queue_redraw()

	if player and is_instance_valid(player) and _buzz_player:
		var nearest_d := INF
		for lp in _lantern_positions:
			nearest_d = minf(nearest_d, player.global_position.distance_to(lp))
		if nearest_d < 170.0:
			var prox := 1.0 - clampf((nearest_d - 16.0) / 154.0, 0.0, 1.0)
			_buzz_player.volume_db = lerpf(-38.0, -8.0, prox * prox)
		else:
			_buzz_player.volume_db = -60.0

		if _warn_cooldown > 0.0:
			_warn_cooldown = maxf(0.0, _warn_cooldown - delta)
			if _warn_cooldown <= 0.0:
				_threshold_warn_label.visible = false
		if absf(player.global_position.x) <= 28.0 and player.global_position.y <= -470.0 and not Inventory.is_inventory_open:
			_threshold_warn_label.visible = true
			_warn_cooldown = 2.5
